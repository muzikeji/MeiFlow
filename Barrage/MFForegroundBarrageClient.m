#import "MFForegroundBarrageClient.h"

#import <UIKit/UIKit.h>
#include <math.h>
#include <string.h>
#import <objc/message.h>
#import <objc/runtime.h>

#import "MFBridgeTransport.h"
#import "MFBarrageController.h"
#import "MFNotificationEvent.h"

static NSString *MFBridgeString(NSDictionary<NSString *, id> *dictionary,
                                NSString *key) {
    id value = dictionary[key];
    return [value isKindOfClass:NSString.class] ? value : @"";
}

static BOOL MFForegroundBarrageClientStarted;
static NSMutableArray<id> *MFForegroundBarrageObserverTokens;
static NSTimer *MFForegroundBarrageHeartbeatTimer;
static NSString *MFForegroundLastSceneIdentifier;
static UIInterfaceOrientation MFForegroundLastInterfaceOrientation;
static CGSize MFForegroundLastWindowSize;
static BOOL MFForegroundLastActive;
static uint64_t MFForegroundGeometryGeneration;

static BOOL MFForegroundExactObjectGetter(id target,
                                          NSString *selectorName,
                                          id *value) {
    if (value != NULL) {
        *value = nil;
    }
    Method method = target == nil ? NULL : class_getInstanceMethod(
        [target class], NSSelectorFromString(selectorName));
    const char *types = method == NULL ? NULL : method_getTypeEncoding(method);
    if (types == NULL || types[0] != '@' ||
        method_getNumberOfArguments(method) != 2) {
        return NO;
    }
    @try {
        id (*sendObject)(id, SEL) = (void *)objc_msgSend;
        id result = sendObject(target, NSSelectorFromString(selectorName));
        if (value != NULL) {
            *value = result;
        }
        return result != nil;
    } @catch (__unused NSException *exception) {
        return NO;
    }
}

static NSString *MFForegroundExactSceneIdentifier(UIWindowScene *windowScene) {
    id scene = nil;
    id identifier = nil;
    if (!MFForegroundExactObjectGetter(windowScene, @"_scene", &scene) ||
        !MFForegroundExactObjectGetter(scene, @"identifier", &identifier) ||
        ![identifier isKindOfClass:NSString.class]) {
        return @"";
    }
    return identifier;
}

static BOOL MFHasActiveForegroundWindowScene(void) {
    UIApplication *application = UIApplication.sharedApplication;
    if (application.applicationState != UIApplicationStateActive) {
        return NO;
    }

    for (UIScene *scene in application.connectedScenes) {
        if ([scene isKindOfClass:UIWindowScene.class] &&
            scene.activationState == UISceneActivationStateForegroundActive) {
            return YES;
        }
    }
    return NO;
}

static UIWindow *MFForegroundStateHostWindow(void) {
    UIWindow *fallback = nil;
    UIApplication *application = UIApplication.sharedApplication;
    for (UIScene *scene in application.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class] ||
            scene.activationState != UISceneActivationStateForegroundActive) {
            continue;
        }
        for (UIWindow *window in ((UIWindowScene *)scene).windows) {
            if (window.hidden || window.alpha <= 0.0 ||
                window.rootViewController == nil) {
                continue;
            }
            if (window.keyWindow) {
                return window;
            }
            if (fallback == nil &&
                fabs(window.windowLevel - UIWindowLevelNormal) < 0.5) {
                fallback = window;
            }
        }
    }
    return fallback;
}

static void MFPublishForegroundState(BOOL forceInactive) {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            MFPublishForegroundState(forceInactive);
        });
        return;
    }
    UIApplication *application = UIApplication.sharedApplication;
    UIWindow *hostWindow = forceInactive ? nil : MFForegroundStateHostWindow();
    BOOL active = !forceInactive &&
        application.applicationState == UIApplicationStateActive &&
        hostWindow != nil;
    UIWindowScene *windowScene = active ? hostWindow.windowScene : nil;
    CGSize size = hostWindow == nil ? CGSizeZero : hostWindow.bounds.size;
    UIInterfaceOrientation interfaceOrientation = active ?
        windowScene.interfaceOrientation : UIInterfaceOrientationUnknown;
    NSString *sceneIdentifier = active ?
        MFForegroundExactSceneIdentifier(windowScene) : @"";
    NSString *bundleIdentifier = NSBundle.mainBundle.bundleIdentifier ?: @"";
    if (bundleIdentifier.length == 0) {
        return;
    }
    BOOL semanticGeometryChanged =
        MFForegroundGeometryGeneration == 0 ||
        active != MFForegroundLastActive ||
        ![sceneIdentifier isEqualToString:
            MFForegroundLastSceneIdentifier ?: @""] ||
        interfaceOrientation != MFForegroundLastInterfaceOrientation ||
        !CGSizeEqualToSize(size, MFForegroundLastWindowSize);
    if (semanticGeometryChanged) {
        MFForegroundGeometryGeneration += 1;
        MFForegroundLastActive = active;
        MFForegroundLastSceneIdentifier = [sceneIdentifier copy];
        MFForegroundLastInterfaceOrientation = interfaceOrientation;
        MFForegroundLastWindowSize = size;
    }
    [MFBridgeTransport publishForegroundStateDictionary:@{
        @"bundleIdentifier": bundleIdentifier,
        @"sceneIdentifier": sceneIdentifier,
        @"active": @(active),
        @"landscape": @(active && size.width > size.height),
        @"interfaceOrientation": @((NSInteger)interfaceOrientation),
        @"width": @(size.width),
        @"height": @(size.height),
        @"geometryGeneration": @(MFForegroundGeometryGeneration),
        @"capturedAt": [NSDate date]
    }];
}

@implementation MFForegroundBarrageClient

+ (void)start {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self start];
        });
        return;
    }
    @synchronized (self) {
        if (MFForegroundBarrageClientStarted) {
            return;
        }
        MFForegroundBarrageClientStarted = YES;
        MFForegroundBarrageObserverTokens = [NSMutableArray array];
    }

    [MFBridgeTransport startClientWithEligibilityHandler:^BOOL{
        return MFHasActiveForegroundWindowScene();
    } eventHandler:^(NSDictionary<NSString *,id> *eventDictionary) {
        if (!MFHasActiveForegroundWindowScene()) {
            return;
        }

        NSString *eventIdentifier = MFBridgeString(eventDictionary, @"eventIdentifier");
        NSString *sectionIdentifier = MFBridgeString(eventDictionary, @"sectionIdentifier");
        NSString *appDisplayName = MFBridgeString(eventDictionary, @"appDisplayName");
        if (eventIdentifier.length == 0 || sectionIdentifier.length == 0) {
            return;
        }

        NSDate *date = [eventDictionary[@"date"] isKindOfClass:NSDate.class]
            ? eventDictionary[@"date"]
            : [NSDate date];
        MFNotificationEvent *event = [[MFNotificationEvent alloc]
            initWithEventIdentifier:eventIdentifier
            sectionIdentifier:sectionIdentifier
            appDisplayName:appDisplayName
            title:MFBridgeString(eventDictionary, @"title")
            message:MFBridgeString(eventDictionary, @"message")
            date:date];
        NSDictionary<NSString *, id> *configuration =
            [eventDictionary[@"barrageConfiguration"] isKindOfClass:NSDictionary.class]
                ? eventDictionary[@"barrageConfiguration"]
                : nil;
        [[MFBarrageController sharedController] enqueueNotificationEvent:event
                                                             configuration:configuration];
    }];

    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    id didBecomeActiveToken =
        [center addObserverForName:UIApplicationDidBecomeActiveNotification
                            object:nil
                             queue:NSOperationQueue.mainQueue
                        usingBlock:^(__unused NSNotification *notification) {
        MFPublishForegroundState(NO);
    }];
    id willResignActiveToken =
        [center addObserverForName:UIApplicationWillResignActiveNotification
                            object:nil
                             queue:NSOperationQueue.mainQueue
                        usingBlock:^(__unused NSNotification *notification) {
        [[MFBarrageController sharedController] cancelAndClear];
        MFPublishForegroundState(YES);
    }];
    [MFForegroundBarrageObserverTokens addObject:didBecomeActiveToken];
    [MFForegroundBarrageObserverTokens addObject:willResignActiveToken];
    NSArray<NSNotificationName> *geometryNotifications = @[
        UIDeviceOrientationDidChangeNotification,
        @"UIApplicationDidChangeStatusBarOrientationNotification",
        UISceneDidActivateNotification
    ];
    for (NSNotificationName name in geometryNotifications) {
        id token = [center addObserverForName:name
                                      object:nil
                                       queue:NSOperationQueue.mainQueue
                                  usingBlock:^(__unused NSNotification *notification) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                          (int64_t)(0.12 * NSEC_PER_SEC)),
                           dispatch_get_main_queue(), ^{
                MFPublishForegroundState(NO);
            });
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                          (int64_t)(0.45 * NSEC_PER_SEC)),
                           dispatch_get_main_queue(), ^{
                MFPublishForegroundState(NO);
            });
        }];
        [MFForegroundBarrageObserverTokens addObject:token];
    }
    MFForegroundBarrageHeartbeatTimer = [NSTimer
        timerWithTimeInterval:1.0
                      repeats:YES
                        block:^(__unused NSTimer *timer) {
        if (MFHasActiveForegroundWindowScene()) {
            MFPublishForegroundState(NO);
        }
    }];
    [NSRunLoop.mainRunLoop addTimer:MFForegroundBarrageHeartbeatTimer
                            forMode:NSRunLoopCommonModes];
    MFPublishForegroundState(NO);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                 (int64_t)(0.35 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        MFPublishForegroundState(NO);
    });
}

@end
