#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-camera-scope.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
python3 - "$MF_ROOT" "$MF_TMP/test.m" <<'PY'
from pathlib import Path
import sys
r,out=map(Path,sys.argv[1:]);s=(r/'SmallWindow/Service/MFSmallWindowService+Diagnostics.inc').read_text();a=s.index('- (void)reconcileCameraAccessScope');body=s[a:]
out.write_text(r'''#import <Foundation/Foundation.h>
#import "MFSmallWindowRouterStateStub.h"
#import "SmallWindow/Core/MFSmallWindowState.h"
#include <assert.h>
static NSInteger lockState=1;static BOOL feature=YES;
enum {MFSystemLockStateResolutionUnlocked=1};
static NSInteger MFResolveSystemLockState(void *unused){(void)unused;return lockState;}
static BOOL MFSmallWindowPreferenceBool(NSString*k,BOOL fallback){(void)k;(void)fallback;return feature;}
static NSArray *published;static BOOL enabled;
@interface MFCameraAccessState:NSObject + (void)publishEntries:(NSArray*)entries enabled:(BOOL)on; @end
@implementation MFCameraAccessState
+ (void)publishEntries:(NSArray*)entries enabled:(BOOL)on{published=entries;enabled=on;}
@end
@interface Presenter:NSObject @property BOOL liveDismissalStarted; @end
@implementation Presenter @end
@interface Coordinator:NSObject @property MFSmallWindowState state; @end
@implementation Coordinator @end
@interface Transaction:NSObject @property BOOL isInFlight;@property NSDate *deadline; @end
@implementation Transaction @end
@interface MFSmallWindowSessionContext:NSObject
@property BOOL sceneDestructionInvalidated,activeHostRevealed;@property Presenter *presenter;@property Coordinator *coordinator;@property Transaction *openTransaction;@property NSString *contextIdentifier;
@end
@implementation MFSmallWindowSessionContext @end
@interface MFSmallWindowSessionRecord:NSObject @property BOOL workspaceFullRetained; @end
@implementation MFSmallWindowSessionRecord @end
@interface Registry:NSObject @property MFSmallWindowSessionRecord *record; - (id)recordForBundleIdentifier:(NSString*)b; @end
@implementation Registry
- (id)recordForBundleIdentifier:(NSString*)b{(void)b;return self.record;}
@end
@interface MFSmallWindowService:NSObject
@property BOOL routerMode,switcherVisualOcclusionActive;@property MFSmallWindowService *router;
@property NSMutableDictionary<NSString*,MFSmallWindowService*> *workersByBundle;@property Registry *sessionRegistry;@property MFSmallWindowSessionContext *context;
@end
MF_ROUTER_STATE_STUB(MFSmallWindowService)
@implementation MFSmallWindowService
'''+body+r'''
@end
int main(void){@autoreleasepool{
 MFSmallWindowService *r=[MFSmallWindowService new],*w=[MFSmallWindowService new];r.routerMode=YES;r.workersByBundle=[@{@"app":w}mutableCopy];r.sessionRegistry=[Registry new];r.sessionRegistry.record=[MFSmallWindowSessionRecord new];
 w.context=[MFSmallWindowSessionContext new];w.context.presenter=[Presenter new];w.context.coordinator=[Coordinator new];w.context.openTransaction=[Transaction new];
 w.context.activeHostRevealed=YES;w.context.coordinator.state=MFSmallWindowStateLightweight;[r reconcileCameraAccessScope];assert(enabled&&published.count==1);
 w.context.coordinator.state=MFSmallWindowStateMini;[r reconcileCameraAccessScope];assert(published.count==1);
 w.context.coordinator.state=MFSmallWindowStateEdgeHidden;[r reconcileCameraAccessScope];assert(published.count==0);
 w.context.coordinator.state=MFSmallWindowStateClosed;w.context.openTransaction.isInFlight=YES;w.context.openTransaction.deadline=[NSDate dateWithTimeIntervalSinceNow:5];[r reconcileCameraAccessScope];assert(published.count==1&&[published[0][@"role"]isEqual:@"opening"]);
 w.context.openTransaction.deadline=[NSDate dateWithTimeIntervalSinceNow:-1];[r reconcileCameraAccessScope];assert(published.count==0);
 w.context.coordinator.state=MFSmallWindowStateLightweight;w.context.presenter.liveDismissalStarted=YES;[r reconcileCameraAccessScope];assert(published.count==0);w.context.presenter.liveDismissalStarted=NO;
 r.sessionRegistry.record.workspaceFullRetained=YES;[r reconcileCameraAccessScope];assert(published.count==0);
 // 448 (B26): the shrink from a MeiFlow fullscreen keeps the retained record
 // until the floating commit; while that open transaction is in flight the
 // App is "opening" and must stay in the scope, because mediaserverd asks for
 // background camera access the moment the App leaves the fullscreen layout.
 w.context.coordinator.state=MFSmallWindowStateMini;w.context.openTransaction.isInFlight=YES;w.context.openTransaction.deadline=[NSDate dateWithTimeIntervalSinceNow:25];
 [r reconcileCameraAccessScope];assert(published.count==1&&[published[0][@"role"]isEqual:@"opening"]&&[published[0][@"deadline"]isKindOfClass:NSDate.class]&&"a retained record with its shrink transaction in flight is opening");
 w.context.openTransaction.deadline=[NSDate dateWithTimeIntervalSinceNow:-1];[r reconcileCameraAccessScope];assert(published.count==0&&"an expired shrink transaction grants nothing");
 w.context.openTransaction.isInFlight=NO;w.context.openTransaction.deadline=nil;[r reconcileCameraAccessScope];assert(published.count==0&&"a retained record without a transaction stays out");
 w.context.coordinator.state=MFSmallWindowStateLightweight;r.sessionRegistry.record.workspaceFullRetained=NO;
 r.switcherVisualOcclusionActive=YES;[r reconcileCameraAccessScope];assert(!enabled&&published.count==0);r.switcherVisualOcclusionActive=NO;
 lockState=2;[r reconcileCameraAccessScope];assert(!enabled&&published.count==0);lockState=1;
 feature=NO;[r reconcileCameraAccessScope];assert(!enabled&&published.count==0);
 puts("PASS production camera scope lifecycle: opening/visible, edge, closing, fullscreen (retained stays out unless its shrink transaction is in flight), switcher, lock and feature disable");
}}
''')
PY
cc -I "$(dirname -- "$0")/fixtures" -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation -I "$MF_ROOT" "$MF_TMP/test.m" -o "$MF_TMP/test"
"$MF_TMP/test"
