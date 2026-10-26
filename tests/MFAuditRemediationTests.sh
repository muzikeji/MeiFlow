#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-remediation.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
python3 - "$MF_ROOT" "$MF_TMP" <<'PY'
from pathlib import Path
import sys
r,out=map(Path,sys.argv[1:])
s=(r/'SmallWindow/Service/MFSmallWindowBundleSession+FullscreenHandoff.inc').read_text()
a=s.index('- (void)awaitFullscreenVisualForCoordinator:');b=s.index('\n- (void)issueFullscreenWorkspaceForCoordinator:',a)
fixture=r'''#import <Foundation/Foundation.h>
#import "MFSmallWindowSurfaceLease.h"
#include "MFAsyncOperationPolicy.h"
#include <assert.h>
static NSMutableArray *scheduled;
static void Schedule(dispatch_time_t t,dispatch_queue_t q,dispatch_block_t b){(void)t;(void)q;[scheduled addObject:[b copy]];}
#define dispatch_after Schedule
enum { MFWorkspaceHandoffPhasePrepared=0, MFWorkspaceHandoffPhaseRequestIssued=1 };
@interface MFWorkspaceHandoffTransaction:NSObject
@property NSUInteger generation,phase;
@property BOOL failed;
- (void)markRolledBackWithReason:(NSString *)reason;
@end
@implementation MFWorkspaceHandoffTransaction
- (void)markRolledBackWithReason:(NSString *)reason{(void)reason;self.failed=YES;}
@end
@interface Presenter:NSObject
@property BOOL fullscreenVisualReady,restored;
- (void)restoreLiveLightweightAfterFullscreenFailureWithCompletion:(dispatch_block_t)completion;
@end
@implementation Presenter
- (void)restoreLiveLightweightAfterFullscreenFailureWithCompletion:(dispatch_block_t)completion{self.restored=YES;if(completion)completion();}
@end
@interface MFSmallWindowCoordinator:NSObject @end
@implementation MFSmallWindowCoordinator @end
@interface MFSmallWindowSessionContext:NSObject
@property MFSmallWindowCoordinator *coordinator;
@property MFWorkspaceHandoffTransaction *activeWorkspaceHandoff;
@property Presenter *presenter;
@property NSUInteger workspaceHandoffGeneration;
@property MFSmallWindowSurfaceLease surfaceLease;
- (MFSmallWindowSurfaceLease *)surfaceLeasePointer;
@end
@implementation MFSmallWindowSessionContext
- (MFSmallWindowSurfaceLease *)surfaceLeasePointer{return &_surfaceLease;}
@end
@interface Service:NSObject
@property Service *router;
@property MFSmallWindowSessionContext *context;
@property NSUInteger issued,cancelled;
@end
@implementation Service
- (void)issueFullscreenWorkspaceForCoordinator:(MFSmallWindowCoordinator *)coordinator transaction:(MFWorkspaceHandoffTransaction *)transaction{(void)coordinator;self.issued++;transaction.phase=MFWorkspaceHandoffPhaseRequestIssued;}
- (void)cancelPreparedFullscreenForWorker:(id)worker reason:(NSString *)reason{(void)worker;(void)reason;self.cancelled++;}
/* METHOD */
@end
int main(void){@autoreleasepool{
 scheduled=[NSMutableArray array];Service *s=[Service new];s.router=s;s.context=[MFSmallWindowSessionContext new];
 s.context.coordinator=[MFSmallWindowCoordinator new];s.context.presenter=[Presenter new];
 MFWorkspaceHandoffTransaction *t=[MFWorkspaceHandoffTransaction new];t.generation=1;s.context.workspaceHandoffGeneration=1;s.context.activeWorkspaceHandoff=t;
 [s awaitFullscreenVisualForCoordinator:s.context.coordinator transaction:t deadline:[NSDate dateWithTimeIntervalSinceNow:3]];
 assert(s.issued==0&&scheduled.count==1);
 // A replaceable animation may finish after a display reflow; no callback is required.
 s.context.presenter.fullscreenVisualReady=YES;dispatch_block_t block=scheduled.firstObject;[scheduled removeAllObjects];block();
 assert(s.issued==1);block();assert(s.issued==1);
 t.phase=0;s.context.presenter.fullscreenVisualReady=NO;
 [s awaitFullscreenVisualForCoordinator:s.context.coordinator transaction:t deadline:[NSDate distantPast]];
 assert(t.failed && s.context.activeWorkspaceHandoff==nil && s.cancelled==1 && s.context.presenter.restored);
 s.context.activeWorkspaceHandoff=[MFWorkspaceHandoffTransaction new];block();assert(s.issued==1);
 s.router=nil;puts("PASS fullscreen preparation: reflow continuation, exactly once, deadline and replacement");
}}
'''
(out/'prepare.m').write_text(fixture.replace('/* METHOD */',s[a:b]))
PY
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation -I "$MF_ROOT/SmallWindow/Core" -I "$MF_ROOT/Runtime" "$MF_TMP/prepare.m" "$MF_ROOT/SmallWindow/Core/MFSmallWindowSurfaceLease.c" "$MF_ROOT/Runtime/MFAsyncOperationPolicy.c" -o "$MF_TMP/prepare"
"$MF_TMP/prepare"
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation "$MF_ROOT/tests/MFResetFailureRecoveryTests.m" -o "$MF_TMP/reset"
"$MF_TMP/reset"
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation -I "$MF_ROOT" "$MF_ROOT/tests/MFNotificationUnreadQueueTests.m" "$MF_ROOT/QuickReply/SpringBoard/MFNotificationUnreadQueue.m" "$MF_ROOT/SmallWindow/Geometry/MFSmallWindowPresentationGeometry.c" "$MF_ROOT/SmallWindow/Geometry/MFSmallWindowTransitionGeometry.c" -o "$MF_TMP/queue"
"$MF_TMP/queue"
