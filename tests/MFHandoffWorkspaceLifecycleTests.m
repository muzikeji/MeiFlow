#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import "MFSmallWindowCoordinator.h"
#import "MFSceneExecutionLease.h"
#import "MFScenePresentationLease.h"
#import "MFSceneSurfaceHandoff.h"
#import "MFSceneSurfaceContainerView.h"
#import "MFSceneTaskLifecycleBridge.h"
#import "MFSceneOwnerHandoffController.h"
#include <assert.h>
static NSUInteger nativeBackgroundCalls,detachCalls,executionStarts,executionStops,presenterStops,presenterInvalidations,observerReleases;
static BOOL failPresenterRelease;
static NSMutableArray *releaseSequence;
@interface UIView (LayerForTest)
@property(readonly) CALayer *layer;
@end
static NSString *NSStringFromCGAffineTransform(CGAffineTransform t){return [NSString stringWithFormat:@"%g,%g,%g,%g",t.a,t.b,t.c,t.d];}
#import "SmallWindow/Scene/MFSceneSurfaceHandoffSession.m"
#include "SmallWindow/Core/MFSmallWindowState.c"
@implementation UIView
- (void)removeFromSuperview{}
- (CALayer *)layer{return nil;}
@end
@implementation UIScreen
+ (instancetype)mainScreen{static id s;if(!s)s=[self new];return s;}
@end
@implementation MFSceneSurfaceContainerView
- (instancetype)initWithPresentationView:(UIView*)v{self=[super init];if(self){_presentationView=v;self.bounds=v.bounds;}return self;}
- (BOOL)orientationNormalizationSupported{return YES;}
- (BOOL)orientationNormalizationApplied{return NO;}
- (CGAffineTransform)presentationTransform{return CGAffineTransformIdentity;}
- (CGAffineTransform)orientationNormalizationTransform{return CGAffineTransformIdentity;}
@end
// Only the system boundary is controlled; leases, handoff, session and coordinator are production classes.
@implementation MFSceneTaskLifecycleBridge
+ (instancetype)sharedBridge{static id b;if(!b)b=[self new];return b;}
- (NSString *)beginProtectingSceneObject:(id)s sceneIdentifier:(NSString*)i reason:(NSString*)r{assert(s&&i.length&&r.length);executionStarts++;return NSUUID.UUID.UUIDString;}
- (BOOL)stopProtectingSceneLeaseToken:(NSString*)t reason:(NSString*)r{assert(t.length&&r.length);[releaseSequence addObject:@"execution-end"];executionStops++;return YES;}
@end
@implementation MFSceneOwnerHandoffController
+ (instancetype)sharedController{static id c;if(!c)c=[self new];return c;}
- (void)installHook{}
- (BOOL)consumeAuthoritativeShadowObservation:(NSDictionary*)o{(void)o;return NO;}
- (NSDictionary*)diagnosticSnapshot{return @{};}
- (void)forgetClosedHandoff:(MFSceneSurfaceHandoff*)h{assert(h.closed&&!h.presentationLease.active&&!h.executionLease.active);observerReleases++;}
- (BOOL)refreshSourceForExactScene:(id)s{(void)s;return YES;}
@end
void MFSceneSystemBackgroundTransitionPerform(id s,id h,id p,NSTimeInterval t,MFSceneSystemBackgroundTransitionCompletion c){(void)s;(void)h;(void)p;(void)t;nativeBackgroundCalls++;if(c)c(@{},nil);}
@interface NativeScene:NSObject
@property(copy) NSString *identifier;
@end
@implementation NativeScene @end
@interface NativePresenter:NSObject
- (void)deactivate;
- (void)invalidate;
@end
@implementation NativePresenter
- (void)deactivate{assert(executionStops<executionStarts);[releaseSequence addObject:@"native-deactivate"];presenterStops++;if(failPresenterRelease)[NSException raise:@"native-release" format:@"controlled failure"];}
- (void)invalidate{[releaseSequence addObject:@"native-invalidate"];presenterInvalidations++;}
@end
@interface TestShell:NSObject<MFSmallWindowPresenting> @end
@implementation TestShell
- (BOOL)attachHostView:(UIView*)v forRequest:(MFSmallWindowRequest*)r error:(NSError**)e{(void)v;(void)r;(void)e;return YES;}
- (void)detachHostViewForRequest:(MFSmallWindowRequest*)r{assert(r);[releaseSequence addObject:@"shell-detach"];detachCalls++;}
- (void)performWorkspaceVisualTransfer:(dispatch_block_t)transfer{[releaseSequence addObject:@"transaction-begin"];transfer();[releaseSequence addObject:@"transaction-end"];}
@end
static void pump(BOOL(^done)(void)){
 NSDate *deadline=[NSDate dateWithTimeIntervalSinceNow:1];while(!done()&&deadline.timeIntervalSinceNow>0)[NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.002]];assert(done());
}
int main(void){@autoreleasepool{
 NativeScene *scene=[NativeScene new];scene.identifier=@"scene:test";id handle=[NSObject new],process=[NSObject new],app=[NSObject new];
 for(int iteration=0;iteration<3;iteration++){
  releaseSequence=[NSMutableArray new];
  BOOL fail=iteration==2;failPresenterRelease=fail;
  UIView *v=[UIView new];v.bounds=CGRectMake(0,0,393,852);NativePresenter *presenter=[NativePresenter new];
  MFScenePresentationLease *p=[[MFScenePresentationLease alloc] initWithScene:scene presenter:presenter presentationView:v contextIdentifier:10+iteration];
  MFSceneExecutionLease *e=[[MFSceneExecutionLease alloc] initWithScene:scene sceneIdentifier:scene.identifier reason:@"test"];
  MFSceneSurfaceHandoff *handoff=[[MFSceneSurfaceHandoff alloc] initWithTransitionIdentifier:@"transition" presentationLease:p executionLease:e];assert([handoff claimForScene:scene]);
  MFSceneSurfaceHandoffSession *session=[[MFSceneSurfaceHandoffSession alloc] initWithBundleIdentifier:@"app" scene:scene sceneHandle:handle clientProcess:process application:app handoff:handoff];
  assert([session respondsToSelector:@selector(relinquishFloatingPresenterAfterWorkspaceCommitWithCompletion:)]&&"every produced session must support cleanup after native fullscreen adoption");
  MFSmallWindowCoordinator *coordinator=[[MFSmallWindowCoordinator alloc] initWithSessionProvider:(id)[NSObject new] presenter:[TestShell new]];
  MFSmallWindowRequest *request=[[MFSmallWindowRequest alloc] initWithRequestIdentifier:NSUUID.UUID.UUIDString bundleIdentifier:@"app" conversationIdentifier:nil source:MFSmallWindowRequestSourceEdgeGesture createdAt:[NSDate date]];
  [coordinator setValue:session forKey:@"activeSession"];[coordinator setValue:request forKey:@"activeRequest"];[coordinator setValue:@(MFSmallWindowStateLightweight) forKey:@"state"];[coordinator setValue:@YES forKey:@"hostViewPresented"];[coordinator setValue:session.hostView forKey:@"hostView"];
  __block BOOL complete=NO;
  [coordinator closeAfterWorkspaceCommitWithCompletion:^(id<MFHostedSceneSession> saved,NSError *error){assert(saved==session);assert((error!=nil)==fail);complete=YES;}];pump(^BOOL{return complete;});
  assert(coordinator.state==MFSmallWindowStateClosed&&coordinator.hostView==nil&&coordinator.activeSession==nil);
  assert(session.hostView==nil&&session.sceneObject==scene&&session.sceneHandleObject==handle&&session.applicationObject==app);
  assert([session.sceneIdentifierValue isEqual:scene.identifier]&&handoff.closed);
  assert(nativeBackgroundCalls==0&&detachCalls==(NSUInteger)iteration+1&&executionStops==executionStarts);
  assert(presenterStops==(NSUInteger)iteration+1&&presenterInvalidations==(NSUInteger)iteration+1);
  assert(([releaseSequence isEqual:@[@"transaction-begin",@"native-deactivate",@"native-invalidate",@"execution-end",@"shell-detach",@"transaction-end"]]));
  if(!fail)assert(session.phase==MFHostedSceneSessionPhaseBackgrounded&&"a Workspace-retained task satisfies the WorkspaceFull keep-alive contract");
  if(!fail){__block BOOL again=NO;[session relinquishFloatingPresenterAfterWorkspaceCommitWithCompletion:^(NSError*err){assert(!err);again=YES;}];assert(again);assert(executionStops==executionStarts&&presenterStops==(NSUInteger)iteration+1);}
 }
 assert(observerReleases==2);
 puts("MFHandoffWorkspaceLifecycleTests passed: actual coordinator/session/leases, two full cycles retain exact native identity, old shell detached, no background mutation, idempotent release and cleanup error boundary");
}}
