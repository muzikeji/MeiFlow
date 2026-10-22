#import <Foundation/Foundation.h>
#import "../Runtime/Diagnostics/MFDiagnosticPaths.h"
#import "../Runtime/Diagnostics/MFDiagnosticSessionStore.h"
#import "../Runtime/Diagnostics/MFDiagnosticLogSource.h"
#import "../Runtime/MFCandidateIdentity.h"
#import "MFNativeLogStream.h"
#include <notify.h>
#include <limits.h>
#include <spawn.h>
#include <sys/wait.h>
#include <sys/stat.h>
#include <sys/sysctl.h>
#include <sys/file.h>
#include <fcntl.h>
#include <signal.h>
#include <unistd.h>
#include <errno.h>
#include <math.h>
#include <dlfcn.h>

@interface MFDiagnosticCollector : NSObject
@property (nonatomic, strong) dispatch_queue_t queue;
@property (nonatomic, strong) MFDiagnosticSessionStore *store;
@property (nonatomic, strong, nullable) MFDiagnosticLogSource *source;
@property (nonatomic, copy) NSString *bootIdentifier;
@property (nonatomic, strong) NSMutableDictionary<NSString *,NSDictionary *> *receipts;
@property (nonatomic, strong) dispatch_source_t timer;
@property (nonatomic, strong) NSMutableArray *signals;
@property (nonatomic, copy) NSString *sourceError;
@property (nonatomic, assign) NSTimeInterval startedUptime;
@property (nonatomic, assign) BOOL announcedIdentity;
@property (nonatomic, assign) BOOL quitting;
@property (nonatomic, assign) NSTimeInterval lastRequestUptime;
- (NSDictionary *)handle:(NSDictionary *)request;
@end

// On-demand service (audit B5): launchd holds the receive right (MachServices)
// and starts the process on the first message; the process leaves once nothing
// is recording, stopping or draining and no request arrived for a minute.
// Reports stay on disk; the next message starts a fresh instance.
static const NSTimeInterval MFDiagnosticIdleExitSeconds=60;
static BOOL MFDiagnosticShouldExitIdle(NSDictionary *status,BOOL sourcePresent,NSTimeInterval idleSeconds) {
    return !sourcePresent && ![status[@"enabled"] boolValue] && ![status[@"stopping"] boolValue] &&
        idleSeconds>=MFDiagnosticIdleExitSeconds;
}

static NSDictionary *MFDiagnosticSystemIdentity(void) {
    NSMutableDictionary *result=[NSMutableDictionary new];
    for(NSString *name in @[@"hw.machine",@"kern.osversion",@"kern.osrelease"]) {
        char value[256]={0}; size_t size=sizeof(value);
        if(sysctlbyname(name.UTF8String,value,&size,NULL,0)==0)
            result[name]=[NSString stringWithUTF8String:value] ?: @"";
    }
    result[@"systemVersion"]=NSProcessInfo.processInfo.operatingSystemVersionString;
    result[@"collectorIdentity"]=MFMeiFlowCandidateIdentity();
    result[@"collectorPID"]=@(getpid()); result[@"collectorUID"]=@(geteuid());
    return result;
}

@implementation MFDiagnosticCollector
- (instancetype)init {
    if((self=[super init])) {
        _queue=dispatch_queue_create("com.xcode.meiflow.diagnostics.collector",DISPATCH_QUEUE_SERIAL);
        _bootIdentifier=NSUUID.UUID.UUIDString; _receipts=[NSMutableDictionary new]; _sourceError=@"";
        _store=[[MFDiagnosticSessionStore alloc] initWithDirectory:MFDiagnosticRootDirectory()];
        _signals=[NSMutableArray new]; _lastRequestUptime=NSProcessInfo.processInfo.systemUptime;
        __weak typeof(self) weakSelf=self;
        _timer=dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER,0,0,_queue);
        dispatch_source_set_timer(_timer,dispatch_time(DISPATCH_TIME_NOW,NSEC_PER_SEC),NSEC_PER_SEC,NSEC_PER_SEC/10);
        dispatch_source_set_event_handler(_timer,^{ [weakSelf tick]; }); dispatch_resume(_timer);
        for(NSNumber *number in @[@(SIGTERM),@(SIGINT)]) {
            signal(number.intValue,SIG_IGN);
            dispatch_source_t s=dispatch_source_create(DISPATCH_SOURCE_TYPE_SIGNAL,(uintptr_t)number.intValue,0,_queue);
            dispatch_source_set_event_handler(s,^{
                typeof(self) strong=weakSelf; strong.quitting=YES;
                [strong stop:@"collector-terminated-partial"];
                if(!strong.source) exit(0);
            });
            [_signals addObject:s]; dispatch_resume(s);
        }
    }
    return self;
}
- (NSDictionary *)status {
    NSMutableDictionary *s=[[self.store status] mutableCopy];
    s[@"serverIdentifier"]=self.bootIdentifier;
    s[@"sourcePID"]=@(self.source.processIdentifier);
    s[@"sourceError"]=self.sourceError;
    // Available while idle: installation must verify the running service,
    // not merely that launchctl accepted a job definition.
    s[@"collectorIdentity"]=MFMeiFlowCandidateIdentity();
    s[@"collectorPID"]=@(getpid());
    s[@"collectorUID"]=@(geteuid());
    s[@"streamReady"]=@([s[@"report"][@"systemEvents"] unsignedIntegerValue]>0 && [s[@"enabled"] boolValue]);
    return s;
}
- (void)stop:(NSString *)reason {
    NSString *identifier=[self.store status][@"session"];
    if(identifier.length) [self.store stopAt:NSDate.date sessionIdentifier:identifier reason:reason];
    if(self.source) [self.source stop];
    else [self.store finishStopAt:NSDate.date];
    notify_post("com.xcode.meiflow.diagnostics.changed");
}
- (void)tick {
    NSDictionary *status=[self.store status];
    if([status[@"stopping"] boolValue]) { if(self.source) [self.source stop]; else [self.store finishStopAt:NSDate.date]; return; }
    if(MFDiagnosticShouldExitIdle(status,self.source!=nil,NSProcessInfo.processInfo.systemUptime-self.lastRequestUptime)) exit(0);
    if(![status[@"enabled"] boolValue]) return;
    NSTimeInterval elapsed=NSProcessInfo.processInfo.systemUptime-self.startedUptime;
    // No duration/byte quota. Only explicit stop, source failure or I/O failure ends a session.
    if(!self.announcedIdentity && [status[@"report"][@"systemEvents"] unsignedIntegerValue]>0) {
        self.announcedIdentity=YES;
        self.sourceError=@"";
        [self.store recordSourceState:@{@"state":@"streaming",@"backend":@"LoggingSupport",@"level":@"info+debug",@"predicate":@"",
            @"sourcePID":@(self.source.processIdentifier),@"readyAt":@(NSDate.date.timeIntervalSince1970)}];
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
            CFSTR("com.xcode.meiflow.diagnostics.identity-request"),NULL,NULL,true);
    }
    if(!self.announcedIdentity && elapsed>8 && !self.sourceError.length) {
        self.sourceError=@"尚未收到可解析系统事件；采集仍在等待。请查看报告中的日志源诊断，不能将启动进程等同于开始收到日志。";
        [self.store recordSourceState:@{@"state":@"waiting-for-events",@"warning":self.sourceError}];
    }
    notify_post("com.xcode.meiflow.diagnostics.changed");
}
- (NSDictionary *)handle:(NSDictionary *)request {
    self.lastRequestUptime=NSProcessInfo.processInfo.systemUptime;
    NSString *op=request[@"op"];
    if(![op isKindOfClass:NSString.class]) return @{@"ok":@NO,@"error":@"invalid-operation"};
    if([op isEqual:@"status"]) return [self status];
    if([op isEqual:@"reports"]) return @{@"ok":@YES,@"reports":[self.store reports]};
    if([op isEqual:@"report"]) {
        NSDictionary *report=[self.store reportForIdentifier:request[@"session"]];
        return report ? @{@"ok":@YES,@"report":report} : @{@"ok":@NO,@"error":@"report-not-found"};
    }
    if([op isEqual:@"read"]) {
        NSNumber *offset=request[@"offset"];
        double v=[offset isKindOfClass:NSNumber.class] ? offset.doubleValue : NAN;
        if(!isfinite(v) || v<0 || floor(v)!=v || offset.unsignedLongLongValue>LLONG_MAX) return @{@"ok":@NO,@"error":@"invalid-offset"};
        NSString *file=request[@"file"];
        if(file && ![file isKindOfClass:NSString.class]) return @{@"ok":@NO,@"error":@"invalid-file"};
        return [self.store readReport:request[@"session"] file:file ?: @"" offset:offset.unsignedLongLongValue];
    }
    NSString *rid=request[@"requestID"];
    if(!MFDiagnosticIdentifierIsValid(rid)) return @{@"ok":@NO,@"error":@"invalid-request-id"};
    if(self.receipts[rid]) return self.receipts[rid];
    NSNumber *timestamp=request[@"requestedAt"];
    double age=[timestamp isKindOfClass:NSNumber.class] ? NSDate.date.timeIntervalSince1970-timestamp.doubleValue : NAN;
    if(!isfinite(age) || age < -1 || age > 10) return @{@"ok":@NO,@"error":@"expired-control-request"};
    NSDictionary *response=nil;
    if([op isEqual:@"start"]) {
        if(self.source || [[self.store status][@"enabled"] boolValue] || [[self.store status][@"stopping"] boolValue]) return [self status];
        self.sourceError=@""; self.announcedIdentity=NO;
        NSDictionary *started=[self.store startAt:NSDate.date requestIdentifier:rid identity:MFDiagnosticSystemIdentity()];
        if(![started[@"enabled"] boolValue]) return started;
        self.startedUptime=NSProcessInfo.processInfo.systemUptime;
        self.source=[[MFDiagnosticLogSource alloc] initWithQueue:self.queue];
        __weak typeof(self) weakSelf=self;
        self.source.rawHandler=^(NSData *data,BOOL stderrData) {
            typeof(self) strong=weakSelf;
            if(![strong.store appendDeviceData:data standardError:stderrData]) [strong.source stop];
        };
        self.source.lineHandler=^(NSString *line,BOOL stderrLine) {
            typeof(self) strong=weakSelf;
            [strong.store appendDeviceLine:line standardError:stderrLine receivedAt:NSDate.date];
            if([[strong.store status][@"stopping"] boolValue]) [strong.source stop];
        };
        self.source.exitHandler=^(int status) {
            typeof(self) strong=weakSelf; if(!strong) return;
            BOOL stopping=[[strong.store status][@"stopping"] boolValue];
            BOOL clean=status>=0 && WIFEXITED(status) && WEXITSTATUS(status)==0;
            [strong.store recordSourceState:@{@"state":@"exited",@"waitStatus":@(status),@"cleanExit":@(clean),
                @"expectedStop":@(stopping),@"readableEventsObserved":@(strong.announcedIdentity),
                @"exitedAt":@(NSDate.date.timeIntervalSince1970)}];
            if(!stopping) {
                strong.sourceError=@"系统日志进程提前退出；报告保留 stderr 与退出状态，不标记完整采集。";
                [strong.store stopAt:NSDate.date sessionIdentifier:[strong.store status][@"session"] reason:@"log-source-exited-partial"];
            }
            [strong.store finishStopAt:NSDate.date]; strong.source=nil;
            notify_post("com.xcode.meiflow.diagnostics.changed");
            if(strong.quitting) exit(0);
        };
        NSError *error=nil;
        if(![self.source startWithError:&error]) {
            self.sourceError=error.localizedDescription ?: @"system-log-source-unavailable";
            [self.store recordSourceState:@{@"state":@"unavailable",@"error":self.sourceError}];
            [self.store stopAt:NSDate.date sessionIdentifier:started[@"session"] reason:@"source-unavailable"];
            [self.store finishStopAt:NSDate.date]; self.source=nil;
            response=@{@"ok":@NO,@"error":self.sourceError};
        } else {
            [self.store recordSourceState:@{@"state":@"starting",@"backend":@"LoggingSupport",@"allProcesses":@YES,@"sourcePID":@(self.source.processIdentifier)}];
            response=[self status];
        }
    } else if([op isEqual:@"stop"]) {
        if(![request[@"session"] isEqual:[self.store status][@"session"]])
            response=@{@"ok":@NO,@"error":@"session-replaced-refresh-before-stopping"};
        else { [self stop:@"user-stopped"]; response=[self status]; }
    } else if([op isEqual:@"delete"]) {
        BOOL removed=[self.store deleteReport:request[@"session"]];
        response=@{@"ok":@(removed),@"error":removed ? @"" : @"report-active-or-delete-failed"};
    } else response=@{@"ok":@NO,@"error":@"unsupported-operation"};
    if(self.receipts.count>=128) [self.receipts removeAllObjects];
    self.receipts[rid]=response;
    notify_post("com.xcode.meiflow.diagnostics.changed");
    return response;
}
@end

static CFDataRef MFDiagnosticMessage(CFMessagePortRef port,SInt32 messageID,CFDataRef bytes,void *info) {
    (void)port;
    @autoreleasepool {
        if(messageID!=1 || !bytes || CFDataGetLength(bytes)>16384) return NULL;
        id value=[NSPropertyListSerialization propertyListWithData:(__bridge NSData *)bytes options:NSPropertyListImmutable format:NULL error:NULL];
        if(![value isKindOfClass:NSDictionary.class]) return NULL;
        NSDictionary *response=[(__bridge MFDiagnosticCollector *)info handle:value];
        NSData *reply=[NSPropertyListSerialization dataWithPropertyList:response format:NSPropertyListBinaryFormat_v1_0 options:0 error:NULL];
        return reply ? (CFDataRef)CFBridgingRetain(reply) : NULL;
    }
}

static int MFDiagnosticLaunchctl(NSArray<NSString *> *arguments) {
    NSString *tool=MFDiagnosticInstalledPath(@"/bin/sh");
    if(access(tool.fileSystemRepresentation,X_OK)!=0) tool=@"/bin/sh";
    NSString *policy=MFDiagnosticInstalledPath(@"/usr/libexec/meiflow-service-control");
    if(access(policy.fileSystemRepresentation,R_OK)!=0) {
        fprintf(stderr,"MeiFlow: shared service-control policy is missing.\n"); return 78;
    }
    NSMutableArray *all=[NSMutableArray arrayWithObjects:tool,policy,nil]; [all addObjectsFromArray:arguments];
    char **argv=calloc(all.count+1,sizeof(char *));
    for(NSUInteger i=0;i<all.count;i++) argv[i]=strdup([all[i] UTF8String]);
    char *env[]={"PATH=/usr/bin:/bin:/usr/sbin:/sbin",NULL}; pid_t pid=0;
    int error=posix_spawn(&pid,tool.fileSystemRepresentation,NULL,NULL,argv,env);
    for(NSUInteger i=0;i<all.count;i++) free(argv[i]); free(argv);
    if(error) return error;
    int status=0; pid_t waited; do {waited=waitpid(pid,&status,0);} while(waited<0 && errno==EINTR);
    return waited==pid && WIFEXITED(status) ? WEXITSTATUS(status) : 1;
}
// A same-version string alone can match a stale binary. These are self-reported
// health facts, not audit-token authentication of arbitrary IPC senders.
static BOOL MFDiagnosticServiceIdentityMatches(id response, NSDictionary *expected) {
    if(![response isKindOfClass:NSDictionary.class] ||
        ![response[@"ok"] isKindOfClass:NSNumber.class] || ![response[@"ok"] boolValue]) return NO;
    NSDictionary *identity=response[@"collectorIdentity"];
    if(![identity isKindOfClass:NSDictionary.class] ||
        ![response[@"collectorPID"] isKindOfClass:NSNumber.class] ||
        [response[@"collectorPID"] longLongValue]<=0 ||
        ![response[@"collectorUID"] isKindOfClass:NSNumber.class] ||
        [response[@"collectorUID"] longLongValue]!=0) return NO;
    for(NSString *key in @[@"packageVersion",@"sourceSHA256",@"loadedImageUUID"]) {
        if(![expected[key] isKindOfClass:NSString.class] || ![expected[key] length] ||
            ![identity[key] isKindOfClass:NSString.class] || ![identity[key] isEqual:expected[key]]) return NO;
    }
    return YES;
}

static int MFDiagnosticPreflight(void) {
    NSString *path=MFDiagnosticInstalledPath(@"/usr/lib/libroothide.dylib");
    void *resolver=dlsym(RTLD_DEFAULT,"jbroot");
    Dl_info image={0};
    BOOL loaded=resolver && dladdr(resolver,&image) && image.dli_fname;
    BOOL readable=path.length && access(path.fileSystemRepresentation,R_OK)==0;
    NSDictionary *result=@{@"check":@"roothide-executable-preflight",@"ok":@(loaded && readable),
        @"libraryLoaded":@(loaded),@"libraryReadable":@(readable),@"resolvedLibraryPath":path ?: @"",
        @"loadedLibraryPath":loaded ? [NSString stringWithUTF8String:image.dli_fname] : @"",
        @"collectorIdentity":MFMeiFlowCandidateIdentity(),@"captureStarted":@NO};
    NSData *json=[NSJSONSerialization dataWithJSONObject:result options:0 error:NULL];
    if(json) fprintf(stdout,"%s\n",[[NSString alloc] initWithData:json encoding:NSUTF8StringEncoding].UTF8String);
    if(!loaded || !readable) fprintf(stderr,"MeiFlow: RootHide library preflight failed; no capture or service mutation was performed.\n");
    return loaded && readable ? 0 : 78;
}

static int MFDiagnosticWaitForService(void) {
    // This bounds the installation health check, never the diagnostic session.
    NSTimeInterval deadline=NSProcessInfo.processInfo.systemUptime+10;
    NSData *request=[NSPropertyListSerialization dataWithPropertyList:@{@"op":@"status"}
        format:NSPropertyListBinaryFormat_v1_0 options:0 error:NULL];
    NSDictionary *expected=MFMeiFlowCandidateIdentity();
    while(NSProcessInfo.processInfo.systemUptime<deadline) { @autoreleasepool {
        CFMessagePortRef remote=CFMessagePortCreateRemote(NULL,(__bridge CFStringRef)MFDiagnosticPortName);
        if(remote) {
            CFDataRef reply=NULL;
            SInt32 code=CFMessagePortSendRequest(remote,1,(__bridge CFDataRef)request,.20,.50,kCFRunLoopDefaultMode,&reply);
            CFRelease(remote);
            if(reply) {
                NSData *data=CFBridgingRelease(reply);
                id status=code==kCFMessagePortSuccess && data.length<=1024*1024 ?
                    [NSPropertyListSerialization propertyListWithData:data options:NSPropertyListImmutable format:NULL error:NULL] : nil;
                if(MFDiagnosticServiceIdentityMatches(status,expected)) {
                    fprintf(stdout,"MeiFlow: diagnostic-service-ready version=%s uuid=%s pid=%lld captureEnabled=%d\n",
                        [expected[@"packageVersion"] UTF8String],[expected[@"loadedImageUUID"] UTF8String],
                        [status[@"collectorPID"] longLongValue],[status[@"enabled"] boolValue]);
                    return 0;
                }
            }
        }
        usleep(100000);
    } }
    fprintf(stderr,"MeiFlow: launchd job did not return a healthy matching diagnostic service; installation is not confirmed.\n");
    return 69;
}

int main(int argc,char **argv) {
    @autoreleasepool {
        if(geteuid()!=0) { fprintf(stderr,"MeiFlow diagnostic collector requires its root launchd service.\n"); return 77; }
        if(argc==2 && strcmp(argv[1],"--stream")==0) return MFRunNativeLogStream();
        if(argc==2 && strcmp(argv[1],"--preflight")==0) return MFDiagnosticPreflight();
        if(argc==2 && strcmp(argv[1],"--check-service")==0) return MFDiagnosticWaitForService();
        NSString *label=@"com.xcode.meiflow.diagnostics";
        if(argc==2 && (strcmp(argv[1],"--install")==0 || strcmp(argv[1],"--uninstall")==0)) {
            if(strcmp(argv[1],"--uninstall")==0) return MFDiagnosticLaunchctl(@[@"--stop"]);
            NSString *path=MFDiagnosticInstalledPath(@"/Library/LaunchDaemons/com.xcode.meiflow.diagnostics.plist");
            NSDictionary *plist=@{@"Label":label,@"ProgramArguments":@[MFDiagnosticInstalledPath(@"/usr/bin/meiflow-diagnostics")],
                @"MachServices":@{MFDiagnosticPortName:@YES},@"ThrottleInterval":@10,@"UserName":@"root",
                @"ProcessType":@"Background",@"StandardOutPath":@"/dev/null",@"StandardErrorPath":@"/dev/null"};
            if(![plist writeToFile:path atomically:YES]) { fprintf(stderr,"Failed to install diagnostic launchd definition.\n"); return 1; }
            chown(path.fileSystemRepresentation,0,0); chmod(path.fileSystemRepresentation,0644);
            int result=MFDiagnosticLaunchctl(@[@"--bootstrap",path]);
            return result==0 ? MFDiagnosticWaitForService() : result;
        }
        if(argc!=1) return 64;
        // A duplicate instance must not mark the live collector's session interrupted.
        NSString *lockPath=MFDiagnosticInstalledPath(@"/var/run/com.xcode.meiflow.diagnostics.lock");
        int lock=open(lockPath.fileSystemRepresentation,O_CREAT|O_RDWR|O_NOFOLLOW|O_CLOEXEC,0600);
        if(lock<0 || flock(lock,LOCK_EX|LOCK_NB)!=0) return 73;
        MFDiagnosticCollector *collector=[MFDiagnosticCollector new];
        CFMessagePortContext context={0,(__bridge void *)collector,NULL,NULL,NULL};
        Boolean shouldFree=false;
        CFMessagePortRef port=CFMessagePortCreateLocal(kCFAllocatorDefault,(__bridge CFStringRef)MFDiagnosticPortName,
            MFDiagnosticMessage,&context,&shouldFree);
        if(!port || shouldFree) return 73;
        CFMessagePortSetDispatchQueue(port,collector.queue);
        [[NSRunLoop mainRunLoop] run];
        CFRelease(port); close(lock);
    }
    return 0;
}
