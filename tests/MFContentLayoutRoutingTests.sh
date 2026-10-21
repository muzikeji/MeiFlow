#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-content-route.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
python3 - "$MF_ROOT" "$MF_TMP/test.m" <<'PY'
from pathlib import Path
import sys
r,out=map(Path,sys.argv[1:]);s=(r/'SmallWindow/Service/MFSmallWindowService+Lifecycle.inc').read_text();a=s.index('- (void)reconcileContentLayoutForWorker:');b=s.index('\n- (void)handleForegroundDisplay',a)
out.write_text(r'''#import <Foundation/Foundation.h>
#import "MFSmallWindowRouterStateStub.h"
#ifndef MFVerboseLog
#define MFVerboseLog(...) NSLog(__VA_ARGS__)
#endif
#import "Runtime/MFContentLayout.h"
#include <assert.h>
@interface Process:NSObject @property NSInteger pid; @end
@implementation Process @end
@interface Scene:NSObject @property NSString *identifier; @property Process *clientProcess; @end
@implementation Scene @end
@protocol MFHostedSceneSession<NSObject> @property(readonly) id sceneObject; @end
@interface Session:NSObject<MFHostedSceneSession> @property id sceneObject; @end
@implementation Session @end
@interface Coordinator:NSObject @property Session *activeSession; @end
@implementation Coordinator @end
@interface Presenter:NSObject @property BOOL liveDismissalStarted; @property NSUInteger calls; @property NSDictionary *layout; - (void)queueContentLayout:(NSDictionary*)layout; @end
@implementation Presenter
- (void)queueContentLayout:(NSDictionary*)l{self.layout=l;self.calls++;}
@end
@interface MFSmallWindowSessionContext:NSObject
@property BOOL sceneDestructionInvalidated;
@property NSString *bundleIdentifier;
@property Coordinator *coordinator;
@property Presenter *presenter;
@property id expectedDemotionScene;
@property NSInteger contentLayoutPID;
@property uint64_t contentLayoutGeneration;
@end
@implementation MFSmallWindowSessionContext @end
@interface MFSceneStateBridge:NSObject
+ (NSDictionary*)contentLayoutStateForBundle:(NSString*)b scene:(NSString*)s pid:(NSInteger)p;
@end
@implementation MFSceneStateBridge
+ (NSDictionary*)contentLayoutStateForBundle:(NSString*)b scene:(NSString*)s pid:(NSInteger)p{(void)b;(void)s;(void)p;return nil;}
@end
@interface MFSmallWindowService:NSObject
@property MFSmallWindowSessionContext *context;
@property NSMutableDictionary *workersByBundle;
@end
MF_ROUTER_STATE_STUB(MFSmallWindowService)
@implementation MFSmallWindowService
'''+s[a:b]+r'''
@end
int main(void){@autoreleasepool{
 MFSmallWindowService*r=[MFSmallWindowService new],*w=[MFSmallWindowService new];w.context=[MFSmallWindowSessionContext new];w.context.bundleIdentifier=@"app";w.context.presenter=[Presenter new];w.context.coordinator=[Coordinator new];
 Scene*s=[Scene new];s.identifier=@"scene-app";s.clientProcess=[Process new];s.clientProcess.pid=42;
 Session*session=[Session new];session.sceneObject=s;w.context.coordinator.activeSession=session;r.workersByBundle=[@{@"app":w}mutableCopy];
 NSMutableDictionary*state=[@{@"active":@YES,@"bundleIdentifier":@"app",@"sceneIdentifier":@"scene-app",@"geometryGeneration":@3,@"contentLayout":@{@"sourcePID":@42}}mutableCopy];
 [r reconcileContentLayoutForWorker:w state:state];assert(w.context.presenter.calls==1);
 state[@"geometryGeneration"]=@2;[r reconcileContentLayoutForWorker:w state:state];assert(w.context.presenter.calls==1);
 state[@"geometryGeneration"]=@4;state[@"sceneIdentifier"]=@"other-scene";[r reconcileContentLayoutForWorker:w state:state];assert(w.context.presenter.calls==1);
 state[@"sceneIdentifier"]=@"scene-app";state[@"contentLayout"]=@{@"sourcePID":@43};[r reconcileContentLayoutForWorker:w state:state];assert(w.context.presenter.calls==1);
 state[@"contentLayout"]=@{@"sourcePID":@42};w.context.presenter.liveDismissalStarted=YES;[r reconcileContentLayoutForWorker:w state:state];assert(w.context.presenter.calls==1);w.context.presenter.liveDismissalStarted=NO;
 w.context.sceneDestructionInvalidated=YES;[r reconcileContentLayoutForWorker:w state:state];assert(w.context.presenter.calls==1);w.context.sceneDestructionInvalidated=NO;
 [r.workersByBundle removeObjectForKey:@"app"];[r reconcileContentLayoutForWorker:w state:state];assert(w.context.presenter.calls==1);
 r.workersByBundle[@"app"]=w;state[@"active"]=@NO;[r reconcileContentLayoutForWorker:w state:state];assert(w.context.presenter.calls==1);
 state[@"active"]=@YES;[r reconcileContentLayoutForWorker:w state:state];assert(w.context.presenter.calls==2);
 puts("PASS content routing: exact Scene/process/context, stale/replaced/closing/inactive rejection");
}}
''')
PY
cc -I "$(dirname -- "$0")/fixtures" -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation -framework CoreGraphics -I "$MF_ROOT" "$MF_TMP/test.m" -o "$MF_TMP/test"
"$MF_TMP/test"
