#import "../Runtime/Diagnostics/MFDiagnosticSessionStore.h"
#import "../Runtime/Diagnostics/MFDiagnosticPaths.h"
#include <assert.h>
#include <sys/stat.h>
#include <fcntl.h>
#include <unistd.h>
static NSDate *At(double t) {return [NSDate dateWithTimeIntervalSince1970:t];}
static void Feed(MFDiagnosticSessionStore *s,NSString *text,BOOL err) {
    NSData *data=[[text stringByAppendingString:@"\n"] dataUsingEncoding:NSUTF8StringEncoding];
    assert([s appendDeviceData:data standardError:err]);[s appendDeviceLine:text standardError:err receivedAt:At(200)];
}
int main(void) { @autoreleasepool {
    NSString *root=[NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
    MFDiagnosticSessionStore *store=[[MFDiagnosticSessionStore alloc] initWithDirectory:root];
    NSString *request=NSUUID.UUID.UUIDString;
    NSDictionary *status=[store startAt:At(100) requestIdentifier:request identity:@{@"version":@"fixture"}];
    NSString *identifier=status[@"session"];
    assert([status[@"enabled"] boolValue]);assert([status[@"durationLimit"] integerValue]==0);
    assert([[[store startAt:At(101) requestIdentifier:request identity:@{}] objectForKey:@"session"] isEqual:identifier]);
    Feed(store,@"{\"collectorSequence\":1,\"nativeEntryType\":1024,\"timestamp\":\"1970-01-01 00:02:00.000000Z\",\"processID\":42,\"processImagePath\":\"/usr/libexec/mediaserverd\",\"eventMessage\":\"unrelated system message retained\"}",NO);
    Feed(store,@"{\"collectorSequence\":2,\"nativeEntryType\":1024,\"timestamp\":\"1970-01-01 00:02:01.000000Z\",\"processID\":42,\"eventMessage\":\"[MeiFlow] running authorization=3\"}",NO);
    Feed(store,@"{malformed-json original preserved}",NO);
    Feed(store,@"source info, not an error",YES);
    assert([store.status[@"report"][@"systemEvents"] intValue]==2);
    assert([store.status[@"report"][@"meiflowEvents"] intValue]==1);
    assert(![[store readReport:identifier offset:0][@"ok"] boolValue]);
    [store stopAt:At(210) sessionIdentifier:NSUUID.UUID.UUIDString reason:@"stale"];
    assert([store.status[@"enabled"] boolValue]);
    [store stopAt:At(210) sessionIdentifier:identifier reason:@"user-stopped"];
    assert([store.status[@"stopping"] boolValue]);
    const uint8_t tail[]={0xff,0xfe,'T','A','I','L'};
    assert([store appendDeviceData:[NSData dataWithBytes:tail length:sizeof(tail)] standardError:NO]);
    [store recordSourceState:@{@"state":@"exited",@"cleanExit":@YES}];
    [store finishStopAt:At(211)];
    NSDictionary *report=[store reportForIdentifier:identifier];
    assert([report[@"file"] containsString:@"__"]);assert([report[@"state"] isEqual:@"finished"]);
    assert([report[@"files"] count]==3);
    for(NSDictionary *entry in report[@"files"]) {
        NSString *path=[[root stringByAppendingPathComponent:identifier] stringByAppendingPathComponent:entry[@"name"]];
        assert([MFDiagnosticFileIdentity(path,NULL) isEqual:entry]);
        struct stat st;assert(lstat(path.fileSystemRepresentation,&st)==0 && (st.st_mode&0777)==0600);
    }
    NSDictionary *chunk=[store readReport:identifier file:@"system.ndjson" offset:0];
    NSData *raw=chunk[@"data"];assert(raw.length>sizeof(tail));
    assert(memcmp((const uint8_t *)raw.bytes+raw.length-sizeof(tail),tail,sizeof(tail))==0);
    assert(![[store readReport:identifier file:@"../../etc/passwd" offset:0][@"ok"] boolValue]);
    assert(![[store readReport:identifier offset:NSUIntegerMax][@"ok"] boolValue]);
    assert(![[store startAt:At(220) requestIdentifier:request identity:@{}][@"enabled"] boolValue]);
    // A session exceeding the former 30-minute duration remains user-controlled.
    status=[store startAt:At(1000) requestIdentifier:NSUUID.UUID.UUIDString identity:@{}];
    Feed(store,@"later bytes retained",NO);[store appendDeviceLine:@"{}" standardError:NO receivedAt:At(100000)];
    assert([store.status[@"enabled"] boolValue]);
    [store stopAt:At(100001) sessionIdentifier:identifier reason:@"stale-stop"];
    assert([store.status[@"enabled"] boolValue]);
    store=nil;store=[[MFDiagnosticSessionStore alloc] initWithDirectory:root];
    assert(![store.status[@"enabled"] boolValue]);
    assert([store.reports[0][@"state"] isEqual:@"interrupted"]);
    // No report-count quota and no silent deletion.
    for(NSUInteger i=0;i<24;i++) {
        NSDictionary *s=[store startAt:At(2000+i) requestIdentifier:NSUUID.UUID.UUIDString identity:@{}];
        assert([s[@"enabled"] boolValue]);
        [store stopAt:At(2000.5+i) sessionIdentifier:s[@"session"] reason:@"source-unavailable"];
        [store finishStopAt:At(2000.6+i)];
    }
    assert(store.reports.count==26);
    assert([store.reports[0][@"state"] isEqual:@"partial"]);
    assert([store deleteReport:identifier]);assert(store.reports.count==25);
    // Direct read above the former 130 MiB limit, without allocating that file in RAM.
    NSDictionary *last=store.reports.lastObject;
    NSString *large=[[root stringByAppendingPathComponent:last[@"id"]] stringByAppendingPathComponent:@"system.ndjson"];
    int fd=open(large.fileSystemRepresentation,O_WRONLY);assert(fd>=0);
    off_t far=(off_t)160*1024*1024;assert(pwrite(fd,"sentinel",8,far)==8);close(fd);
    chunk=[store readReport:last[@"id"] file:@"system.ndjson" offset:(NSUInteger)far];
    assert([chunk[@"ok"] boolValue] && [chunk[@"data"] length]==8 && [chunk[@"eof"] boolValue]);
    store=nil;[NSFileManager.defaultManager removeItemAtPath:root error:NULL];
    NSString *bad=[NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
    [@"file" writeToFile:bad atomically:YES encoding:NSUTF8StringEncoding error:NULL];
    store=[[MFDiagnosticSessionStore alloc] initWithDirectory:[bad stringByAppendingPathComponent:@"child"]];
    assert(![[store startAt:NSDate.date requestIdentifier:NSUUID.UUID.UUIDString identity:@{}][@"ok"] boolValue]);
    [NSFileManager.defaultManager removeItemAtPath:bad error:NULL];
    puts("PASS store: raw bytes, malformed data, cutoff/drain, recovery, no duration/count quota, >130MiB offsets, hashes, isolation and IO failure");
    // 44EDDEBE regression: the source's successful startup notice is not an error.
    NSString *regression=[NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
    store=[[MFDiagnosticSessionStore alloc] initWithDirectory:regression];
    status=[store startAt:At(100) requestIdentifier:NSUUID.UUID.UUIDString identity:@{}];
    Feed(store,@"native-stream-started all-processes=1 info=1 debug=1",YES);
    assert([store.status[@"report"][@"sourceErrors"] unsignedIntegerValue]==0);
    assert([store.status[@"report"][@"sourceInfoLines"] unsignedIntegerValue]==1);
    assert(![store.status[@"report"][@"lastSourceError"] length]);
    Feed(store,@"unclassified diagnostic retained",YES);
    assert([store.status[@"report"][@"sourceWarnings"] unsignedIntegerValue]==1);
    assert([store.status[@"report"][@"sourceErrors"] unsignedIntegerValue]==0);
    Feed(store,@"native-stream-entry-error=5 null=1",YES);
    assert([store.status[@"report"][@"sourceErrors"] unsignedIntegerValue]==1);
    assert([store.status[@"report"][@"sourceStderrLines"] unsignedIntegerValue]==3);
    // Settings loads both MeiFlow.dylib and MeiFlowPrefs; neither identity may overwrite the other.
    for(NSUInteger i=0;i<2;i++) {
        NSString *uuid=i ? @"22222222-2222-2222-2222-222222222222" : @"11111111-1111-1111-1111-111111111111";
        NSString *image=i ? @"/Library/PreferenceBundles/MeiFlowPrefs.bundle/MeiFlowPrefs" : @"/usr/lib/TweakInject/MeiFlow.dylib";
        NSDictionary *record=@{@"collectorSequence":@(i+1),@"nativeEntryType":@1024,
            @"timestamp":@"1970-01-01 00:02:00.000000Z",@"processID":@51,
            @"processImagePath":@"/Applications/Preferences.app/Preferences",@"senderImagePath":image,
            @"senderImageUUID":uuid,@"eventMessage":@"[MeiFlow] module fixture"};
        NSData *json=[NSJSONSerialization dataWithJSONObject:record options:0 error:NULL];
        Feed(store,[[NSString alloc] initWithData:json encoding:NSUTF8StringEncoding],NO);
    }
    NSDictionary *participant=store.status[@"report"][@"participants"][@"Preferences/51"];
    assert([participant[@"meiflowImages"] count]==2);
    [store stopAt:At(210) sessionIdentifier:status[@"session"] reason:@"user-stopped"];
    [store recordSourceState:@{@"cleanExit":@YES}];[store finishStopAt:At(211)];
    report=[store reportForIdentifier:status[@"session"]];
    assert(![report[@"complete"] boolValue]);
    chunk=[store readReport:status[@"session"] file:@"system-stderr.log" offset:0];
    NSString *stderrText=[[NSString alloc] initWithData:chunk[@"data"] encoding:NSUTF8StringEncoding];
    assert([stderrText containsString:@"native-stream-started"] && [stderrText containsString:@"unclassified diagnostic retained"]);
    assert([stderrText containsString:@"native-stream-entry-error=5"]);
    store=nil;[NSFileManager.defaultManager removeItemAtPath:regression error:NULL];
    puts("PASS 44EDDEBE regressions: startup is informational, source errors stay visible, per-process image identities coexist, raw stderr preserved");
} return 0;}
