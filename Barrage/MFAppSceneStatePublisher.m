#import "MFAppSceneStatePublisher.h"

#import <UIKit/UIKit.h>
#include <math.h>
#import <objc/message.h>
#import <objc/runtime.h>

#import "../Runtime/MFSceneStateBridge.h"

static BOOL MFAppSceneStatePublisherStarted;
static NSMutableArray<id> *MFAppSceneStateObserverTokens;
static NSString *MFAppSceneStateLastSceneIdentifier;
static UIInterfaceOrientation MFAppSceneStateLastInterfaceOrientation;
static CGSize MFAppSceneStateLastWindowSize;
static BOOL MFAppSceneStateLastActive;
static uint64_t MFAppSceneStateGeometryGeneration;

static BOOL MFAppSceneStateExactObjectGetter(id target,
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

static NSString *MFAppSceneStateExactIdentifier(UIWindowScene *windowScene) {
    id scene = nil;
    id identifier = nil;
    if (!MFAppSceneStateExactObjectGetter(windowScene, @"_scene", &scene) ||
        !MFAppSceneStateExactObjectGetter(scene, @"identifier", &identifier) ||
        ![identifier isKindOfClass:NSString.class]) {
        return @"";
    }
    return identifier;
}

static UIWindow *MFAppSceneStateHostWindow(void) {
    UIWindow *fallback = nil;
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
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

static void MFAppSceneStatePublish(BOOL forceInactive) {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{
            MFAppSceneStatePublish(forceInactive);
        });
        return;
    }
    UIApplication *application = UIApplication.sharedApplication;
    UIWindow *hostWindow = forceInactive ? nil : MFAppSceneStateHostWindow();
    BOOL active = !forceInactive &&
        application.applicationState == UIApplicationStateActive &&
        hostWindow != nil;
    UIWindowScene *windowScene = active ? hostWindow.windowScene : nil;
    CGSize size = hostWindow == nil ? CGSizeZero : hostWindow.bounds.size;
    UIInterfaceOrientation orientation = active
        ? windowScene.interfaceOrientation : UIInterfaceOrientationUnknown;
    NSString *sceneIdentifier = active
        ? MFAppSceneStateExactIdentifier(windowScene) : @"";
    NSString *bundleIdentifier = NSBundle.mainBundle.bundleIdentifier ?: @"";
    if (bundleIdentifier.length == 0) {
        return;
    }

    BOOL changed = MFAppSceneStateGeometryGeneration == 0 ||
        active != MFAppSceneStateLastActive ||
        ![sceneIdentifier isEqualToString:
            MFAppSceneStateLastSceneIdentifier ?: @""] ||
        orientation != MFAppSceneStateLastInterfaceOrientation ||
        !CGSizeEqualToSize(size, MFAppSceneStateLastWindowSize);
    if (!changed) {
        return;
    }
    MFAppSceneStateGeometryGeneration += 1;
    MFAppSceneStateLastActive = active;
    MFAppSceneStateLastSceneIdentifier = [sceneIdentifier copy];
    MFAppSceneStateLastInterfaceOrientation = orientation;
    MFAppSceneStateLastWindowSize = size;
    [MFSceneStateBridge publishForegroundState:@{
        @"bundleIdentifier": bundleIdentifier,
        @"sceneIdentifier": sceneIdentifier,
        @"active": @(active),
        @"landscape": @(active && size.width > size.height),
        @"interfaceOrientation": @((NSInteger)orientation),
        @"width": @(size.width),
        @"height": @(size.height),
        @"geometryGeneration": @(MFAppSceneStateGeometryGeneration),
        @"capturedAt": [NSDate date]
    }];
}

@implementation MFAppSceneStatePublisher

+ (void)start {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self start]; });
        return;
    }
    @synchronized (self) {
        if (MFAppSceneStatePublisherStarted) {
            return;
        }
        MFAppSceneStatePublisherStarted = YES;
        MFAppSceneStateObserverTokens = [NSMutableArray array];
    }

    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    NSArray<NSNotificationName> *activeNames = @[
        UIApplicationDidBecomeActiveNotification,
        UISceneDidActivateNotification,
        UIWindowDidBecomeKeyNotification,
        UIDeviceOrientationDidChangeNotification,
        @"UIApplicationDidChangeStatusBarOrientationNotification"
    ];
    for (NSNotificationName name in activeNames) {
        id token = [center addObserverForName:name
                                      object:nil
                                       queue:NSOperationQueue.mainQueue
                                  usingBlock:^(__unused NSNotification *note) {
            dispatch_async(dispatch_get_main_queue(), ^{
                MFAppSceneStatePublish(NO);
            });
        }];
        [MFAppSceneStateObserverTokens addObject:token];
    }
    NSArray<NSNotificationName> *inactiveNames = @[
        UISceneWillDeactivateNotification,
        UISceneDidEnterBackgroundNotification,
        UIWindowDidResignKeyNotification
    ];
    for (NSNotificationName name in inactiveNames) {
        id token = [center addObserverForName:name
                                      object:nil
                                       queue:NSOperationQueue.mainQueue
                                  usingBlock:^(__unused NSNotification *note) {
            dispatch_async(dispatch_get_main_queue(), ^{
                MFAppSceneStatePublish(NO);
            });
        }];
        [MFAppSceneStateObserverTokens addObject:token];
    }
    NSArray<NSNotificationName> *applicationInactiveNames = @[
        UIApplicationWillResignActiveNotification,
        UIApplicationDidEnterBackgroundNotification
    ];
    for (NSNotificationName name in applicationInactiveNames) {
        id token = [center addObserverForName:name
                                      object:nil
                                       queue:NSOperationQueue.mainQueue
                                  usingBlock:^(__unused NSNotification *note) {
            MFAppSceneStatePublish(YES);
        }];
        [MFAppSceneStateObserverTokens addObject:token];
    }
    MFAppSceneStatePublish(NO);
}

@end
