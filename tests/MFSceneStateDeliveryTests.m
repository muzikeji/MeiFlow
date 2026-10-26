#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <dlfcn.h>
#include <assert.h>
// Compiled before the Darwin-observer fakes below: the verbose-log switch
// registers its own observer, which must not take the fake's single slot.
#import "Runtime/MFVerboseLogging.h"

static BOOL MFTestPortAvailable;
static SInt32 MFTestSendStatus;
static NSUInteger MFTestPortAttempts;
static NSUInteger MFTestSendAttempts;
static BOOL MFTestPublishDuringSend;
static BOOL MFTestPublishDuringPortCreation;
static BOOL MFTestDelayPortCreation;
static NSDictionary *MFTestState(NSDate *capturedAt);
static NSMutableArray<NSDictionary *> *MFTestDelivered;
static dispatch_semaphore_t MFTestProfileEntered;
static dispatch_semaphore_t MFTestProfileRelease;
static dispatch_semaphore_t MFTestProfileFinished;
static CFMessagePortRef MFTestCreateRemote(CFAllocatorRef allocator,
                                          CFStringRef name);
static SInt32 MFTestSendRequest(CFMessagePortRef remote, SInt32 messageID,
                               CFDataRef data, CFTimeInterval sendTimeout,
                               CFTimeInterval receiveTimeout,
                               CFStringRef replyMode, CFDataRef *reply);
static void *MFTestDlopen(const char *path, int mode);
static void *MFTestDlsym(void *handle, const char *symbol);
static CFNotificationCallback MFTestRefreshCallback;
static CFStringRef MFTestRefreshName;
static void MFTestAddObserver(CFNotificationCenterRef center,const void *observer,
    CFNotificationCallback callback,CFStringRef name,const void *object,
    CFNotificationSuspensionBehavior behavior) {
    (void)center;(void)observer;(void)object;(void)behavior;
    MFTestRefreshCallback=callback;MFTestRefreshName=name;
}
static void MFTestPost(CFNotificationCenterRef center,CFStringRef name,
    const void *object,CFDictionaryRef info,Boolean immediately) {
    (void)immediately;
    if(MFTestRefreshCallback && CFEqual(name,MFTestRefreshName))
        MFTestRefreshCallback(center,NULL,name,object,info);
}
#define CFNotificationCenterAddObserver MFTestAddObserver
#define CFNotificationCenterPostNotification MFTestPost
#define CFMessagePortCreateRemote MFTestCreateRemote
#define CFMessagePortSendRequest MFTestSendRequest
#define dlopen MFTestDlopen
#define dlsym MFTestDlsym
#import "Runtime/MFInterprocessBridgeCore.m"
#undef CFNotificationCenterAddObserver
#undef CFNotificationCenterPostNotification
#undef CFMessagePortCreateRemote
#undef CFMessagePortSendRequest
#undef dlopen
#undef dlsym
#import "Runtime/MFSceneStateBridge.m"

@interface MFTestBundle : NSObject
+ (instancetype)mainBundle;
- (NSString *)bundleIdentifier;
@end
@implementation MFTestBundle
+ (instancetype)mainBundle {
    static id bundle; if (!bundle) bundle = [self new]; return bundle;
}
- (NSString *)bundleIdentifier { return @"com.example.delivery"; }
@end
#define NSBundle MFTestBundle
#import "Runtime/MFAppSceneStatePublisher.m"
#undef NSBundle

@interface MFTestSceneIdentity : NSObject
- (NSString *)identifier;
@end
@implementation MFTestSceneIdentity
- (NSString *)identifier { return @"sceneID:com.example.delivery-default"; }
@end
@implementation UIScene
@end
@implementation MFTestCoordinateSpace @end
@implementation UIScreen @end
@implementation UIWindowScene
- (id)_scene { return self.auditScene; }
@end
@implementation UIWindow
- (CGPoint)convertPoint:(CGPoint)p toCoordinateSpace:(id<UICoordinateSpace>)space {
    CGPoint q=CGPointApplyAffineTransform(p,space==self.windowScene.coordinateSpace?self.auditToScene:self.auditToFixed);
    if(self.auditNonAffine)q.x+=p.x*p.y*.001;
    return q;
}
- (CGPoint)convertPoint:(CGPoint)p fromCoordinateSpace:(id<UICoordinateSpace>)space {
    return CGPointApplyAffineTransform(p,CGAffineTransformInvert(space==self.windowScene.coordinateSpace?self.auditToScene:self.auditToFixed));
}
- (CGRect)convertRect:(CGRect)r toCoordinateSpace:(id<UICoordinateSpace>)space {
    return CGRectApplyAffineTransform(r,space==self.windowScene.coordinateSpace?self.auditToScene:self.auditToFixed);
}
@end
@implementation UIApplication
+ (instancetype)sharedApplication {
    static id app; if (!app) app = [self new]; return app;
}
@end

static CFMessagePortRef MFTestCreateRemote(CFAllocatorRef allocator,
                                          CFStringRef name) {
    (void)allocator;
    assert(CFEqual(name, CFSTR("com.xcode.meiflow.ipc")));
    MFTestPortAttempts += 1;
    if (MFTestDelayPortCreation) {
        MFTestDelayPortCreation=NO;[NSThread sleepForTimeInterval:1.7];
    }
    if (MFTestPublishDuringPortCreation) {
        MFTestPublishDuringPortCreation=NO;
        NSMutableDictionary *newer=[MFTestState([NSDate date]) mutableCopy];
        newer[@"geometryGeneration"]=@2;newer[@"width"]=@850;
        [MFSceneStateBridge publishForegroundState:newer];
    }
    // Production releases the returned object; no actual port is opened.
    return MFTestPortAvailable ?
        (CFMessagePortRef)CFBridgingRetain([NSObject new]) : NULL;
}

static SInt32 MFTestSendRequest(CFMessagePortRef remote, SInt32 messageID,
                               CFDataRef data, CFTimeInterval sendTimeout,
                               CFTimeInterval receiveTimeout,
                               CFStringRef replyMode, CFDataRef *reply) {
    assert(remote != NULL && messageID == 2 && data != NULL);
    assert(sendTimeout > 0 && sendTimeout <= 0.20);
    assert(receiveTimeout == 0 && replyMode == NULL && reply == NULL);
    MFTestSendAttempts += 1;
    if (MFTestSendStatus != kCFMessagePortSuccess) {
        return MFTestSendStatus;
    }
    NSDictionary *decoded = [NSPropertyListSerialization
        propertyListWithData:(__bridge NSData *)data
        options:NSPropertyListImmutable format:NULL error:NULL];
    [MFTestDelivered addObject:decoded];
    MFBridgeServerCallback(NULL, messageID, data, NULL);
    if (MFTestPublishDuringSend) {
        MFTestPublishDuringSend = NO;
        NSMutableDictionary *newer = [decoded mutableCopy];
        newer[@"geometryGeneration"] = @2;
        newer[@"width"] = @850;
        newer[@"capturedAt"] = [NSDate date];
        [MFSceneStateBridge publishForegroundState:newer];
    }
    return kCFMessagePortSuccess;
}

static int MFTestApplyProfile(const char *profile) {
    assert(strcmp(profile, "MeiFlow") == 0);
    // A separate thread must be able to reenter the state lock while profile
    // loading owns this call. This would time out if the loader held it.
    dispatch_semaphore_t reentered = dispatch_semaphore_create(0);
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_DEFAULT, 0), ^{
        @synchronized (MFInterprocessBridgeCore.class) {
            dispatch_semaphore_signal(reentered);
        }
    });
    assert(dispatch_semaphore_wait(reentered,
        dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC)) == 0);
    dispatch_semaphore_signal(MFTestProfileEntered);
    assert(dispatch_semaphore_wait(MFTestProfileRelease,
        dispatch_time(DISPATCH_TIME_NOW, 3 * NSEC_PER_SEC)) == 0);
    return 0;
}

static void *MFTestDlopen(const char *path, int mode) {
    (void)path; (void)mode;
    return (void *)0x1234;
}
static void *MFTestDlsym(void *handle, const char *symbol) {
    assert(handle == (void *)0x1234);
    assert(strcmp(symbol, "libSandy_applyProfile") == 0);
    return (void *)&MFTestApplyProfile;
}

static void MFTestDrain(void) {
    // A producer block may enqueue its drain behind the first barrier.
    dispatch_sync(MFBridgePort().clientStateQueue, ^{});
    dispatch_sync(MFBridgePort().clientStateQueue, ^{});
}

static BOOL MFTestAwait(NSTimeInterval seconds, BOOL (^predicate)(void)) {
    NSTimeInterval deadline = NSProcessInfo.processInfo.systemUptime + seconds;
    do {
        __block BOOL passed;
        dispatch_sync(MFBridgePort().clientStateQueue, ^{ passed = predicate(); });
        if (passed) return YES;
        [NSThread sleepForTimeInterval:0.01];
    } while (NSProcessInfo.processInfo.systemUptime < deadline);
    return NO;
}

static void MFTestQuiet(NSTimeInterval duration) {
    [NSThread sleepForTimeInterval:duration];
    MFTestDrain();
}

static UIWindow *MFTestMakeWindow(void) {
    UIWindowScene *scene = [UIWindowScene new];
    scene.activationState = UISceneActivationStateForegroundActive;
    scene.interfaceOrientation = UIInterfaceOrientationLandscapeLeft;
    scene.auditScene = [MFTestSceneIdentity new];
    UIWindow *window = [UIWindow new];
    window.alpha = 1;
    window.keyWindow = YES;
    window.rootViewController = [NSObject new];
    window.bounds = CGRectMake(0, 0, 844, 390);
    window.windowScene = scene;
    MFTestCoordinateSpace *space=[MFTestCoordinateSpace new];space.bounds=window.bounds;scene.coordinateSpace=space;
    window.screen=[UIScreen new];window.screen.fixedCoordinateSpace=[MFTestCoordinateSpace new];
    window.auditToScene=window.auditToFixed=window.transform=CGAffineTransformIdentity;
    scene.windows = @[window];
    UIApplication.sharedApplication.applicationState = UIApplicationStateActive;
    UIApplication.sharedApplication.connectedScenes = [NSSet setWithObject:scene];
    return window;
}

static NSDictionary *MFTestState(NSDate *capturedAt) {
    return @{@"bundleIdentifier": @"com.example.delivery",
             @"sceneIdentifier": @"sceneID:com.example.delivery-default",
             @"active": @YES, @"landscape": @YES,
             @"interfaceOrientation": @3, @"width": @844, @"height": @390,
             @"geometryGeneration": @1, @"capturedAt": capturedAt};
}

int main(int argc, const char **argv) {
    @autoreleasepool {
        assert(argc == 2);
        NSString *scenario = [NSString stringWithUTF8String:argv[1]];
        MFTestDelivered = [NSMutableArray array];
        MFBridgePort().clientProfileApplied = YES;
        MFTestPortAvailable = YES;
        MFTestSendStatus = kCFMessagePortSuccess;
        UIWindow *window = MFTestMakeWindow();
        if ([scenario isEqualToString:@"immediate-key-window"]) {
            window.hidden=YES;[MFAppSceneStatePublisher start];MFTestDrain();
            window.hidden=NO;
            [NSNotificationCenter.defaultCenter postNotificationName:UIWindowDidBecomeKeyNotification object:window];
            // Keep App main occupied, as a cold App can do after makeKeyWindow.
            // The production background transport must already have its sample.
            MFTestDrain();
            assert([MFBridgeForeground().latestForegroundState[@"active"]boolValue] && "ready key-window state must publish before the next App main-queue turn");
            assert([MFBridgeForeground().latestForegroundState[@"width"]doubleValue]==844);
            printf("MFSceneStateDeliveryTests passed: %s\n",argv[1]);return 0;
        }
        if ([scenario isEqualToString:@"window-geometry"]) {
            window.windowScene.interfaceOrientation=UIInterfaceOrientationPortrait;
            MFTestCoordinateSpace *space=(id)window.windowScene.coordinateSpace;space.bounds=CGRectMake(0,0,393,852);
            window.bounds=space.bounds;
            NSDictionary *s=MFAppWindowSceneGeometrySnapshot(window,@"scene-test");
            assert([s[@"mappingValid"]boolValue]&&[s[@"fillsScene"]boolValue]);
            for(NSUInteger side=0;side<2;side++) {
                window.bounds=CGRectMake(0,0,852,393);
                window.auditToScene=window.auditToFixed=side?CGAffineTransformMake(0,-1,1,0,0,852):CGAffineTransformMake(0,1,-1,0,393,0);
                s=MFAppWindowSceneGeometrySnapshot(window,@"scene-test");
                assert([s[@"sceneOrientation"]intValue]==1&&[s[@"mappingValid"]boolValue]&&[s[@"fillsScene"]boolValue]);
                assert(fabs([s[@"xAxisDegreesInScene"]doubleValue]-(side?-90:90))<.001);
                assert([s[@"roundTripError"]doubleValue]<.001&&[s[@"affineFitError"]doubleValue]<.001);
            }
            window.bounds=CGRectMake(0,0,100,200);window.auditToScene=CGAffineTransformMakeTranslation(50,60);
            s=MFAppWindowSceneGeometrySnapshot(window,@"scene-test");assert([s[@"mappingValid"]boolValue]&&![s[@"fillsScene"]boolValue]);
            window.auditToScene=CGAffineTransformMakeScale(0,0);s=MFAppWindowSceneGeometrySnapshot(window,@"scene-test");assert(![s[@"mappingValid"]boolValue]);
            assert([NSJSONSerialization isValidJSONObject:s]);
            window.auditToScene=CGAffineTransformIdentity;window.auditNonAffine=YES;
            s=MFAppWindowSceneGeometrySnapshot(window,@"scene-test");assert(![s[@"mappingValid"]boolValue]);window.auditNonAffine=NO;
            window.bounds=space.bounds;window.auditToScene=window.auditToFixed=CGAffineTransformIdentity;
            MFAppSceneStatePublish(NO);MFTestDrain();uint64_t generation=MFAppSceneStateGeometryGeneration;
            window.auditToScene=CGAffineTransformMake(-1,0,0,-1,393,852);
            MFAppSceneStatePublish(NO);MFTestDrain();assert(MFAppSceneStateGeometryGeneration==generation+1&&"content transform changes must publish a new layout generation");
            assert(([MFTestDelivered.lastObject[@"contentLayout"][@"windowToScene"] isEqual:@[@-1,@0,@0,@-1,@393,@852]]));
        } else if ([scenario isEqualToString:@"content-layout-isolation"]) {
            NSDate *now=NSDate.date;
            NSMutableDictionary *a=[MFTestState([now dateByAddingTimeInterval:-.2]) mutableCopy];
            NSDictionary *layout=@{@"version":@1,@"sourcePID":@42,@"sourceWindow":@"A",
                @"windowBounds":@[@0,@0,@844,@390],@"sceneBounds":@[@0,@0,@844,@390],@"windowToScene":@[@1,@0,@0,@1,@0,@0]};
            a[@"contentLayout"]=layout;[MFSceneStateBridge publishForegroundState:a];MFTestDrain();
            NSMutableDictionary *b=[a mutableCopy];b[@"bundleIdentifier"]=@"com.other";b[@"sceneIdentifier"]=@"scene-other";b[@"capturedAt"]=now;
            [MFSceneStateBridge publishForegroundState:b];MFTestDrain();
            a[@"capturedAt"]=[now dateByAddingTimeInterval:-.1];a[@"geometryGeneration"]=@2;
            NSMutableDictionary *rotated=[layout mutableCopy];rotated[@"windowToScene"]=@[@-1,@0,@0,@-1,@844,@390];a[@"contentLayout"]=rotated;
            [MFSceneStateBridge publishForegroundState:a];MFTestDrain();
            NSDictionary *saved=[MFSceneStateBridge contentLayoutStateForBundle:@"com.example.delivery" scene:@"sceneID:com.example.delivery-default" pid:42];
            assert([saved[@"geometryGeneration"]intValue]==2 && "an unrelated newer foreground sample must not discard this Scene's layout");
            assert([[MFSceneStateBridge latestForegroundState][@"bundleIdentifier"]isEqual:@"com.other"]);
            assert([MFSceneStateBridge contentLayoutStateForBundle:@"com.example.delivery" scene:@"wrong" pid:42]==nil);
            assert([MFSceneStateBridge contentLayoutStateForBundle:@"com.example.delivery" scene:@"sceneID:com.example.delivery-default" pid:43]==nil);
            a[@"geometryGeneration"]=@1;a[@"capturedAt"]=NSDate.date;[MFSceneStateBridge publishForegroundState:a];MFTestDrain();
            assert([[MFSceneStateBridge contentLayoutStateForBundle:@"com.example.delivery" scene:@"sceneID:com.example.delivery-default" pid:42][@"geometryGeneration"]intValue]==2);
        } else if ([scenario isEqualToString:@"server-restart"] || [scenario isEqualToString:@"foreground-refresh"] || [scenario isEqualToString:@"server-refresh-latest"]) {
            [MFAppSceneStatePublisher start];MFTestDrain();
            assert(MFTestDelivered.count==1 && MFBridgeForeground().latestForegroundState!=nil);
            MFBridgeForeground().latestForegroundState=nil;
            if(![scenario isEqualToString:@"foreground-refresh"]) {
                assert([MFInterprocessBridgeCore startServer]);
                if([scenario isEqualToString:@"server-refresh-latest"]){
                    window.bounds=CGRectMake(0,0,850,390);
                    for(NSUInteger i=0;i<3;i++)MFTestPost(CFNotificationCenterGetDarwinNotifyCenter(),MFTestRefreshName,NULL,NULL,true);
                }
            } else {
                [NSNotificationCenter.defaultCenter postNotificationName:UIApplicationDidBecomeActiveNotification object:nil];
            }
            [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.05]];MFTestDrain();
            assert(MFTestDelivered.count==2 && MFBridgeForeground().latestForegroundState!=nil &&
                "a restarted receiver must recover unchanged Scene geometry from a real refresh event");
            assert([MFTestDelivered.lastObject[@"geometryGeneration"] intValue]==2);
            if([scenario isEqualToString:@"server-refresh-latest"])assert([MFTestDelivered.lastObject[@"width"] intValue]==850);
        } else if ([scenario isEqualToString:@"profile"]) {
            MFBridgePort().clientProfileApplied = NO;
            MFTestProfileEntered = dispatch_semaphore_create(0);
            MFTestProfileRelease = dispatch_semaphore_create(0);
            MFTestProfileFinished = dispatch_semaphore_create(0);
            dispatch_async(dispatch_get_global_queue(QOS_CLASS_DEFAULT, 0), ^{
                assert(MFBridgeEnsureClientProfileApplied());
                dispatch_semaphore_signal(MFTestProfileFinished);
            });
            assert(dispatch_semaphore_wait(MFTestProfileEntered,
                dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC)) == 0);
            MFAppSceneStatePublish(NO);
            MFTestDrain();
            assert(MFTestPortAttempts == 0);
            dispatch_semaphore_signal(MFTestProfileRelease);
            assert(dispatch_semaphore_wait(MFTestProfileFinished,
                dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC)) == 0);
            MFAppSceneStatePublish(NO); // unchanged sample remains de-duplicated
            assert(MFAppSceneStateGeometryGeneration == 1);
            assert(MFTestAwait(0.8, ^BOOL{ return MFTestDelivered.count == 1; }) &&
                "profile readiness must retry the original undelivered Scene sample");
            assert([MFBridgeForeground().latestForegroundState[@"geometryGeneration"] intValue] == 1);
        } else if ([scenario isEqualToString:@"loader-latest"] ||
                   [scenario isEqualToString:@"loader-expired"]) {
            MFBridgePort().clientProfileApplied = NO;
            MFTestProfileEntered = dispatch_semaphore_create(0);
            MFTestProfileRelease = dispatch_semaphore_create(0);
            MFAppSceneStatePublish(NO);
            assert(dispatch_semaphore_wait(MFTestProfileEntered,
                dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC)) == 0);
            BOOL expired = [scenario isEqualToString:@"loader-expired"];
            if (expired) {
                [NSThread sleepForTimeInterval:1.7];
            } else {
                window.bounds = CGRectMake(0, 0, 850, 390);
                MFAppSceneStatePublish(NO);
            }
            dispatch_semaphore_signal(MFTestProfileRelease);
            MFTestDrain();
            if (expired) {
                assert(MFTestPortAttempts == 0 &&
                    "slow profile loading must not extend pending sample lifetime");
            } else {
                assert(MFTestDelivered.count == 1 &&
                    "new geometry during loading must replace the old queued sample");
                assert([MFTestDelivered[0][@"geometryGeneration"] intValue] == 2);
            }
        } else if ([scenario isEqualToString:@"port-latest"] || [scenario isEqualToString:@"port-expired"]) {
            BOOL expired=[scenario isEqualToString:@"port-expired"];
            MFTestDelayPortCreation=expired;MFTestPublishDuringPortCreation=!expired;
            MFAppSceneStatePublish(NO);MFTestDrain();
            if(expired) {
                assert(MFTestSendAttempts==0 && ![MFSceneStateBridge hasForegroundStateDeliveryForGeneration:1] &&
                    "a port lookup must not extend the sample's delivery deadline");
                MFAppSceneStatePublish(NO);MFTestDrain();assert(MFTestDelivered.count==1);
            }else{
                assert(MFTestDelivered.count==1 && [MFTestDelivered[0][@"geometryGeneration"] intValue]==2 &&
                    "new geometry observed during port lookup must replace the old unissued sample");
            }
        } else if ([scenario isEqualToString:@"in-flight"]) {
            MFTestPublishDuringSend = YES;
            MFAppSceneStatePublish(NO);
            assert(MFTestAwait(0.8, ^BOOL{ return MFTestDelivered.count == 2; }) &&
                "old send completion must retain a newer sample published during send");
            assert([MFTestDelivered[0][@"geometryGeneration"] intValue] == 1);
            assert([MFTestDelivered[1][@"geometryGeneration"] intValue] == 2);
            assert([MFBridgeForeground().latestForegroundState[@"geometryGeneration"] intValue] == 2);
        } else if ([scenario isEqualToString:@"no-port"] ||
                   [scenario isEqualToString:@"timeout"]) {
            BOOL timeout = [scenario isEqualToString:@"timeout"];
            MFTestPortAvailable = timeout;
            MFTestSendStatus = timeout ? kCFMessagePortSendTimeout : kCFMessagePortSuccess;
            MFAppSceneStatePublish(NO);
            MFTestDrain();
            assert(MFTestPortAttempts == 1 && MFTestDelivered.count == 0);
            dispatch_sync(MFBridgePort().clientStateQueue, ^{
                MFTestPortAvailable = YES;
                MFTestSendStatus = kCFMessagePortSuccess;
            });
            MFAppSceneStatePublish(NO);
            assert(MFTestAwait(0.8, ^BOOL{ return MFTestDelivered.count == 1; }) &&
                "transient port/send failure must retry without another geometry change");
            assert(MFAppSceneStateGeometryGeneration == 1);
            assert([MFBridgeForeground().latestForegroundState[@"width"] intValue] == 844);
            NSDate *capturedAt = MFTestDelivered[0][@"capturedAt"];
            assert([capturedAt timeIntervalSinceNow] < -0.05 &&
                "retry must preserve capture time, never refresh stale geometry");
        } else if ([scenario isEqualToString:@"latest"]) {
            MFTestPortAvailable = NO;
            MFAppSceneStatePublish(NO);
            MFTestDrain();
            for (int index = 0; index < 3; index++) {
                window.bounds = CGRectMake(0, 0, 850 + index, 390);
                MFAppSceneStatePublish(NO);
            }
            MFTestDrain();
            dispatch_sync(MFBridgePort().clientStateQueue, ^{ MFTestPortAvailable = YES; });
            assert(MFTestAwait(0.8, ^BOOL{ return MFTestDelivered.count == 1; }) &&
                "a newer pending sample must replace undelivered geometry");
            assert([MFTestDelivered[0][@"geometryGeneration"] intValue] == 4);
            assert([MFTestDelivered[0][@"width"] intValue] == 852);
        } else if ([scenario isEqualToString:@"burst"]) {
            MFBridgePort().clientStateQueue = dispatch_queue_create("test.scene-state", DISPATCH_QUEUE_SERIAL);
            dispatch_suspend(MFBridgePort().clientStateQueue);
            for (int index = 0; index < 400; index++) {
                window.bounds = CGRectMake(0, 0, 850 + index, 390);
                MFAppSceneStatePublish(NO);
            }
            dispatch_resume(MFBridgePort().clientStateQueue);
            MFTestDrain();
            assert(MFTestDelivered.count == 1 &&
                "queued scene bursts must retain one latest pending sample");
            assert([MFTestDelivered[0][@"geometryGeneration"] intValue] == 400);
        } else if ([scenario isEqualToString:@"recovery-event"]) {
            MFTestPortAvailable = NO;
            [MFAppSceneStatePublisher start];
            MFTestQuiet(2.2);
            NSUInteger expiredAttempts = MFTestPortAttempts;
            assert(expiredAttempts > 1 && MFTestDelivered.count == 0);
            dispatch_sync(MFBridgePort().clientStateQueue, ^{ MFTestPortAvailable = YES; });
            MFTestQuiet(0.25);
            assert(MFTestPortAttempts == expiredAttempts && "recovery must not add an idle heartbeat");
            NSDate *eventTime = [NSDate date];
            [NSNotificationCenter.defaultCenter postNotificationName:UIApplicationDidBecomeActiveNotification object:nil];
            [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
            assert(MFTestAwait(0.6, ^BOOL{ return MFTestDelivered.count == 1; }) &&
                "a fresh lifecycle event must recover an exhausted delivery even with unchanged geometry");
            assert([MFTestDelivered[0][@"capturedAt"] compare:eventTime] != NSOrderedAscending);
            NSUInteger deliveredAttempts = MFTestPortAttempts;
            [NSNotificationCenter.defaultCenter postNotificationName:UIWindowDidBecomeKeyNotification object:window];
            [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
            MFTestQuiet(0.2);
            assert(MFTestPortAttempts == deliveredAttempts && "confirmed unchanged state must stay deduplicated");
        } else if ([scenario isEqualToString:@"bounded"]) {
            MFTestPortAvailable = NO;
            MFAppSceneStatePublish(NO);
            MFTestQuiet(2.3);
            assert(MFTestPortAttempts > 1 && MFTestPortAttempts <= 25 &&
                "unavailable transport must have a bounded retry window");
            NSUInteger stoppedAttempts = MFTestPortAttempts;
            dispatch_sync(MFBridgePort().clientStateQueue, ^{ MFTestPortAvailable = YES; });
            MFTestQuiet(0.35);
            assert(MFTestPortAttempts == stoppedAttempts && MFTestDelivered.count == 0 &&
                "expired pending state must not become an idle heartbeat");
            window.bounds = CGRectMake(0, 0, 850, 390);
            MFAppSceneStatePublish(NO);
            assert(MFTestAwait(0.5, ^BOOL{ return MFTestDelivered.count == 1; }));
            assert([MFTestDelivered[0][@"geometryGeneration"] intValue] == 2);
        } else if ([scenario isEqualToString:@"stale"]) {
            [MFSceneStateBridge publishForegroundState:MFTestState(
                [NSDate dateWithTimeIntervalSinceNow:-3])];
            MFTestQuiet(0.35);
            assert(MFTestPortAttempts == 0 &&
                "a stale capture must expire before issuing a port request");
        } else if ([scenario isEqualToString:@"invalid-generation"]) {
            NSMutableDictionary *state=[MFTestState([NSDate date]) mutableCopy];
            state[@"geometryGeneration"]=[NSData data];
            BOOL threw=NO;
            @try { [MFSceneStateBridge publishForegroundState:state]; }
            @catch (__unused NSException *exception) { threw=YES; }
            assert(!threw && "receipt bookkeeping must not send an unchecked numeric selector to an invalid generation");
            MFTestDrain();
            assert(MFBridgeForeground().latestForegroundState==nil && ![MFSceneStateBridge hasForegroundStateDeliveryForGeneration:1]);
        } else if ([scenario isEqualToString:@"rejected"]) {
            NSMutableDictionary *state = [MFTestState([NSDate date]) mutableCopy];
            state[@"sceneIdentifier"] = @"";
            [MFSceneStateBridge publishForegroundState:state];
            MFTestDrain();
            assert(MFTestDelivered.count == 1 && MFBridgeForeground().latestForegroundState == nil &&
                "transport success is not business Scene readiness");
        } else {
            assert(NO && "unknown scenario");
        }
        NSUInteger sent = MFTestSendAttempts;
        NSUInteger attempts = MFTestPortAttempts;
        MFTestQuiet(0.35);
        assert(MFTestSendAttempts == sent && MFTestPortAttempts == attempts &&
            "stale retries must not resend after delivery or expiration");
        printf("MFSceneStateDeliveryTests passed: %s\n", argv[1]);
    }
    return 0;
}
