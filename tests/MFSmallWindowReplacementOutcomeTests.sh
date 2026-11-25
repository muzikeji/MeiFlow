#!/bin/sh
# Real victim terminal -> router finish -> queue drain -> target route admission.
set -eu
MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_REPLACE_TMP=$(mktemp -d /private/tmp/mf-replacement-outcome.XXXXXX)
trap 'rm -rf "$MF_REPLACE_TMP"' EXIT HUP INT TERM
python3 - "$MF_PROJECT_DIR" "$MF_REPLACE_TMP" <<'PY'
from pathlib import Path
import sys
root, out = map(Path, sys.argv[1:])
router = (root/'SmallWindow/Service/MFSmallWindowService+Router.inc').read_text()
roles = (root/'SmallWindow/Service/MFSmallWindowService+RoleContracts.inc').read_text()
helpers = (root/'SmallWindow/Service/MFSmallWindowService+NotificationOutcome.inc').read_text()
role_policy = (root/'SmallWindow/Service/MFSmallWindowService+RoleInteraction.inc').read_text()
cleanup_start = role_policy.index('- (BOOL)hasPendingSceneDestructionCleanup {')
cleanup_end = role_policy.index('\n- (', cleanup_start + 3)
helpers += '\n' + role_policy[cleanup_start:cleanup_end]

def section(source, a, b): return source[source.index(a):source.index(b, source.index(a))]
shrink_request = section(router, '- (MFSmallWindowPendingOpenRequest *)fullscreenShrinkPendingRequestForBundleIdentifier:', '- (void)routeFullscreenShrinkBundleIdentifier:')
admission = shrink_request + section(router, '- (BOOL)openNotificationBundleIdentifierIfAdmissible:', '- (NSString *)launcherIntentDeferralReason')
activation = section(router, '- (void)stageNotificationConversationIdentifier:', '- (void)routeOpenBundleIdentifier:')
finish = section(router, '- (void)finishRouterTransitionForBundleIdentifier:', '- (void)rollbackPendingOpeningDemotionWithReason:')
drain = section(router, '- (void)drainPendingRouterRequest', '- (BOOL)enqueueLatestPendingOpenRequest:')
terminal = roles[roles.index('- (void)worker:(MFSmallWindowService *)worker\n    didReachTerminalEvent:'):]
source = (root/'tests/MFSmallWindowNotificationOutcomeWiringTests.m.in').read_text().split('int main(void)')[0]
source = source.replace('#include <assert.h>', '''#include <assert.h>
#import "MFSmallWindowSurfaceLease.h"
@protocol MFHostedSceneSession <NSObject>
@property(nonatomic,readonly) id sceneObject;
@property(nonatomic,readonly) id sceneHandleObject;
@property(nonatomic,readonly) NSString *bundleIdentifier;
@end
static NSString *MFSmallWindowObjectToken(id value) { (void)value; return @""; }
static NSString *MFSmallWindowSessionProcessToken(id value) { (void)value; return @""; }
static NSUInteger const MFSmallWindowSessionPresentationNone = 0;
typedef NSInteger MFSmallWindowMiniAnchorSide;
@interface MFSmallWindowInteractiveShrink:NSObject
@property(nonatomic,copy) NSString *bundleIdentifier;
@end
@implementation MFSmallWindowInteractiveShrink @end
static NSUInteger routeCalls;
@interface Launcher : NSObject
- (void)setHiddenForActiveWindow:(BOOL)value;
- (void)setInputSuppressedForTransition:(BOOL)value;
@end
@implementation Launcher
- (void)setHiddenForActiveWindow:(BOOL)value { (void)value; }
- (void)setInputSuppressedForTransition:(BOOL)value { (void)value; }
@end''')
source = source.replace('@interface MFSmallWindowSessionContext : NSObject', '''@interface MFSmallWindowSessionContext : NSObject
@property(nonatomic,copy) NSString *contextIdentifier;
@property(nonatomic,strong) id<MFHostedSceneSession> workspaceFullRetainedSession;
@property(nonatomic,assign) MFSmallWindowSurfaceLease surfaceLease;''')
source = source.replace('@interface MFSmallWindowSessionRecord : NSObject', '''@interface MFSmallWindowSessionRecord : NSObject
@property(nonatomic,copy) NSString *bundleIdentifier;
@property(nonatomic,copy) NSString *sceneToken;
@property(nonatomic,copy) NSString *handleToken;
@property(nonatomic,copy) NSString *processToken;
@property(nonatomic,assign) NSUInteger presentation;
@property(nonatomic,assign) BOOL workspaceFullRetained;
@property(nonatomic,strong) id coordinator;
@property(nonatomic,strong) id presenter;''')
source = source.replace('@interface MFSmallWindowSessionRegistry : NSObject', '''@interface MFSmallWindowSessionRegistry : NSObject
@property(nonatomic,readonly) NSDictionary *diagnosticSnapshot;
- (BOOL)removeRecord:(MFSmallWindowSessionRecord *)record error:(NSError **)error;
- (BOOL)updateRecord:(MFSmallWindowSessionRecord *)record presentation:(NSUInteger)p error:(NSError **)error;''')
source = source.replace('@implementation MFSmallWindowSessionRegistry', '''@implementation MFSmallWindowSessionRegistry
- (NSDictionary *)diagnosticSnapshot { return @{}; }
- (BOOL)removeRecord:(MFSmallWindowSessionRecord *)record error:(NSError **)error {
    (void)error; assert(self.record == record); self.record = nil; return YES;
}
- (BOOL)updateRecord:(MFSmallWindowSessionRecord *)record presentation:(NSUInteger)p error:(NSError **)error {
    (void)error; record.presentation = p; return YES;
}''')
source = source.replace('@interface MFSmallWindowService : NSObject', '''@interface MFSmallWindowService : NSObject
@property(nonatomic,strong) MFSmallWindowInteractiveShrink *interaction;
@property MFSmallWindowMiniAnchorSide pendingInitialMiniAnchorSide;
@property(nonatomic,strong) NSMutableDictionary *retainedBackgroundTasks;
@property(nonatomic,strong) Launcher *launcherController;
@property(nonatomic,copy) NSString *routerTransitionBundleIdentifier;
@property(nonatomic,copy) NSString *transitionNotificationRequestIdentifier;
@property(nonatomic,assign) BOOL routerTransitionRequiresGeneration;
@property(nonatomic,assign) NSUInteger routerTransitionGeneration;
@property(nonatomic,copy) NSString *pendingOpeningDemotedBundleIdentifier;
@property(nonatomic,copy) NSString *pendingInteractiveReplacementBundleIdentifier;
@property(nonatomic,copy) NSString *fullscreenTargetBundleIdentifier;
- (void)clearBootstrapUnderlayWithReason:(NSString *)reason;
- (void)persistRootActiveSessionIndex;
- (void)rollbackPendingOpeningDemotionWithReason:(NSString *)reason;
- (BOOL)beginNextPendingRouterClose;
- (BOOL)drainPendingRoleRequest;
- (void)drainPendingLauncherIntentForReason:(NSString *)reason;
- (void)routeFullscreenShrinkBundleIdentifier:(NSString *)bundle anchorSide:(NSInteger)side;
- (void)retireWorkspaceFullRecordsExceptBundleIdentifier:(NSString *)bundle reason:(NSString *)reason;
- (BOOL)validateWorkspaceFullContractForWorker:(MFSmallWindowService *)worker diagnostics:(NSDictionary **)diagnostics error:(NSError **)error;
- (void)retireWorkspaceFullRecordToBackgroundTask:(MFSmallWindowSessionRecord *)record reason:(NSString *)reason;
- (void)finishRouterTransitionForBundleIdentifier:(NSString *)bundle reason:(NSString *)reason;
- (void)finishRouterTransitionForBundleIdentifier:(NSString *)bundle expectedGeneration:(NSUInteger)generation reason:(NSString *)reason;
- (void)drainPendingRouterRequest;
- (BOOL)enqueueLatestPendingOpenRequest:(MFSmallWindowPendingOpenRequest *)request;''')
source = source.replace('@implementation MFSmallWindowService\n', '''@implementation MFSmallWindowService
- (void)clearBootstrapUnderlayWithReason:(NSString *)reason { (void)reason; }
- (void)persistRootActiveSessionIndex {}
- (void)rollbackPendingOpeningDemotionWithReason:(NSString *)reason { (void)reason; }
- (BOOL)beginNextPendingRouterClose { return NO; }
- (BOOL)drainPendingRoleRequest { return NO; }
- (void)drainPendingLauncherIntentForReason:(NSString *)reason { (void)reason; }
- (void)routeFullscreenShrinkBundleIdentifier:(NSString *)bundle anchorSide:(NSInteger)side { (void)bundle; (void)side; abort(); }
- (void)retireWorkspaceFullRecordsExceptBundleIdentifier:(NSString *)bundle reason:(NSString *)reason { (void)bundle; (void)reason; }
- (BOOL)validateWorkspaceFullContractForWorker:(MFSmallWindowService *)worker diagnostics:(NSDictionary **)diagnostics error:(NSError **)error { (void)worker; (void)diagnostics; (void)error; return YES; }
- (void)retireWorkspaceFullRecordToBackgroundTask:(MFSmallWindowSessionRecord *)record reason:(NSString *)reason { (void)record; (void)reason; }
- (BOOL)enqueueLatestPendingOpenRequest:(MFSmallWindowPendingOpenRequest *)request { [self.pendingOpenRequests addObject:request]; return YES; }
''')
# Keep the actual target route's request-ID/current-generation admission guard;
# stop at the next native owner-reconciliation boundary and spy its entry.
route = section(router, '- (void)routeOpenBundleIdentifier:(NSString *)bundleIdentifier\n                        fromSource:(MFSmallWindowRequestSource)source\n            conversationIdentifier:(NSString *)conversationIdentifier\n     notificationRequestIdentifier:', '    NSString *frontmostBundleIdentifier = @"";')
route += '''    routeCalls += 1;
    self.routedRequestIdentifier = requestIdentifier;
    self.routedConversationIdentifier = conversationIdentifier;
}
'''
a = source.index('- (void)routeOpenBundleIdentifier:(NSString *)bundle fromSource:(MFSmallWindowRequestSource)source conversationIdentifier:(NSString *)conversation notificationRequestIdentifier:(NSString *)requestIdentifier {')
b = source.index('\n- (BOOL)validateFloatingContractForWorker:', a)
source = source[:a] + route + source[b:]
source = source.replace('/* PRODUCTION */', helpers + admission + activation + finish + drain + terminal)
main = r'''
static void Run(NSString *event, BOOL contextMismatch, BOOL newerRequest, BOOL expectOpen) {
    routeCalls = 0;
    MFSmallWindowService *root = [MFSmallWindowService new];
    root.routerMode = YES; root.started = YES; root.routerTransitionInFlight = YES;
    root.routerTransitionBundleIdentifier = @"new.B";
    root.transitionNotificationRequestIdentifier = @"request.B";
    root.pendingInteractiveReplacementBundleIdentifier = @"old.A";
    root.pendingOpenRequests = [NSMutableArray arrayWithObject:MFTestPendingOpen(@{
        @"bundleIdentifier": @"new.B", @"source": @1,
        @"conversationIdentifier": @"challenge.B", @"notificationRequestIdentifier": @"request.B",
        @"internalReplacementReplay": @YES
    })];
    MFSmallWindowRequestOutcome *outcome = [[MFSmallWindowRequestOutcome alloc]
        initWithRequestIdentifier:@"request.B" bundleIdentifier:@"new.B"
        goal:MFSmallWindowRequestGoalConversationWindow];
    root.activeNotificationOutcome = outcome;
    root.launcherController = [Launcher new];
    root.sessionRegistry = [MFSmallWindowSessionRegistry new];
    root.retainedBackgroundTasks = [NSMutableDictionary dictionary];
    MFSmallWindowService *victim = [MFSmallWindowService new];
    victim.context = [MFSmallWindowSessionContext new]; victim.context.bundleIdentifier = @"old.A";
    victim.context.contextIdentifier = @"old-context";
    root.pendingRoleRequest = [[MFSmallWindowRoleRequest alloc] initWithBundleIdentifier:@"new.B" recordIdentifier:@"new-record" contextIdentifier:@"new-context" action:0 retiringContextIdentifier:@"old-context"];
    victim.context.transitionInFlight = YES;
    victim.retainedBackgroundTasks = [NSMutableDictionary dictionary];
    MFSmallWindowSessionRecord *record = [MFSmallWindowSessionRecord new];
    record.bundleIdentifier = @"old.A"; record.sessionContext = victim.context;
    record.presentation = 1; record.transitionInFlight = YES;
    root.sessionRegistry.record = record;
    root.workersByBundle = [NSMutableDictionary dictionaryWithObject:victim forKey:@"old.A"];
    if (contextMismatch) record.sessionContext = [MFSmallWindowSessionContext new];
    MFSmallWindowRequestOutcome *replacement = nil;
    if (newerRequest) {
        [root finishNotificationRequestWithIdentifier:@"request.B" reason:@"newer-request" superseded:YES];
        replacement = [[MFSmallWindowRequestOutcome alloc] initWithRequestIdentifier:@"request.C"
            bundleIdentifier:@"new.C" goal:MFSmallWindowRequestGoalConversationWindow];
        root.activeNotificationOutcome = replacement;
        // A stale replay delivered after supersession must fail the actual
        // target route's ID admission guard, even if victim cleanup succeeds.
        [root.pendingOpenRequests addObject:MFTestPendingOpen(@{@"bundleIdentifier": @"new.B", @"source": @1,
            @"notificationRequestIdentifier": @"request.B", @"internalReplacementReplay": @YES})];
    }
    [root worker:victim didReachTerminalEvent:event];
    assert(routeCalls == (expectOpen ? 1u : 0u) && "successful victim close must replay target exactly once; failure/stale cleanup must not");
    BOOL retirementSucceeded = !contextMismatch &&
        ([event isEqual:@"closed"] || [event isEqual:@"closed-keepalive"]);
    assert((root.pendingRoleRequest != nil) == retirementSucceeded &&
        "role continuation requires an exact successful retiring context");
    assert(root.pendingOpenRequests.count == 0);
    assert(root.workersByBundle[@"old.A"] == nil);
    assert(root.pendingInteractiveReplacementBundleIdentifier == nil);
    assert(!victim.context.transitionInFlight || contextMismatch);
    if (expectOpen) {
        assert(!outcome.terminal && !outcome.windowCommitted && root.activeNotificationOutcome == outcome);
        assert([root.routedRequestIdentifier isEqual:@"request.B"]);
    } else {
        assert(outcome.terminal && !outcome.success);
        if (newerRequest) assert(root.activeNotificationOutcome == replacement && !replacement.terminal);
    }
}
static void RunOptionalContinuationFailure(BOOL newerUserTarget) {
    routeCalls = 0;
    MFSmallWindowService *root = [MFSmallWindowService new];
    root.routerMode = YES; root.routerTransitionInFlight = YES;
    root.routerTransitionBundleIdentifier = @"new.B";
    root.launcherController = [Launcher new];
    root.sessionRegistry = [MFSmallWindowSessionRegistry new];
    root.pendingOpenRequests = [NSMutableArray arrayWithObject:MFTestPendingOpen(@{
        @"bundleIdentifier": @"new.B", @"source": @2,
        @"internalReplacementReplay": @(!newerUserTarget)
    })];
    [root finishRouterTransitionForBundleIdentifier:@"new.B" reason:@"close-failed"];
    assert(routeCalls == (newerUserTarget ? 1u : 0u));
    assert(root.pendingOpenRequests.count == 0);
}
int main(void) { @autoreleasepool {
    Run(@"closed-keepalive", NO, NO, YES);
    Run(@"closed", NO, NO, YES);
    Run(@"close-failed", NO, NO, NO);
    Run(@"closed-keepalive", YES, NO, NO);
    Run(@"closed-keepalive", NO, YES, NO);
    RunOptionalContinuationFailure(NO);
    RunOptionalContinuationFailure(YES);
    puts("MFSmallWindowReplacementOutcomeTests passed");
} }
'''
(out/'replacement.m').write_text(source + main)
PY
cc -I "$(dirname -- "$0")/fixtures" -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation \
    -I "$MF_PROJECT_DIR/SmallWindow/Core" "$MF_REPLACE_TMP/replacement.m" \
    "$MF_PROJECT_DIR/SmallWindow/Core/MFSmallWindowRequestOutcome.m" \
    "$MF_PROJECT_DIR/SmallWindow/Core/MFSmallWindowRequest.m" \
    "$MF_PROJECT_DIR/SmallWindow/Core/MFSmallWindowSurfaceLease.c" \
    -o "$MF_REPLACE_TMP/replacement"
"$MF_REPLACE_TMP/replacement"
