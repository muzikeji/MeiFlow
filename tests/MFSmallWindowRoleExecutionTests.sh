#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-role-execution.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
python3 - "$MF_ROOT" "$MF_TMP/test.m" <<'PY'
from pathlib import Path
import sys
r=Path(sys.argv[1]);body=(r/'SmallWindow/Service/MFSmallWindowService+RoleInteraction.inc').read_text().split('- (NSArray<NSValue *> *)globalInputExclusionRectsForPresenter:')[0]
router=(r/'SmallWindow/Service/MFSmallWindowService+Router.inc').read_text()
a=router.index('- (void)supersedePendingOpenContinuationsWithReason:');b=router.index('\n- (',a+2)
body=router[a:b]+'\n'+body
head=r'''#import <Foundation/Foundation.h>
#import "MFSmallWindowRouterStateStub.h"
#import "MFSmallWindowSessionRegistry.h"
#import "MFSmallWindowRequestOutcome.h"
#import "MFSmallWindowWorkspaceIssuanceGate.h"
#include <assert.h>
static BOOL MFSmallWindowPreferenceBool(NSString *key,BOOL fallback){(void)key;return fallback;}
static BOOL testLocked, testOverlay;
typedef NSUInteger MFSystemLockStateResolution;
static const MFSystemLockStateResolution MFSystemLockStateResolutionUnlocked=1;
static __attribute__((unused)) MFSystemLockStateResolution MFResolveSystemLockState(NSString **route){(void)route;return testLocked?0:MFSystemLockStateResolutionUnlocked;}
static __attribute__((unused)) BOOL MFSystemOverlayOccludesStablePresentations(NSDictionary **details){(void)details;return testOverlay;}

@interface Presenter:NSObject
@property NSUInteger anchorClears;
- (void)clearPendingMiniAnchorOverride;
- (void)clearNotificationFailureMessage;
@end
@implementation Presenter
- (void)clearNotificationFailureMessage {}
- (void)clearPendingMiniAnchorOverride { self.anchorClears++; }
@end
@interface Context:NSObject
@property BOOL sceneDestructionInvalidated,transitionInFlight;
@property(strong) MFSmallWindowWorkspaceIssuanceGate *pendingWorkspaceRestorationGate;
@property(copy) void (^pendingWorkspaceRestorationCancellation)(BOOL, NSString *);
- (void)cancelPendingWorkspaceRestorationWithReason:(NSString *)reason;
@property(copy) NSString *bundleIdentifier;
@property(copy) NSString *contextIdentifier;
@property(strong) Presenter *presenter;
@end
@implementation Context
/* CONTEXT_CANCELLATION */
@end
@interface Launcher:NSObject
- (void)setInputSuppressedForTransition:(BOOL)b;
@end
@implementation Launcher
- (void)setInputSuppressedForTransition:(BOOL)b {(void)b;}
@end
@interface MFSmallWindowService:NSObject
@property(copy) NSString *pendingInitialMiniBundleIdentifier;
@property BOOL routerMode;
@property BOOL switcherVisualOcclusionActive;
@property BOOL pendingFloatingIntentDrainScheduled;
@property BOOL routerTransitionInFlight;
@property BOOL routerTransitionRequiresGeneration;
@property BOOL lockStateRecoveryInFlight;
@property BOOL lockStateRecoveryWitnessArmed;
@property(copy) NSDictionary *pendingLauncherIntent;
@property(strong) NSMutableArray *pendingOpenRequests;
@property NSUInteger routerTransitionGeneration;
@property NSUInteger pendingLauncherIntentGeneration;
@property(copy) NSString *routerTransitionBundleIdentifier;
@property(strong) Context *context;
@property(strong) MFSmallWindowService *router;
@property(strong) MFSmallWindowSessionRegistry *sessionRegistry;
@property(strong) NSMutableDictionary *workersByBundle;
@property(strong) NSMutableArray *closed;
@property(strong) Launcher *launcherController;
@property(copy) NSDictionary *pendingRoleRequest;
@property(strong) MFSmallWindowRequestOutcome *activeNotificationOutcome;
@property NSUInteger moves;
@property NSUInteger exchanges;
@property NSUInteger fullscreenCalls;
@property BOOL rejectsFullscreen;
- (void)requestRoleChangeForWorker:(MFSmallWindowService*)worker action:(MFSmallWindowRoleAction)action;
- (BOOL)drainPendingRoleRequest;
- (void)drainPendingRouterRequest;
@end
MF_ROUTER_STATE_STUB(MFSmallWindowService)
@implementation MFSmallWindowService
- (void)drainPendingRouterRequest { [self drainPendingRoleRequest]; }
- (void)finishNotificationRequestWithIdentifier:(NSString*)i reason:(NSString*)r superseded:(BOOL)s {(void)i;(void)r;(void)s;}
- (void)requestCloseWorker:(MFSmallWindowService*)v reason:(NSString*)r {assert([r isEqual:@"role-slot-replaced-to-background"]);[self.closed addObject:v.context.bundleIdentifier];self.routerTransitionInFlight=YES;}
- (void)reconcileKeyboardExternalizationStateForReason:(NSString*)r {(void)r;}
- (BOOL)exchangeInteractiveRecord:(MFSmallWindowSessionRecord*)a withMountedRecord:(MFSmallWindowSessionRecord*)b preserveInteractivePendingAnchor:(BOOL)p error:(NSError**)e {(void)p;self.exchanges++;return [self.sessionRegistry exchangeInteractiveRecord:a withMountedRecord:b focusedAtDate:[NSDate date] error:e];}
- (void)finishRouterTransitionForBundleIdentifier:(NSString*)b reason:(NSString*)r {(void)b;assert([r isEqual:@"role-intent-completed"]);self.routerTransitionInFlight=NO;}
- (void)moveTo:(MFSmallWindowSessionPresentation)p {self.moves++;MFSmallWindowSessionRecord *r=[self.router.sessionRegistry recordForBundleIdentifier:self.context.bundleIdentifier];assert([self.router.sessionRegistry updateRecord:r presentation:p error:nil]);}
- (void)enterFullscreen {
    assert(!self.router.routerTransitionInFlight && "native fullscreen admission must acquire its own transaction");
    self.fullscreenCalls++;
    if (!self.rejectsFullscreen) self.router.routerTransitionInFlight=YES;
}
- (void)performMinimizeActiveWindow {[self moveTo:MFSmallWindowSessionPresentationMini];}
- (void)performRestoreMinimizedActiveWindow {[self moveTo:MFSmallWindowSessionPresentationMini];}
- (void)performHideActiveWindowAtEdge {[self moveTo:MFSmallWindowSessionPresentationEdgeHidden];}
'''
main=r'''
@end
static MFSmallWindowService *fixture(void) {
 MFSmallWindowService *root=[MFSmallWindowService new];root.routerMode=YES;root.sessionRegistry=[[MFSmallWindowSessionRegistry alloc] initWithMaximumFloatingSessionCount:3];root.workersByBundle=[NSMutableDictionary new];root.closed=[NSMutableArray new];root.pendingOpenRequests=[NSMutableArray new];root.launcherController=[Launcher new];
 NSArray *names=@[@"a",@"b",@"c"];
 for (NSUInteger n=0;n<3;n++){NSString *name=names[n];MFSmallWindowService *w=[MFSmallWindowService new];w.router=root;w.context=[Context new];w.context.presenter=[Presenter new];w.context.bundleIdentifier=name;w.context.contextIdentifier=[name stringByAppendingString:@"-context"];root.workersByBundle[name]=w;MFSmallWindowSessionRecord *r=[root.sessionRegistry admitBundleIdentifier:name atDate:[NSDate date] error:nil];assert(r);r.sessionContext=w.context;assert([root.sessionRegistry updateRecord:r presentation:(MFSmallWindowSessionPresentation)(n+1) error:nil]);r.transitionInFlight=NO;}
 return root;
}
static void retired(MFSmallWindowService *r,NSString *name){MFSmallWindowSessionRecord *v=[r.sessionRegistry recordForBundleIdentifier:name];assert([r.sessionRegistry removeRecord:v error:nil]);[r.workersByBundle removeObjectForKey:name];r.routerTransitionInFlight=NO;[r drainPendingRoleRequest];}
int main(void){@autoreleasepool{
 for (NSUInteger issued=0; issued<2; issued++) {
  MFSmallWindowService *root=fixture();root.routerTransitionInFlight=YES;
  Context *old=[root.workersByBundle[@"a"] context];
  MFSmallWindowWorkspaceIssuanceGate *gate=[[MFSmallWindowWorkspaceIssuanceGate alloc]initWithGeneration:1 reservationIdentifier:@"role-rollback"];
  old.pendingWorkspaceRestorationGate=gate;if(issued)assert([gate beginIssuance]);
  __block NSUInteger callbacks=0;
  old.pendingWorkspaceRestorationCancellation=^(BOOL began, NSString *reason){
   (void)reason;callbacks++;assert(began==(issued!=0));
   assert([root.pendingRoleRequest[@"bundleIdentifier"]isEqual:@"b"] &&
      "replacement role must be stored before synchronous old cleanup");
  };
  [root requestRoleChangeForWorker:root.workersByBundle[@"b"] action:MFSmallWindowRoleActionRestoreMini];
  assert(callbacks==1 && !old.pendingWorkspaceRestorationGate &&
      "a newer role must release old optional restoration ownership");
  if(!issued)assert(![gate beginIssuance] && "cancelled role rollback cannot issue Workspace work later");
 }
 MFSmallWindowService *r=fixture();MFSmallWindowService *a=r.workersByBundle[@"a"];
 [r requestRoleChangeForWorker:a action:MFSmallWindowRoleActionYieldToWorkspace];
 assert(([r.closed isEqual:@[@"b"]]));assert(a.moves==0 && r.exchanges==0);
 retired(r,@"b");assert(a.moves==1 && [r.sessionRegistry.miniRecord.bundleIdentifier isEqual:@"a"]);assert(!r.sessionRegistry.interactiveRecord);assert([r.sessionRegistry.edgeHiddenRecord.bundleIdentifier isEqual:@"c"]);
 r=fixture();a=r.workersByBundle[@"a"];
 [r requestRoleChangeForWorker:a action:MFSmallWindowRoleActionMinimize];
 assert(r.exchanges==0 && ([r.closed isEqual:@[@"b"]]) && a.moves==0);
 assert([r.sessionRegistry.interactiveRecord.bundleIdentifier isEqual:@"a"]);
 retired(r,@"b");
 assert(a.moves==1 && !r.sessionRegistry.interactiveRecord && [r.sessionRegistry.miniRecord.bundleIdentifier isEqual:@"a"]);
 assert([r.sessionRegistry.edgeHiddenRecord.bundleIdentifier isEqual:@"c"]);
 r=fixture();[r requestRoleChangeForWorker:r.workersByBundle[@"b"] action:MFSmallWindowRoleActionHideAtEdge];assert(([r.closed isEqual:@[@"c"]]));retired(r,@"c");assert([r.sessionRegistry.edgeHiddenRecord.bundleIdentifier isEqual:@"b"]);assert([r.sessionRegistry.interactiveRecord.bundleIdentifier isEqual:@"a"]);
 r=fixture();[r requestRoleChangeForWorker:r.workersByBundle[@"c"] action:MFSmallWindowRoleActionRestoreMini];assert(([r.closed isEqual:@[@"b"]]));retired(r,@"b");assert([r.sessionRegistry.miniRecord.bundleIdentifier isEqual:@"c"]);assert([r.sessionRegistry.interactiveRecord.bundleIdentifier isEqual:@"a"]);
 // Repeated capsule taps during Mini retirement keep one restore intent.
 r=fixture();MFSmallWindowService *edge=r.workersByBundle[@"c"];
 [r requestRoleChangeForWorker:edge action:MFSmallWindowRoleActionRestoreMini];
 [r requestRoleChangeForWorker:edge action:MFSmallWindowRoleActionRestoreMini];
 assert(r.closed.count==1 && edge.moves==0);retired(r,@"b");
 assert(edge.moves==1 && [r.sessionRegistry.interactiveRecord.bundleIdentifier isEqual:@"a"]);
 [r requestRoleChangeForWorker:edge action:MFSmallWindowRoleActionRestoreMini];assert(edge.moves==1);
 // A same-bundle replacement must not inherit the removed capsule's request.
 r=fixture();edge=r.workersByBundle[@"c"];
 [r requestRoleChangeForWorker:edge action:MFSmallWindowRoleActionRestoreMini];
 assert([r.sessionRegistry removeRecord:[r.sessionRegistry recordForBundleIdentifier:@"c"] error:nil]);
 MFSmallWindowService *replacement=[MFSmallWindowService new];replacement.router=r;replacement.context=[Context new];
 replacement.context.bundleIdentifier=@"c";replacement.context.contextIdentifier=@"c-replacement";replacement.context.presenter=[Presenter new];
 r.workersByBundle[@"c"]=replacement;
 MFSmallWindowSessionRecord *newRecord=[r.sessionRegistry admitBundleIdentifier:@"c" atDate:NSDate.date error:nil];
 newRecord.sessionContext=replacement.context;assert([r.sessionRegistry updateRecord:newRecord presentation:MFSmallWindowSessionPresentationEdgeHidden error:nil]);newRecord.transitionInFlight=NO;
 retired(r,@"b");assert(edge.moves==0 && replacement.moves==0 && r.sessionRegistry.edgeHiddenRecord==newRecord);
 // Temporary lock defers Edge restoration without prematurely retiring Mini.
 r=fixture();edge=r.workersByBundle[@"c"];testLocked=YES;
 [r requestRoleChangeForWorker:edge action:MFSmallWindowRoleActionRestoreMini];assert(r.closed.count==0 && edge.moves==0);
 testLocked=NO;[r drainPendingRoleRequest];assert(r.closed.count==1);retired(r,@"b");assert(edge.moves==1);
 r=fixture();a=r.workersByBundle[@"a"];[r requestRoleChangeForWorker:a action:MFSmallWindowRoleActionYieldToWorkspace];[r.sessionRegistry removeRecord:[r.sessionRegistry recordForBundleIdentifier:@"a"] error:nil];[r.workersByBundle removeObjectForKey:@"a"];retired(r,@"b");assert(a.moves==0 && "stale target may not reappear after victim retirement");
 r=fixture();r.lockStateRecoveryInFlight=YES;r.pendingLauncherIntent=@{@"bundleIdentifier":@"new"};[r.pendingOpenRequests addObject:@{@"bundleIdentifier":@"new"}];
 [r requestRoleChangeForWorker:r.workersByBundle[@"a"] action:MFSmallWindowRoleActionYieldToWorkspace];assert(r.closed.count==0&&r.pendingOpenRequests.count==0&&r.pendingLauncherIntent==nil);[r drainPendingRoleRequest];assert(r.closed.count==0);r.lockStateRecoveryInFlight=NO;[r drainPendingRoleRequest];assert(([r.closed isEqual:@[@"b"]]));
 // New fullscreen intent supersedes an outside yield while old Mini retires.
 r=fixture();a=r.workersByBundle[@"a"];
 [r requestRoleChangeForWorker:a action:MFSmallWindowRoleActionYieldToWorkspace];
 [r requestRoleChangeForWorker:a action:MFSmallWindowRoleActionFullscreen];
 retired(r,@"b");
 assert(a.moves==0 && a.fullscreenCalls==1 && r.routerTransitionInFlight);
 assert([r.sessionRegistry.interactiveRecord.bundleIdentifier isEqual:@"a"]);
 assert([r.sessionRegistry.edgeHiddenRecord.bundleIdentifier isEqual:@"c"]);
 // Native rejection leaves no pending old yield and cannot minimize later.
 r=fixture();a=r.workersByBundle[@"a"];a.rejectsFullscreen=YES;
 [r requestRoleChangeForWorker:a action:MFSmallWindowRoleActionYieldToWorkspace];
 [r requestRoleChangeForWorker:a action:MFSmallWindowRoleActionFullscreen];retired(r,@"b");
 assert(a.moves==0 && a.fullscreenCalls==1 && !r.routerTransitionInFlight && r.pendingRoleRequest==nil);
 // Lock recovery defers fullscreen through the same exact-context mailbox.
 r=fixture();a=r.workersByBundle[@"a"];r.lockStateRecoveryWitnessArmed=YES;
 [r requestRoleChangeForWorker:a action:MFSmallWindowRoleActionFullscreen];assert(a.fullscreenCalls==0);
 r.lockStateRecoveryWitnessArmed=NO;[r drainPendingRoleRequest];assert(a.fullscreenCalls==1);
 r=fixture();a=r.workersByBundle[@"a"];
 [r requestRoleChangeForWorker:a action:MFSmallWindowRoleActionYieldToWorkspace];
 r.switcherVisualOcclusionActive=YES;retired(r,@"b");
 assert(a.moves==0 && r.pendingRoleRequest!=nil && r.closed.count==1 && "occlusion must defer, never treat temporary input loss as corruption");
 r.switcherVisualOcclusionActive=NO;[r drainPendingRoleRequest];assert(a.moves==1);
 r=fixture();a=r.workersByBundle[@"a"];testOverlay=YES;
 [r requestRoleChangeForWorker:a action:MFSmallWindowRoleActionYieldToWorkspace];assert(r.closed.count==0 && r.pendingRoleRequest!=nil);
 testOverlay=NO;testLocked=YES;[r drainPendingRoleRequest];assert(r.closed.count==0);
 testLocked=NO;[r drainPendingRoleRequest];assert(r.closed.count==1);
 // Visibility notifications schedule one deferred drain after UIKit unwinds.
 MFSmallWindowService *resumed=fixture();resumed.switcherVisualOcclusionActive=YES;
 [resumed requestRoleChangeForWorker:resumed.workersByBundle[@"a"] action:MFSmallWindowRoleActionMinimize];
 [resumed schedulePendingFloatingIntentDrain];[resumed schedulePendingFloatingIntentDrain];
 resumed.switcherVisualOcclusionActive=NO;
 MFSmallWindowService *stale=fixture();stale.switcherVisualOcclusionActive=YES;
 MFSmallWindowService *oldWorker=stale.workersByBundle[@"a"];
 [stale requestRoleChangeForWorker:oldWorker action:MFSmallWindowRoleActionFullscreen];
 [stale schedulePendingFloatingIntentDrain];
 [stale.sessionRegistry removeRecord:[stale.sessionRegistry recordForBundleIdentifier:@"a"] error:nil];
 [stale.workersByBundle removeObjectForKey:@"a"];stale.switcherVisualOcclusionActive=NO;
 dispatch_async(dispatch_get_main_queue(), ^{
  assert(resumed.exchanges==0 && resumed.pendingRoleRequest!=nil && !resumed.pendingFloatingIntentDrainScheduled);
  assert(([resumed.closed isEqual:@[@"b"]]));retired(resumed,@"b");
  assert(resumed.pendingRoleRequest==nil && [resumed.sessionRegistry.miniRecord.bundleIdentifier isEqual:@"a"]);
  assert(oldWorker.fullscreenCalls==0 && stale.pendingRoleRequest==nil);
  MFSmallWindowService *cleanupRoot=fixture();MFSmallWindowService *dying=cleanupRoot.workersByBundle[@"a"],*moving=cleanupRoot.workersByBundle[@"b"];
 dying.context.sceneDestructionInvalidated=YES;dying.context.transitionInFlight=YES;
 [cleanupRoot.sessionRegistry recordForBundleIdentifier:@"a"].transitionInFlight=YES;
 [cleanupRoot requestRoleChangeForWorker:moving action:MFSmallWindowRoleActionHideAtEdge];
 assert(cleanupRoot.pendingRoleRequest!=nil&&cleanupRoot.closed.count==0&&moving.moves==0);
 [cleanupRoot drainPendingRoleRequest];assert(cleanupRoot.pendingRoleRequest!=nil&&cleanupRoot.closed.count==0);
 retired(cleanupRoot,@"a");assert(([cleanupRoot.closed isEqual:@[@"c"]]));retired(cleanupRoot,@"c");
 assert(moving.moves==1&&[cleanupRoot.sessionRegistry.edgeHiddenRecord.bundleIdentifier isEqual:@"b"]);
 puts("PASS role intent waits for Scene cleanup and preserves its target");
 puts("MFSmallWindowRoleExecutionTests passed");exit(0);
 });
 [NSRunLoop.mainRunLoop run];
}}
'''
ctx=(r/'SmallWindow/Core/MFSmallWindowSessionContext.m').read_text();ca=ctx.index('- (void)cancelPendingWorkspaceRestorationWithReason:');cb=ctx.index('\n- (',ca+2)
Path(sys.argv[2]).write_text((head+body+main).replace('/* CONTEXT_CANCELLATION */',ctx[ca:cb]))
PY
cc -I "$(dirname -- "$0")/fixtures" -fobjc-arc -Wall -Wextra -Werror -framework Foundation -I "$MF_ROOT/SmallWindow/Core" \
 "$MF_ROOT/SmallWindow/Core/MFSmallWindowWorkspaceIssuanceGate.m" \
 "$MF_ROOT/SmallWindow/Core/MFSmallWindowSessionRegistry.m" "$MF_TMP/test.m" -o "$MF_TMP/test"
"$MF_TMP/test"
