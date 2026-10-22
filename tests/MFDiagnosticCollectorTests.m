#define main MFDiagnosticExecutableMain
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wnullability-completeness"
#import "../Diagnostics/main.m"
#pragma clang diagnostic pop
#undef main
#include <assert.h>
#import <objc/runtime.h>
int MFRunNativeLogStream(void) {return 78;}
static NSString *TestExecutable;
static BOOL FailingSource;
static BOOL StartFixture(MFDiagnosticLogSource *source,SEL cmd,NSError **error) {
    (void)cmd;return [source startExecutable:TestExecutable arguments:@[FailingSource ? @"--fail" : @"--fixture"] error:error];
}
static void StopFixture(int signalNumber) {
    (void)signalNumber;
    const char *tail="{\"timestamp\":\"2026-09-21 00:00:00.000000Z\",\"eventMessage\":\"tail\",\"collectorSequence\":2,\"nativeEntryType\":1024}\n";
    write(1,tail,strlen(tail));_exit(0);
}
static NSDictionary *Send(CFMessagePortRef remote,NSDictionary *request) {
    NSData *data=[NSPropertyListSerialization dataWithPropertyList:request format:NSPropertyListBinaryFormat_v1_0 options:0 error:NULL];
    CFDataRef reply=NULL;assert(CFMessagePortSendRequest(remote,1,(__bridge CFDataRef)data,1,3,kCFRunLoopDefaultMode,&reply)==kCFMessagePortSuccess);
    NSData *bytes=CFBridgingRelease(reply);return [NSPropertyListSerialization propertyListWithData:bytes options:0 format:NULL error:NULL];
}
static NSDictionary *Command(NSString *op,NSString *session) {return @{@"op":op,@"session":session ?: @"",@"requestID":NSUUID.UUID.UUIDString,@"requestedAt":@(NSDate.date.timeIntervalSince1970)};}
int main(int argc,char **argv) { @autoreleasepool {
    if(argc==2) {
        if(strcmp(argv[1],"--fail")==0) {write(2,"source-error=fixture-failure",27);return 78;}
        signal(SIGINT,StopFixture);
        const char *first="{\"timestamp\":\"2026-09-21 00:00:00.000000Z\",\"eventMessage\":\"[MeiFlow] fixture\",\"collectorSequence\":1,\"nativeEntryType\":1024}\n";
        write(1,first,strlen(first));for(;;) pause();
    }
    TestExecutable=[NSString stringWithUTF8String:argv[0]];
    NSDictionary *expected=@{@"packageVersion":@"0.8.8-345",@"sourceSHA256":@"source-345",@"loadedImageUUID":@"image-345"};
    NSDictionary *healthy=@{@"ok":@YES,@"collectorIdentity":expected,@"collectorPID":@123,@"collectorUID":@0};
    assert(MFDiagnosticServiceIdentityMatches(healthy,expected));
    assert(!MFDiagnosticServiceIdentityMatches(nil,expected));
    assert(!MFDiagnosticServiceIdentityMatches(@[],expected));
    // Audit B5: the on-demand service leaves only when idle, never while recording, stopping or draining.
    assert(MFDiagnosticIdleExitSeconds==60);
    assert(MFDiagnosticShouldExitIdle(@{@"enabled":@NO,@"stopping":@NO},NO,60));
    assert(!MFDiagnosticShouldExitIdle(@{@"enabled":@NO,@"stopping":@NO},NO,59.5));
    assert(!MFDiagnosticShouldExitIdle(@{@"enabled":@YES,@"stopping":@NO},YES,3600));
    assert(!MFDiagnosticShouldExitIdle(@{@"enabled":@NO,@"stopping":@YES},NO,3600));
    assert(!MFDiagnosticShouldExitIdle(@{@"enabled":@NO,@"stopping":@NO},YES,3600));
    for(NSString *key in @[@"packageVersion",@"sourceSHA256",@"loadedImageUUID"]) {
        NSMutableDictionary *wrong=[expected mutableCopy];wrong[key]=@"stale";
        NSMutableDictionary *reply=[healthy mutableCopy];reply[@"collectorIdentity"]=wrong;
        assert(!MFDiagnosticServiceIdentityMatches(reply,expected));
    }
    for(NSDictionary *bad in @[@{@"ok":@NO},@{@"collectorPID":@0},@{@"collectorUID":@501},@{@"collectorIdentity":@[]},@{@"ok":@[]}]) {
        NSMutableDictionary *reply=[healthy mutableCopy];[reply addEntriesFromDictionary:bad];
        assert(!MFDiagnosticServiceIdentityMatches(reply,expected));
    }
    NSMutableDictionary *missing=[healthy mutableCopy];[missing removeObjectForKey:@"collectorUID"];
    assert(!MFDiagnosticServiceIdentityMatches(missing,expected));
    method_setImplementation(class_getInstanceMethod(MFDiagnosticLogSource.class,@selector(startWithError:)),(IMP)StartFixture);
    NSString *directory=[NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
    // Replace only external resources. Exercise the actual collector methods and CFMessagePort callback.
    MFDiagnosticCollector *c=[MFDiagnosticCollector alloc];
    c.queue=dispatch_queue_create("fixture.collector",DISPATCH_QUEUE_SERIAL);c.bootIdentifier=NSUUID.UUID.UUIDString;
    c.receipts=[NSMutableDictionary new];c.sourceError=@"";c.store=[[MFDiagnosticSessionStore alloc] initWithDirectory:directory];
    NSString *name=[@"meiflow.test." stringByAppendingString:NSUUID.UUID.UUIDString];
    CFMessagePortContext context={0,(__bridge void *)c,NULL,NULL,NULL};Boolean shouldFree=false;
    CFMessagePortRef local=CFMessagePortCreateLocal(NULL,(__bridge CFStringRef)name,MFDiagnosticMessage,&context,&shouldFree);assert(local && !shouldFree);
    CFMessagePortSetDispatchQueue(local,c.queue);
    CFMessagePortRef remote=CFMessagePortCreateRemote(NULL,(__bridge CFStringRef)name);assert(remote);
    NSDictionary *start=Send(remote,Command(@"start",nil));assert([start[@"enabled"] boolValue]);NSString *sid=start[@"session"];
    NSDictionary *status=nil;
    for(NSUInteger i=0;i<100;i++) {status=Send(remote,@{@"op":@"status"});if([status[@"streamReady"] boolValue]) break;usleep(10000);}
    assert([status[@"streamReady"] boolValue]);
    assert([status[@"collectorPID"] intValue]==getpid());
    assert([status[@"collectorIdentity"] isEqual:MFMeiFlowCandidateIdentity()]);
    dispatch_sync(c.queue,^{[c tick];});
    assert(![Send(remote,Command(@"stop",NSUUID.UUID.UUIDString))[@"ok"] boolValue]);
    assert([Send(remote,@{@"op":@"status"})[@"enabled"] boolValue]);
    Send(remote,Command(@"stop",sid));
    for(NSUInteger i=0;i<100;i++) {status=Send(remote,@{@"op":@"status"});if(![status[@"stopping"] boolValue]) break;usleep(10000);}
    NSDictionary *report=Send(remote,@{@"op":@"report",@"session":sid})[@"report"];
    assert([report[@"complete"] boolValue] && [report[@"systemEvents"] intValue]==2);
    NSDictionary *raw=Send(remote,@{@"op":@"read",@"session":sid,@"file":@"system.ndjson",@"offset":@0});
    assert([raw[@"ok"] boolValue] && [raw[@"data"] length]>0);
    FailingSource=YES;start=Send(remote,Command(@"start",nil));sid=start[@"session"];
    for(NSUInteger i=0;i<100;i++) {status=Send(remote,@{@"op":@"status"});if(![status[@"enabled"] boolValue] && ![status[@"stopping"] boolValue]) break;usleep(10000);}
    report=Send(remote,@{@"op":@"report",@"session":sid})[@"report"];
    assert([report[@"state"] isEqual:@"partial"] && ![report[@"complete"] boolValue]);
    raw=Send(remote,@{@"op":@"read",@"session":sid,@"file":@"system-stderr.log",@"offset":@0});assert([raw[@"data"] length]>0);
    CFMessagePortInvalidate(local);CFRelease(remote);CFRelease(local);c=nil;
    [NSFileManager.defaultManager removeItemAtPath:directory error:NULL];
    puts("PASS actual collector IPC: source confirmation, raw sink, stale stop rejection, graceful tail, failure archive, readback and exact install health identity");
}return 0;}
