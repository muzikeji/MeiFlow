#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-handoff-refresh.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
python3 - "$MF_ROOT" "$MF_TMP/test.m" <<'PY'
from pathlib import Path
import sys
r=Path(sys.argv[1]);s=(r/'SmallWindow/Scene/MFSceneOwnerHandoffController.m').read_text();a=s.index('- (BOOL)refreshSourceForExactScene:');b=s.index('\n- (',a+3);fa=s.index('- (void)forgetClosedHandoff:');fb=s.index('\n- (',fa+3)
head='''#import <Foundation/Foundation.h>
#ifndef MFVerboseLog
#define MFVerboseLog(...) NSLog(__VA_ARGS__)
#endif
#include <assert.h>
static NSUInteger seedCalls,presenterCalls,cleanupCalls;
@interface Lease:NSObject
@property BOOL active;
@end
@implementation Lease @end
@interface MFSceneSurfaceHandoff:NSObject
@property BOOL claimed,closed;
@property(strong) Lease *executionLease,*presentationLease;
@end
@implementation MFSceneSurfaceHandoff @end
@interface Presenter:NSObject
@property(strong) id scene;
@property(copy) NSDictionary *evidence;
@end
@implementation Presenter @end
@interface MFSceneOwnerHandoffShadowState:NSObject
@property BOOL known,continuityValid;
@property NSUInteger sequence;
@property(strong) Presenter *lastPresenter;
@end
@implementation MFSceneOwnerHandoffShadowState @end
static id MFSceneOwnerHandoffObjectGetter(id o,NSString *key,id ignored){(void)ignored;return [o valueForKey:key];}
static NSDictionary *MFSceneOwnerHandoffPresenterEvidenceV148(Presenter *p){return p.evidence;}
static NSString *MFSceneOwnerHandoffObjectToken(id o){return [NSString stringWithFormat:@"%p",(__bridge void*)o];}
static NSString *MFSceneOwnerHandoffRuntimeObjectToken(id o){return MFSceneOwnerHandoffObjectToken(o);}
@class Controller;
typedef Controller MFSceneOwnerHandoffController;
@interface Controller:NSObject
@property(strong) NSMapTable *shadowStates;
@property BOOL claimed;
@property BOOL preparationWorker;
@property(strong) NSMutableDictionary *preparationWorkers;
@property(strong) NSMapTable *knownHandoffsByScene;
@property(strong) MFSceneSurfaceHandoff *activeSceneSurfaceHandoffV163;
@property NSUInteger retainedLayerPresenterGenerationV154;
@property(strong) NSDictionary *authorizedSourceRefreshObservation;
@property(strong) id retainedLayerTargetV153;
@property(copy) NSString *retainedLayerTargetSceneTokenV153,*retainedLayerTargetPresenterTokenV153;
@end
@implementation Controller
- (id)preparationWorkerForScene:(id)s create:(BOOL)c{(void)s;(void)c;return nil;}
- (void)pruneIdlePreparationWorkers{}
- (void)cleanupActiveOwnerV162ForGeneration:(NSUInteger)g reason:(NSString*)r{assert(g==9&&r.length);cleanupCalls++;}
- (BOOL)hasClaimedActiveSceneSurfaceHandoffV164ForScene:(id)s{(void)s;return self.claimed;}
- (void)maybeCreateRetainedLayerTargetV153ForObservation:(NSDictionary*)o{
 assert(self.authorizedSourceRefreshObservation==o);
 assert([o[@"handoffTransition"] isEqual:@"verified-current-source-refresh"]);
 seedCalls++;self.retainedLayerTargetV153=[NSObject new];
 self.retainedLayerTargetSceneTokenV153=MFSceneOwnerHandoffObjectToken(o[@"sceneObject"]);
 self.retainedLayerTargetPresenterTokenV153=o[@"newPresenterEvidence"][@"presenterToken"];
}
- (void)maybeCreateInactiveLayerPresenterV154ForObservation:(NSDictionary*)o{assert(o==self.authorizedSourceRefreshObservation);presenterCalls++;}
'''
main='''
@end
int main(void){@autoreleasepool{
 Controller*c=[Controller new];c.preparationWorker=YES;c.shadowStates=[NSMapTable strongToStrongObjectsMapTable];id scene=[NSObject new],owner=[NSObject new];
 MFSceneOwnerHandoffShadowState *state=[MFSceneOwnerHandoffShadowState new];state.known=YES;state.continuityValid=YES;state.sequence=5;
 Presenter *presenter=[Presenter new];presenter.scene=scene;presenter.evidence=@{@"relevantApplicationPresenter":@YES,@"identifier":@"SBDeviceApplicationSceneViewController:real-native",@"presenterToken":@"native-1",@"viewEvidence":@{@"concreteRemoteLayerEvidence":@YES,@"rootWindowToken":@"native-window"}};state.lastPresenter=presenter;[c.shadowStates setObject:state forKey:owner];
 assert([c refreshSourceForExactScene:scene]);assert(seedCalls==1&&presenterCalls==1&&!c.authorizedSourceRefreshObservation);
 // An expired preparation cache can be rebuilt without a new native setter.
 c.retainedLayerTargetV153=nil;assert([c refreshSourceForExactScene:scene]);assert(seedCalls==2&&state.sequence==5);
 c.claimed=YES;assert(![c refreshSourceForExactScene:scene]);c.claimed=NO;
 state.continuityValid=NO;assert(![c refreshSourceForExactScene:scene]);state.continuityValid=YES;
 state.known=NO;assert(![c refreshSourceForExactScene:scene]);state.known=YES;
 assert(![c refreshSourceForExactScene:[NSObject new]]);
 id otherOwner=[NSObject new];MFSceneOwnerHandoffShadowState *duplicate=[MFSceneOwnerHandoffShadowState new];duplicate.known=YES;duplicate.continuityValid=YES;duplicate.sequence=4;duplicate.lastPresenter=presenter;[c.shadowStates setObject:duplicate forKey:otherOwner];assert(![c refreshSourceForExactScene:scene]);[c.shadowStates removeObjectForKey:otherOwner];
 presenter.evidence=@{@"relevantApplicationPresenter":@YES,@"identifier":@"meiflow-pre-release-layer-1",@"presenterToken":@"floating",@"viewEvidence":@{@"concreteRemoteLayerEvidence":@YES,@"rootWindowToken":@"floating-window"}};
 assert(![c refreshSourceForExactScene:scene]);assert(seedCalls==2&&presenterCalls==2);
 MFSceneSurfaceHandoff *closed=[MFSceneSurfaceHandoff new];closed.claimed=YES;closed.closed=YES;closed.executionLease=[Lease new];closed.presentationLease=[Lease new];
 c.retainedLayerPresenterGenerationV154=9;c.activeSceneSurfaceHandoffV163=[MFSceneSurfaceHandoff new];[c forgetClosedHandoff:closed];assert(cleanupCalls==0);
 c.activeSceneSurfaceHandoffV163=closed;closed.presentationLease.active=YES;[c forgetClosedHandoff:closed];assert(cleanupCalls==0);
 closed.presentationLease.active=NO;[c forgetClosedHandoff:closed];assert(cleanupCalls==1);
 puts("MFHandoffSourceRefreshTests passed: actual refresh, unique continuous exact native source only, expired cache, claimed/ambiguous/foreign/floating rejection, no shadow sequence mutation");
}}
'''
Path(sys.argv[2]).write_text(head+s[fa:fb]+s[a:b]+main)
PY
cc -fobjc-arc -Wall -Wextra -Werror -framework Foundation "$MF_TMP/test.m" -o "$MF_TMP/test"
"$MF_TMP/test"
