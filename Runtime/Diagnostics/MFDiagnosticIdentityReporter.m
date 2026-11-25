#import <Foundation/Foundation.h>
#import "MFDiagnosticIdentityReporter.h"
#import "../MFCandidateIdentity.h"
#import "../MFConstants.h"
#include <unistd.h>

NSNotificationName const MFDiagnosticCaptureDidStartNotification = @"com.xcode.meiflow.diagnostics.capture-started";

// Read-only, event-driven identity reporting. No hooks, files, scene ownership,
// private camera changes, or periodic work in injected processes.
static void MFDiagnosticIdentityRequested(CFNotificationCenterRef center, void *observer,
    CFStringRef name, const void *object, CFDictionaryRef info) {
    (void)center; (void)observer; (void)name; (void)object; (void)info;
    dispatch_async(dispatch_get_main_queue(), ^{
        static NSTimeInterval last;
        NSTimeInterval now=NSProcessInfo.processInfo.systemUptime;
        if(last>0 && now-last<1) return;
        last=now;
        NSMutableDictionary *identity=[MFMeiFlowCandidateIdentity() mutableCopy];
        identity[@"process"]=NSProcessInfo.processInfo.processName ?: @"";
        identity[@"bundle"]=NSBundle.mainBundle.bundleIdentifier ?: @"";
        identity[@"pid"]=@(getpid());
        NSData *data=[NSJSONSerialization dataWithJSONObject:identity options:0 error:NULL];
        NSLog(@"[MeiFlow] diagnostic-module-identity %@",[[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding]);
        [NSNotificationCenter.defaultCenter postNotificationName:MFDiagnosticCaptureDidStartNotification object:nil];
    });
}
__attribute__((constructor)) static void MFDiagnosticIdentityReporterStart(void) {
    @autoreleasepool {
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),NULL,
            MFDiagnosticIdentityRequested,CFSTR(MF_NOTIFY_DIAGNOSTICS_IDENTITY_REQUEST),NULL,
            CFNotificationSuspensionBehaviorDeliverImmediately);
    }
}
