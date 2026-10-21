#import <UIKit/UIKit.h>
#import "SmallWindow/Scene/MFExistingSceneSessionProvider.m"
#import "MFSmallWindowCoordinator.h"
#include "SmallWindow/Core/MFSmallWindowState.c"
#include "SmallWindow/Geometry/MFSmallWindowOrientationGeometry.c"
#include "SmallWindow/Core/MFSmallWindowOpenRoutePolicy.h"
#import "Runtime/MFContentLayout.h"
@interface MFTestLayoutReceiver:NSObject
@property(copy) NSDictionary *appliedContentLayout,*pendingContentLayout;
@end
@implementation MFTestLayoutReceiver @end
#include "consumer.inc"
#include <assert.h>

@implementation UIView
- (void)removeFromSuperview {}
@end
@implementation UIScreen
+ (instancetype)mainScreen {
    static UIScreen *screen;if(!screen){screen=[self new];screen.fixedCoordinateSpace=[UIView new];screen.fixedCoordinateSpace.bounds=CGRectMake(0,0,430,932);}return screen;
}
@end
@interface TestShell:NSObject<MFSmallWindowPresenting> @end
@implementation TestShell
- (BOOL)attachHostView:(UIView *)view forRequest:(MFSmallWindowRequest *)request error:(NSError **)error {
    (void)view;(void)request;(void)error;return YES;
}
- (void)detachHostViewForRequest:(MFSmallWindowRequest *)request {(void)request;}
@end
@interface MFSceneSurfaceContainerView ()
@property(copy,readwrite) NSDictionary *contentLayout;
@end
@implementation MFSceneSurfaceContainerView
- (BOOL)canApplyContentLayout:(NSDictionary *)layout{(void)layout;return NO;}
- (BOOL)applyContentLayout:(NSDictionary *)layout{(void)layout;return NO;}
- (instancetype)initWithPresentationView:(UIView *)view {
    self=[super init];if(self){_presentationView=view;self.bounds=view.bounds;}return self;
}
- (BOOL)orientationNormalizationSupported{return YES;}
- (BOOL)orientationNormalizationApplied{return NO;}
- (CGAffineTransform)presentationTransform{return CGAffineTransformIdentity;}
- (CGAffineTransform)orientationNormalizationTransform{return CGAffineTransformIdentity;}
@end
@interface FakeSettings:NSObject<NSMutableCopying>
@property CGRect frame;
@property long long interfaceOrientation;
@property long long interfaceOrientationMode;
@property unsigned long long hostReferenceAngleMode;
@property double angleFromHostReferenceUprightDirection;
@property(strong) id interfaceOrientationMapResolver;
@property(strong) id displayConfiguration;
@property(getter=isForeground) BOOL foreground;
@property(readonly,getter=isBackgrounded) BOOL backgrounded;
@end
@implementation FakeSettings
- (BOOL)isBackgrounded { return !self.foreground; }
- (id)mutableCopyWithZone:(NSZone*)zone {
    (void)zone;FakeSettings *copy=[self.class new];copy.frame=self.frame;
    copy.interfaceOrientation=self.interfaceOrientation;copy.interfaceOrientationMode=self.interfaceOrientationMode;
    copy.hostReferenceAngleMode=self.hostReferenceAngleMode;copy.angleFromHostReferenceUprightDirection=self.angleFromHostReferenceUprightDirection;
    copy.interfaceOrientationMapResolver=self.interfaceOrientationMapResolver;copy.displayConfiguration=self.displayConfiguration;
    copy.foreground=self.foreground;return copy;
}
@end
@interface AliasedCopySettings:FakeSettings @end
@implementation AliasedCopySettings
- (id)mutableCopyWithZone:(NSZone *)zone {(void)zone;return self;}
@end
@interface IgnoredForegroundSettings:FakeSettings @end
@implementation IgnoredForegroundSettings
- (void)setForeground:(BOOL)value {(void)value;}
@end
@interface FakeProcess:NSObject
@property(copy) NSString *bundleIdentifier;
- (BOOL)isRunning;
@end
@implementation FakeProcess
- (BOOL)isRunning{return YES;}
@end
@interface FakePresenter:NSObject
@property(strong) UIView *presentationView;
@property BOOL active;
@property BOOL invalidated;
- (void)activate;
- (void)deactivate;
- (void)invalidate;
@end
@implementation FakePresenter
- (void)activate{self.active=YES;}
- (void)deactivate{self.active=NO;}
- (void)invalidate{self.invalidated=YES;}
@end
static BOOL rejectPresenter;
static NSTimeInterval nativeDelay;
static NSString *workspaceBundle;
@interface FakeManager:NSObject
@property(strong) FakePresenter *lastPresenter;
- (id)createPresenterWithIdentifier:(id)identifier;
@end
@implementation FakeManager
- (id)createPresenterWithIdentifier:(id)identifier {
    assert([identifier isKindOfClass:NSString.class]);
    if(rejectPresenter)return nil;
    self.lastPresenter=[FakePresenter new];self.lastPresenter.presentationView=[UIView new];
    self.lastPresenter.presentationView.bounds=CGRectMake(0,0,852,393);return self.lastPresenter;
}
@end
@interface FakeLayerManager:NSObject
@property(copy) NSArray *layers;
@end
@implementation FakeLayerManager @end
@interface FakeLayer:NSObject
@property unsigned int contextID;
@end
@implementation FakeLayer @end
@interface FakeScene:NSObject
@property(copy) NSString *identifier;
@property(strong) FakeProcess *clientProcess;
@property(strong) FakeSettings *settings;
@property(strong) FakeManager *uiPresentationManager;
@property(strong) FakeLayerManager *layerManager;
- (BOOL)_isLegacy;
@end
@implementation FakeScene
- (BOOL)_isLegacy{return YES;}
@end
@interface FakeHandle:NSObject
@property(strong) FakeScene *sceneIfExists;
@property(copy) NSString *sceneIdentifier;
@end
@implementation FakeHandle @end
static FakeScene *registeredScene;
static NSUInteger begins;
@interface FBSceneManager:NSObject
+ (id)sharedInstance;
- (id)sceneWithIdentifier:(id)identifier;
@end
@implementation FBSceneManager
+ (id)sharedInstance{static id v;if(!v)v=[self new];return v;}
- (id)sceneWithIdentifier:(id)identifier{return [identifier isEqual:registeredScene.identifier]?registeredScene:nil;}
@end
@interface FBUpdateSceneTransaction:NSObject
@property(strong) FakeScene *scene;
@property(strong) FakeSettings *pendingSettings;
@property(copy) void (^completionBlock)(void);
- (id)initWithSceneToUpdate:(id)identifier newSettings:(id)settings transitionContext:(id)context;
- (void)begin;
@end
@implementation FBUpdateSceneTransaction
- (id)initWithSceneToUpdate:(id)identifier newSettings:(id)settings transitionContext:(id)context {
    (void)context;assert([identifier isKindOfClass:NSString.class]);
    self=[super init];if(self){self.scene=[[FBSceneManager sharedInstance] sceneWithIdentifier:identifier];self.pendingSettings=settings;}return self;
}
- (void)begin{
    begins++;
    void (^apply)(void)=^{self.scene.settings=self.pendingSettings;if(self.completionBlock)self.completionBlock();};
    if(nativeDelay>0)dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(nativeDelay*NSEC_PER_SEC)),dispatch_get_main_queue(),apply);
    else apply();
}
@end
MFFrontmostApplicationResolutionState MFResolveFrontmostApplication(NSString **bundle,NSDictionary **details) {
    if(bundle)*bundle=workspaceBundle ?: @"";if(details)*details=@{};
    return workspaceBundle.length>0?MFFrontmostApplicationResolutionStateApplication:MFFrontmostApplicationResolutionStateHome;
}
NSDictionary *MFApplicationSceneLifecycleSnapshot(id scene) {
    FakeScene *s=scene;return @{ @"foreground":@(s.settings.foreground),@"backgrounded":@(s.settings.backgrounded) };
}
static void DrainUntil(BOOL (^condition)(void)) {
    NSDate *end=[NSDate dateWithTimeIntervalSinceNow:2];
    while(!condition()&&end.timeIntervalSinceNow>0)[NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.005]];
    assert(condition());
}
int main(void) {
    @autoreleasepool {
        assert(!MFTestExactArgument(MFSmallWindowOpenRouteDirectSystemScene));
        assert(MFTestExactArgument(MFSmallWindowOpenRouteDirectExistingScene));
        FakeScene *scene=[FakeScene new];scene.identifier=@"sceneID:com.example.game-default";
        scene.clientProcess=[FakeProcess new];scene.clientProcess.bundleIdentifier=@"com.example.game";
        scene.uiPresentationManager=[FakeManager new];scene.settings=[FakeSettings new];
        scene.layerManager=[FakeLayerManager new];FakeLayer *layer=[FakeLayer new];layer.contextID=42;scene.layerManager.layers=@[layer];
        scene.settings.frame=CGRectMake(0,0,393,852);scene.settings.interfaceOrientation=3;
        scene.settings.interfaceOrientationMode=1;scene.settings.hostReferenceAngleMode=2;
        scene.settings.angleFromHostReferenceUprightDirection=90;
        scene.settings.interfaceOrientationMapResolver=[NSObject new];scene.settings.displayConfiguration=[NSObject new];
        scene.settings.foreground=NO;registeredScene=scene;
        FakeHandle *handle=[FakeHandle new];handle.sceneIfExists=scene;handle.sceneIdentifier=scene.identifier;
        NSDictionary *native=MFExistingSceneGeometry(scene.settings);
        assert(![scene.settings respondsToSelector:NSSelectorFromString(@"setBackgrounded:")]);
        NSDictionary *preparation=nil;
        id resumedCopy=MFExistingScenePrepareSettings(scene.settings,YES,&preparation);
        assert(resumedCopy!=nil && !scene.settings.foreground && scene.settings.backgrounded);
        assert([preparation[@"foreground"] boolValue] && ![preparation[@"backgrounded"] boolValue]);
        assert([preparation[@"geometryPreserved"] boolValue]);
        for(Class cls in @[AliasedCopySettings.class,IgnoredForegroundSettings.class]) {
            FakeSettings *bad=[cls new];bad.frame=scene.settings.frame;bad.interfaceOrientation=3;
            bad.interfaceOrientationMode=1;bad.hostReferenceAngleMode=2;bad.angleFromHostReferenceUprightDirection=90;
            bad.interfaceOrientationMapResolver=scene.settings.interfaceOrientationMapResolver;
            bad.displayConfiguration=scene.settings.displayConfiguration;
            assert(MFExistingScenePrepareSettings(bad,YES,&preparation)==nil);
            assert(!bad.foreground);
            assert([preparation[@"reason"] isEqual:(cls==AliasedCopySettings.class?
                @"distinct-mutable-copy-unavailable":@"copied-lifecycle-readback-mismatch")]);
        }
        assert([MFExistingSceneSessionProvider canResumeScene:scene handle:handle clientProcess:scene.clientProcess]);
        FakeProcess *wrong=[FakeProcess new];
        assert(![MFExistingSceneSessionProvider canResumeScene:scene handle:handle clientProcess:wrong]);
        scene.settings.interfaceOrientation=0;
        assert(![MFExistingSceneSessionProvider canResumeScene:scene handle:handle clientProcess:scene.clientProcess]);
        scene.settings.interfaceOrientation=3;
        // 457 (B32): on 21B91 a portrait-only App's settings (Douyin, device
        // 2026-10-20 15:57) carry no interfaceOrientationMapResolver. Nothing in
        // MeiFlow reads it, so its absence must not push the open onto the
        // cross-aspect bootstrap; the display configuration stays required.
        id savedResolver=scene.settings.interfaceOrientationMapResolver;
        scene.settings.interfaceOrientationMapResolver=nil;
        assert([MFExistingSceneSessionProvider canResumeScene:scene handle:handle clientProcess:scene.clientProcess] && "a scene without an orientation map resolver resumes directly");
        NSDictionary *resolverless=MFExistingSceneGeometry(scene.settings);
        assert(resolverless!=nil && [resolverless[@"resolver"] isEqual:@""] && [resolverless[@"orientation"] isEqual:@3]);
        assert(MFExistingScenePrepareSettings(scene.settings,YES,&preparation)!=nil && [preparation[@"geometryPreserved"] boolValue]);
        scene.settings.interfaceOrientationMapResolver=savedResolver;
        id savedDisplay=scene.settings.displayConfiguration;
        scene.settings.displayConfiguration=nil;
        assert(![MFExistingSceneSessionProvider canResumeScene:scene handle:handle clientProcess:scene.clientProcess] && "a scene without a display configuration still cannot resume");
        scene.settings.displayConfiguration=savedDisplay;
        assert([MFExistingSceneGeometry(scene.settings) isEqual:native]);
        MFExistingSceneSessionProvider *provider=[[MFExistingSceneSessionProvider alloc] initWithExpectedScene:scene handle:handle clientProcess:scene.clientProcess];
        MFSmallWindowRequest *request=[[MFSmallWindowRequest alloc] initWithRequestIdentifier:@"test-existing"
            bundleIdentifier:@"com.example.game" conversationIdentifier:nil source:MFSmallWindowRequestSourceEdgeGesture createdAt:NSDate.date];
        __block BOOL done=NO;__block id<MFHostedSceneSession> session=nil;
        [provider prepareSessionForRequest:request completion:^(id<MFHostedSceneSession> value,NSError *error){assert(error==nil);session=value;done=YES;}];
        DrainUntil(^BOOL{return done;});assert(session!=nil&&begins==1);
        assert(scene.settings.foreground&&!scene.settings.backgrounded);
        assert([MFExistingSceneGeometry(scene.settings) isEqual:native]);
        assert(session.sceneObject==scene&&session.sceneHandleObject==handle);
        assert(((MFSceneSurfaceContainerView *)session.hostView).nativeContentOrientation==3);
        NSDictionary *installed=@{ @"constrained":@YES,@"aspectValue":@1 };
        NSDictionary *canvas=MFTestNativeCanvas(session.hostView,CGSizeMake(852,393),installed);
        assert([canvas[@"native"] boolValue]&&[canvas[@"aspect"] integerValue]==2);
        assert([canvas[@"width"] doubleValue]==852&&[canvas[@"height"] doubleValue]==393);
        canvas=MFTestNativeCanvas([UIView new],CGSizeMake(852,393),installed);
        assert(![canvas[@"native"] boolValue]&&[canvas[@"aspect"] integerValue]==1);
        assert([canvas[@"width"] doubleValue]==430&&[canvas[@"height"] doubleValue]==932);
        MFSceneSurfaceContainerView *retained=(id)session.hostView;
        retained.nativeContentOrientation=1;
        retained.contentLayout=@{@"windowBounds":@[@0,@0,@852,@393],@"sceneBounds":@[@0,@0,@393,@852],@"windowToScene":@[@0,@1,@(-1),@0,@393,@0]};
        canvas=MFTestNativeCanvas(retained,CGSizeMake(852,393),installed);
        assert([canvas[@"native"]boolValue] && [canvas[@"aspect"]integerValue]==2 && [canvas[@"width"]doubleValue]==852);
        retained.contentLayout=nil;retained.nativeContentOrientation=3;
        NSDictionary *snapshot=session.diagnosticSnapshot;
        assert([snapshot[@"presentationReadiness"][@"layerCount"] unsignedIntegerValue]==1);
        assert([snapshot[@"presentationReadiness"][@"ready"] boolValue]);
        assert([snapshot[@"runtimeContracts"][@"targetOrientationPolicy"][@"constrained"] boolValue]);
        assert([snapshot[@"runtimeContracts"][@"targetOrientationPolicy"][@"aspectValue"] integerValue]==2);
        assert(scene.uiPresentationManager.lastPresenter.active);
        done=NO;[session preserveApplicationTaskWithCompletion:^(NSError *error){assert(error==nil);done=YES;}];
        DrainUntil(^BOOL{return done;});assert(begins==2&&!scene.settings.foreground&&scene.settings.backgrounded);
        assert([MFExistingSceneGeometry(scene.settings) isEqual:native]);
        assert(scene.uiPresentationManager.lastPresenter.invalidated);
        assert(session.sceneObject==scene&&session.phase==MFHostedSceneSessionPhaseBackgrounded);
        assert([session respondsToSelector:NSSelectorFromString(@"preservationResult")] && "successful existing-Scene close must publish the same explicit result as other providers");
        id preservation=[(id)session valueForKey:@"preservationResult"];
        assert([[preservation valueForKey:@"backgroundCommitted"] boolValue]);
        assert([preservation valueForKey:@"scene"]==scene && [preservation valueForKey:@"sceneHandle"]==handle && [preservation valueForKey:@"clientProcess"]==scene.clientProcess);


        // A presenter failure must restore the existing task to background;
        // there is no application launch or workspace activation fake here.
        rejectPresenter=YES;done=NO;NSUInteger before=begins;
        provider=[[MFExistingSceneSessionProvider alloc] initWithExpectedScene:scene handle:handle clientProcess:scene.clientProcess];
        [provider prepareSessionForRequest:request completion:^(id<MFHostedSceneSession> value,NSError *error){assert(value==nil&&error!=nil);done=YES;}];
        DrainUntil(^BOOL{return done;});assert(begins==before+2&&scene.settings.backgrounded);
        assert([MFExistingSceneGeometry(scene.settings) isEqual:native]);rejectPresenter=NO;

        // Cancel after issuance. Its cleanup completion must wait for native
        // readback plus the background rollback, so a next request can serialize.
        nativeDelay=.02;done=NO;__block BOOL cancelled=NO;before=begins;
        provider=[[MFExistingSceneSessionProvider alloc] initWithExpectedScene:scene handle:handle clientProcess:scene.clientProcess];
        [provider prepareSessionForRequest:request completion:^(id<MFHostedSceneSession> value,NSError *error){assert(value==nil&&error!=nil);done=YES;}];
        [provider cancelPreparationWithCompletion:^(NSError *error){assert(error==nil&&scene.settings.backgrounded);cancelled=YES;}];
        assert(!cancelled&&!done);DrainUntil(^BOOL{return done&&cancelled;});
        assert(begins==before+2&&[MFExistingSceneGeometry(scene.settings) isEqual:native]);

        // Exercise the real coordinator too: Closing must last until the new
        // provider's cancellation cleanup, not just until the open callback.
        provider=[[MFExistingSceneSessionProvider alloc] initWithExpectedScene:scene handle:handle clientProcess:scene.clientProcess];
        MFSmallWindowCoordinator *coordinator=[[MFSmallWindowCoordinator alloc] initWithSessionProvider:provider presenter:[TestShell new]];
        done=NO;cancelled=NO;before=begins;
        [coordinator openRequest:request completion:^(UIView *view,NSError *error){assert(view==nil&&error.code==MFSmallWindowErrorCancelled);done=YES;}];
        [coordinator closeWithCompletion:^(NSError *error){assert(error==nil&&scene.settings.backgrounded);cancelled=YES;}];
        assert(done&&!cancelled&&coordinator.state==MFSmallWindowStateClosing);
        DrainUntil(^BOOL{return cancelled;});
        assert(coordinator.state==MFSmallWindowStateClosed&&begins==before+2);

        // A new real workspace owner during resume must not be backgrounded by
        // an obsolete floating preparation's rollback.
        done=NO;before=begins;
        provider=[[MFExistingSceneSessionProvider alloc] initWithExpectedScene:scene handle:handle clientProcess:scene.clientProcess];
        [provider prepareSessionForRequest:request completion:^(id<MFHostedSceneSession> value,NSError *error){assert(value==nil&&error!=nil);done=YES;}];
        workspaceBundle=request.bundleIdentifier;
        DrainUntil(^BOOL{return done;});assert(begins==before+1&&scene.settings.foreground);
        workspaceBundle=nil;nativeDelay=0;
        puts("MFExistingSceneSessionTests passed: geometry preservation, exact identity, background close, failed presenter rollback, coordinator cancellation serialization and workspace takeover");
    }
    return 0;
}
