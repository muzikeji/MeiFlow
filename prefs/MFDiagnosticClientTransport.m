#import "MFDiagnosticClient.h"
#import "../Runtime/MFConstants.h"
#import "../Runtime/Diagnostics/MFDiagnosticPaths.h"
#import "../Runtime/Diagnostics/MFDiagnosticArchive.h"
#import "../Runtime/MFSandboxProfile.h"
#include <fcntl.h>
#include <unistd.h>
#include <errno.h>
#include <limits.h>

static dispatch_queue_t MFDiagnosticClientQueue(void) {
    static dispatch_queue_t queue; static dispatch_once_t once;
    dispatch_once(&once,^{queue=dispatch_queue_create("com.xcode.meiflow.diagnostics.client",DISPATCH_QUEUE_SERIAL);});
    return queue;
}
static NSDictionary *MFFailure(NSString *message) { return @{@"ok":@NO,@"error":message}; }
// Serialized only on the diagnostic command queue, independent of business IPC.
static BOOL MFDiagnosticProfile(void) {
    static BOOL applied;
    if(applied) return YES;
    applied=MFSandboxApplyProfile(MF_SANDBOX_PROFILE_DIAGNOSTICS,NULL);
    return applied;
}
static NSDictionary *MFDiagnosticSend(NSDictionary *request) {
    if(!MFDiagnosticProfile()) return MFFailure(@"诊断端口授权失败（MeiFlowDiagnostics / libSandy）。");
    CFMessagePortRef port=CFMessagePortCreateRemote(kCFAllocatorDefault,(__bridge CFStringRef)MFDiagnosticPortName);
    if(!port) return MFFailure(@"未连接到独立诊断服务，请检查安装器是否成功启动 meiflow-diagnostics。");
    NSData *data=[NSPropertyListSerialization dataWithPropertyList:request format:NSPropertyListBinaryFormat_v1_0 options:0 error:NULL];
    CFDataRef reply=NULL;
    SInt32 status=data ? CFMessagePortSendRequest(port,1,(__bridge CFDataRef)data,1,3,kCFRunLoopDefaultMode,&reply) : kCFMessagePortTransportError;
    CFRelease(port);
    // The service starts on demand (audit B5); the first message after an idle
    // exit pays its launch. Control requests carry a requestID the service
    // answers from its receipts, so a repeated request cannot run twice.
    if(!reply && (status==kCFMessagePortSendTimeout || status==kCFMessagePortReceiveTimeout)) {
        port=CFMessagePortCreateRemote(kCFAllocatorDefault,(__bridge CFStringRef)MFDiagnosticPortName);
        if(port) { status=CFMessagePortSendRequest(port,1,(__bridge CFDataRef)data,1,3,kCFRunLoopDefaultMode,&reply); CFRelease(port); }
    }
    if(status!=kCFMessagePortSuccess || !reply) {
        if(reply) CFRelease(reply);
        return MFFailure(@"请求尚未确认，状态可能已改变。请刷新后核对，超时不等于已停止。");
    }
    NSData *response=CFBridgingRelease(reply);
    id value=[NSPropertyListSerialization propertyListWithData:response options:NSPropertyListImmutable format:NULL error:NULL];
    return [value isKindOfClass:NSDictionary.class] ? value : MFFailure(@"诊断服务返回了无效数据。");
}
static NSDictionary *MFFetch(NSDictionary *request) {
    __block NSDictionary *value;
    dispatch_sync(MFDiagnosticClientQueue(),^{value=MFDiagnosticSend(request);}); return value;
}
static NSError *MFExportError(NSString *message) {
    return [NSError errorWithDomain:@"MeiFlowDiagnostics" code:2 userInfo:@{NSLocalizedDescriptionKey:message ?: @"导出失败，原始报告保留。"}];
}

@implementation MFDiagnosticClient
+ (void)request:(NSDictionary *)request completion:(void (^)(NSDictionary *))completion {
    dispatch_async(MFDiagnosticClientQueue(),^{
        NSMutableDictionary *command=[request mutableCopy];
        if(![@[@"status",@"reports",@"report",@"read"] containsObject:command[@"op"]]) {
            command[@"requestID"]=command[@"requestID"] ?: NSUUID.UUID.UUIDString;
            command[@"requestedAt"]=@(NSDate.date.timeIntervalSince1970);
        }
        NSDictionary *response=MFDiagnosticSend(command);
        dispatch_async(dispatch_get_main_queue(),^{if(completion) completion(response);});
    });
}
+ (void)exportReport:(NSDictionary *)selected completion:(void (^)(NSURL *,NSError *))completion {
    // Compression and file copying never block status/stop commands or the UI.
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY,0),^{ @autoreleasepool {
        NSError *error=nil; NSURL *archive=nil; NSString *directory=nil;
        NSDictionary *reply=MFFetch(@{@"op":@"report",@"session":selected[@"id"] ?: @""});
        NSDictionary *report=reply[@"report"];
        if(![reply[@"ok"] boolValue] || ![report isKindOfClass:NSDictionary.class]) error=MFExportError(reply[@"error"]);
        else if([report[@"state"] isEqual:@"recording"] || [report[@"state"] isEqual:@"stopping"])
            error=MFExportError(@"请先停止采集并等待保存完成。");
        NSMutableArray *localFiles=[NSMutableArray new], *verified=[NSMutableArray new];
        if(!error) {
            directory=[NSTemporaryDirectory() stringByAppendingPathComponent:[@"MeiFlow-Diagnostic-" stringByAppendingString:NSUUID.UUID.UUIDString]];
            [NSFileManager.defaultManager createDirectoryAtPath:directory withIntermediateDirectories:YES attributes:@{NSFilePosixPermissions:@0700} error:&error];
        }
        NSArray *files=[report[@"files"] isKindOfClass:NSArray.class] ? report[@"files"] : @[];
        if(!error && !files.count) error=MFExportError(@"报告没有可验证的文件清单，不能将空包当作成功导出。");
        for(NSDictionary *entry in files) { @autoreleasepool {
            if(error) break;
            NSString *file=entry[@"name"];
            if(![file isKindOfClass:NSString.class] || !file.length || ![file isEqual:file.lastPathComponent] || [@[@".",@"..",@"metadata.json",@"export-manifest.json",@"操作记录说明.txt"] containsObject:file]) {
                error=MFExportError(@"报告文件名无效。"); break;
            }
            NSString *path=[directory stringByAppendingPathComponent:file];
            int fd=open(path.fileSystemRepresentation,O_WRONLY|O_CREAT|O_EXCL|O_NOFOLLOW|O_CLOEXEC,0600);
            uint64_t offset=0,total=[entry[@"bytes"] unsignedLongLongValue];
            if(fd<0) error=[NSError errorWithDomain:NSPOSIXErrorDomain code:errno userInfo:nil];
            BOOL eof=NO;
            while(fd>=0 && !error && !eof) { @autoreleasepool {
                NSDictionary *chunk=MFFetch(@{@"op":@"read",@"session":report[@"id"],@"file":file,@"offset":@(offset)});
                NSData *data=chunk[@"data"];
                if(![chunk[@"ok"] boolValue] || ![data isKindOfClass:NSData.class] || data.length>32768 ||
                    offset>UINT64_MAX-data.length || [chunk[@"offset"] unsignedLongLongValue]!=offset ||
                    [chunk[@"nextOffset"] unsignedLongLongValue]!=offset+data.length ||
                    [chunk[@"totalBytes"] unsignedLongLongValue]!=total || offset+data.length>total) {
                    error=MFExportError(chunk[@"error"] ?: @"文件长度或读取顺序发生变化，未导出不完整文件。"); break;
                }
                NSUInteger written=0;
                while(written<data.length) {
                    ssize_t n=write(fd,(const uint8_t *)data.bytes+written,data.length-written);
                    if(n<0 && errno==EINTR) continue;
                    if(n<=0) {error=[NSError errorWithDomain:NSPOSIXErrorDomain code:errno userInfo:nil];break;}
                    written+=(NSUInteger)n;
                }
                offset+=data.length; eof=[chunk[@"eof"] boolValue];
                if((eof && offset!=total) || (!eof && !data.length)) error=MFExportError(@"文件尾部不完整。");
            } }
            if(fd>=0) {if(fsync(fd)!=0 && !error) error=[NSError errorWithDomain:NSPOSIXErrorDomain code:errno userInfo:nil];close(fd);}
            NSDictionary *actual=error ? nil : MFDiagnosticFileIdentity(path,&error);
            if(!error && (![actual[@"sha256"] isEqual:entry[@"sha256"]] || ![actual[@"bytes"] isEqual:entry[@"bytes"]]))
                error=MFExportError(@"SHA-256 校验失败，原始报告未删除，请重新导出。");
            if(!error) { [verified addObject:actual]; [localFiles addObject:path]; }
        } }
        if(!error) {
            NSString *metadata=[directory stringByAppendingPathComponent:@"metadata.json"];
            if(!MFDiagnosticWriteJSON(report,metadata,NO)) error=MFExportError(@"元数据保存失败。");
            else { [localFiles addObject:metadata]; NSDictionary *i=MFDiagnosticFileIdentity(metadata,&error);if(i) [verified addObject:i]; }
            NSString *instructions=[directory stringByAppendingPathComponent:@"操作记录说明.txt"];
            NSString *text=@"system.ndjson：日志源原始输出，未按功能、进程或关键词过滤；system-stderr.log：日志源诊断。\n时间命名的 .log：可读事件索引。metadata.json：起止时间、版本、来源、停止原因、计数和完整性状态。\nstart/end 文件是可取得的魅流状态快照；crash 文件是归档时可读取的相关时段异常报告，可能有延迟或权限缺口。\n本方案不设时长、大小、数量和导出配额，不自动删除报告。系统未输出、已脱敏或在源端丢失的内容不能恢复；complete 不代表整个操作系统绝对无丢失。\n请另附：操作步骤、预期与实际结果、异常发生的相对秒数、必要录屏。日志可能含隐私，只发送给可信接收方。\n";
            if(!error && ![text writeToFile:instructions atomically:YES encoding:NSUTF8StringEncoding error:&error]) {}
            if(!error) { [localFiles addObject:instructions]; NSDictionary *i=MFDiagnosticFileIdentity(instructions,&error);if(i) [verified addObject:i]; }
            NSString *manifest=[directory stringByAppendingPathComponent:@"export-manifest.json"];
            if(!error && !MFDiagnosticWriteJSON(@{@"schema":@1,@"session":report[@"id"],@"files":verified,@"verifiedAt":@(NSDate.date.timeIntervalSince1970)},manifest,NO)) error=MFExportError(@"导出校验清单保存失败。");
            if(!error) {
                [localFiles addObject:manifest];
                NSString *name=[report[@"file"] isKindOfClass:NSString.class] ? [report[@"file"] lastPathComponent] : report[@"id"];
                NSString *zip=[directory stringByAppendingPathComponent:[name.stringByDeletingPathExtension stringByAppendingPathExtension:@"zip"]];
                if(MFDiagnosticCreateArchive(localFiles,zip,&error)) archive=[NSURL fileURLWithPath:zip];
                if(archive) for(NSString *path in localFiles) [NSFileManager.defaultManager removeItemAtPath:path error:NULL];
            }
        }
        if(!archive && directory) [NSFileManager.defaultManager removeItemAtPath:directory error:NULL];
        dispatch_async(dispatch_get_main_queue(),^{if(completion) completion(archive,error ?: (archive ? nil : MFExportError(nil)));});
    } });
}
@end
