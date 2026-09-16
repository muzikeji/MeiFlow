#!/bin/sh
# Historical 258 bug witness: current 259 acceptance is tests/run.sh.
# These old assertions intentionally do not describe the corrected behavior.
# 2026-09-05 audit evidence: no production source is changed.
# Extracts the current implementation methods, stubs private Workspace calls,
# and controls queue scheduling to reproduce missing pre-issuance cancellation.
# A zero exit code means the documented defect was reproduced, NOT fixed.
set -eu
MF_AUDIT_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_AUDIT_PROJECT_DIR=$(dirname "$MF_AUDIT_TEST_DIR")
MF_AUDIT_TEMP_DIR=$(mktemp -d /private/tmp/mf-smallwindow-issuance-audit.XXXXXX)
trap 'rm -rf "$MF_AUDIT_TEMP_DIR"' EXIT HUP INT TERM

python3 - "$MF_AUDIT_PROJECT_DIR" "$MF_AUDIT_TEMP_DIR" <<'PYGEN'
from pathlib import Path
import sys
root = Path(sys.argv[1])
out = Path(sys.argv[2])
rollback_source = (root / 'SmallWindow/Service/MFSmallWindowService+OpenFailure.inc').read_text()
rollback = rollback_source[rollback_source.index('- (void)restoreFullscreenAfterFloatingOpenFailureForBundleIdentifier:'):rollback_source.index('- (void)abortFloatingOpenForCoordinator:')]
close_source = (root / 'SmallWindow/Service/MFSmallWindowService+Close.inc').read_text()
close = close_source[:close_source.index('- (void)beginKeepAliveCloseForCoordinator:')]
header = r'''#import <Foundation/Foundation.h>
#import <dispatch/dispatch.h>
#include <stdatomic.h>
#include <assert.h>
static atomic_uint calls = 0;
static BOOL MFOpenApplicationWithSystemWorkspace(NSString *bundle) {
    atomic_fetch_add(&calls, 1);
    printf("WORKSPACE_SIDE_EFFECT bundle=%s\n", bundle.UTF8String);
    return YES;
}
static BOOL MFReturnToHomeScreenWithCompletion(void (^completion)(void), NSDictionary **details) {
    (void)details; if (completion) completion(); return YES;
}
static NSString *MFFrontmostApplicationBundleIdentifier(void) { return @"new.user.owner"; }
@interface AuditContext : NSObject
@property(nonatomic,strong) dispatch_queue_t workspaceOpenQueue;
@property(nonatomic,assign) NSUInteger workspaceOpenGeneration;
@property(nonatomic,assign) NSUInteger closeOwnerGeneration;
@end
@implementation AuditContext @end
@interface MFSmallWindowSessionRecord : NSObject
@property(nonatomic,copy) NSString *underlayBundleIdentifier;
@end
@implementation MFSmallWindowSessionRecord @end
@interface AuditService : NSObject
@property(nonatomic,strong) AuditContext *context;
@property(nonatomic,assign) BOOL keepAliveCloseInFlight;
- (void)recordReportEvent:(NSString *)event details:(NSDictionary *)details terminal:(BOOL)terminal;
- (void)restoreFullscreenAfterFloatingOpenFailureForBundleIdentifier:(NSString *)bundle reason:(NSString *)reason completion:(void (^)(NSDictionary<NSString *,id> *))completion;
- (void)requestUnderlayRestorationForKeepAliveCloseBundleIdentifier:(NSString *)bundle record:(MFSmallWindowSessionRecord *)record;
@end
@implementation AuditService
- (void)recordReportEvent:(NSString *)event details:(NSDictionary *)details terminal:(BOOL)terminal { (void)event; (void)details; (void)terminal; }
'''
main = r'''
@end
int main(void) {
 @autoreleasepool {
    AuditService *service=[AuditService new]; service.context=[AuditContext new];
    service.context.workspaceOpenQueue=dispatch_queue_create("audit.delayed-workspace",DISPATCH_QUEUE_SERIAL);
    dispatch_suspend(service.context.workspaceOpenQueue);
    __block NSUInteger completionCount=0;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,10*NSEC_PER_SEC),dispatch_get_main_queue(),^{
        fprintf(stderr,"AUDIT_TIMEOUT: expected source callbacks did not complete\n"); exit(2);
    });
    [service restoreFullscreenAfterFloatingOpenFailureForBundleIdentifier:@"old.target" reason:@"audit" completion:^(NSDictionary *result) {
        completionCount++;
        printf("ROLLBACK_COMPLETION failure=%s calls=%u generation=%lu\n",[result[@"failure"] UTF8String],atomic_load(&calls),(unsigned long)service.context.workspaceOpenGeneration);
        assert([result[@"failure"] isEqual:@"workspace-open-call-deadline-exceeded"]);
        assert(completionCount==1); assert(atomic_load(&calls)==0);
        dispatch_resume(service.context.workspaceOpenQueue);
        dispatch_async(service.context.workspaceOpenQueue, ^{
          dispatch_async(dispatch_get_main_queue(),^{
            assert(atomic_load(&calls)==1); assert(completionCount==1);
            printf("REPRODUCED rollback side effect begins after terminal timeout; only return is ignored\n");
            dispatch_suspend(service.context.workspaceOpenQueue);
            MFSmallWindowSessionRecord *record=[MFSmallWindowSessionRecord new]; record.underlayBundleIdentifier=@"old.underlay";
            service.keepAliveCloseInFlight=YES;
            [service requestUnderlayRestorationForKeepAliveCloseBundleIdentifier:@"floating.target" record:record];
            service.keepAliveCloseInFlight=NO;
            service.context.closeOwnerGeneration++;
            service.context.workspaceOpenGeneration++;
            dispatch_resume(service.context.workspaceOpenQueue);
            dispatch_async(service.context.workspaceOpenQueue, ^{
              dispatch_async(dispatch_get_main_queue(),^{
                assert(atomic_load(&calls)==2);
                printf("REPRODUCED close underlay side effect survives close completion and generation invalidation\n");
                exit(0);
              });
            });
          });
        });
    }];
    dispatch_main();
 }
}
'''
(out / 'late_workspace_issuance.m').write_text(header + rollback + close + main)
PYGEN

cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation \
    "$MF_AUDIT_TEMP_DIR/late_workspace_issuance.m" \
    -o "$MF_AUDIT_TEMP_DIR/late_workspace_issuance"
"$MF_AUDIT_TEMP_DIR/late_workspace_issuance"
