#import "MFAppSceneStatePublisher.h"

#import <UIKit/UIKit.h>
#include <math.h>
#include <string.h>
#import <objc/message.h>
#import <objc/runtime.h>

#import "MFBridgeTransport.h"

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

static NSString *MFAppSceneStateClassName(id value) {
    return value == nil ? @"" : NSStringFromClass([value class]);
}

static NSString *MFAppSceneStateMethodTypes(id target,
                                             NSString *selectorName) {
    Method method = target == nil ? NULL : class_getInstanceMethod(
        [target class], NSSelectorFromString(selectorName));
    const char *types = method == NULL ? NULL : method_getTypeEncoding(method);
    return types == NULL ? @"" : [NSString stringWithUTF8String:types];
}

static BOOL MFAppSceneStateRectGetter(id target,
                                       NSString *selectorName,
                                       CGRect *value) {
    Method method = target == nil ? NULL : class_getInstanceMethod(
        [target class], NSSelectorFromString(selectorName));
    if (method == NULL || method_getNumberOfArguments(method) != 2) {
        return NO;
    }
    char *returnType = method_copyReturnType(method);
    BOOL valid = returnType != NULL &&
        strcmp(returnType, @encode(CGRect)) == 0;
    free(returnType);
    if (!valid) {
        return NO;
    }
    @try {
        CGRect (*sendRect)(id, SEL) = (void *)objc_msgSend;
        if (value != NULL) {
            *value = sendRect(target, NSSelectorFromString(selectorName));
        }
        return YES;
    } @catch (__unused NSException *exception) {
        return NO;
    }
}

static BOOL MFAppSceneStateIntegerGetter(id target,
                                          NSString *selectorName,
                                          NSInteger *value) {
    Method method = target == nil ? NULL : class_getInstanceMethod(
        [target class], NSSelectorFromString(selectorName));
    if (method == NULL || method_getNumberOfArguments(method) != 2) {
        return NO;
    }
    char *returnType = method_copyReturnType(method);
    char type = returnType == NULL ? '\0' : returnType[0];
    free(returnType);
    SEL selector = NSSelectorFromString(selectorName);
    @try {
        switch (type) {
            case 'c': case 's': case 'i': case 'l': case 'q': {
                long long (*sendValue)(id, SEL) = (void *)objc_msgSend;
                if (value != NULL) {
                    *value = (NSInteger)sendValue(target, selector);
                }
                return YES;
            }
            case 'C': case 'S': case 'I': case 'L': case 'Q': case 'B': {
                unsigned long long (*sendValue)(id, SEL) =
                    (void *)objc_msgSend;
                if (value != NULL) {
                    *value = (NSInteger)sendValue(target, selector);
                }
                return YES;
            }
            default:
                return NO;
        }
    } @catch (__unused NSException *exception) {
        return NO;
    }
}

static BOOL MFAppSceneStateDoubleGetter(id target,
                                         NSString *selectorName,
                                         double *value) {
    Method method = target == nil ? NULL : class_getInstanceMethod(
        [target class], NSSelectorFromString(selectorName));
    if (method == NULL || method_getNumberOfArguments(method) != 2) {
        return NO;
    }
    char *returnType = method_copyReturnType(method);
    char type = returnType == NULL ? '\0' : returnType[0];
    free(returnType);
    SEL selector = NSSelectorFromString(selectorName);
    @try {
        if (type == 'd') {
            double (*sendValue)(id, SEL) = (void *)objc_msgSend;
            if (value != NULL) {
                *value = sendValue(target, selector);
            }
            return YES;
        }
        if (type == 'f') {
            float (*sendValue)(id, SEL) = (void *)objc_msgSend;
            if (value != NULL) {
                *value = sendValue(target, selector);
            }
            return YES;
        }
        return NO;
    } @catch (__unused NSException *exception) {
        return NO;
    }
}

static NSDictionary<NSString *, id> *MFAppSceneStateSettingsSnapshot(
    id settings,
    id screenDisplayConfiguration
) {
    CGRect frame = CGRectZero;
    NSInteger orientation = UIInterfaceOrientationUnknown;
    double hostAngle = 0.0;
    id displayConfiguration = nil;
    id orientationMapResolver = nil;
    BOOL displayReadable = MFAppSceneStateExactObjectGetter(
        settings, @"displayConfiguration", &displayConfiguration);
    BOOL mapReadable = MFAppSceneStateExactObjectGetter(
        settings, @"interfaceOrientationMapResolver",
        &orientationMapResolver);
    BOOL frameReadable = MFAppSceneStateRectGetter(
        settings, @"frame", &frame);
    BOOL orientationReadable = MFAppSceneStateIntegerGetter(
        settings, @"interfaceOrientation", &orientation);
    BOOL angleReadable = MFAppSceneStateDoubleGetter(
        settings, @"angleFromHostReferenceUprightDirection", &hostAngle);
    return @{
        @"class": MFAppSceneStateClassName(settings),
        @"frameReadable": @(frameReadable),
        @"frame": frameReadable ? NSStringFromCGRect(frame) : @"",
        @"orientationReadable": @(orientationReadable),
        @"orientation": @(orientation),
        @"displayReadable": @(displayReadable),
        @"displayClass": MFAppSceneStateClassName(displayConfiguration),
        @"displayMatchesScreen": @(
            displayConfiguration != nil &&
            displayConfiguration == screenDisplayConfiguration),
        @"mapReadable": @(mapReadable),
        @"mapClass": MFAppSceneStateClassName(orientationMapResolver),
        @"angleReadable": @(angleReadable),
        @"angle": @(hostAngle),
        @"frameTypes": MFAppSceneStateMethodTypes(settings, @"frame"),
        @"orientationTypes": MFAppSceneStateMethodTypes(
            settings, @"interfaceOrientation"),
        @"displayTypes": MFAppSceneStateMethodTypes(
            settings, @"displayConfiguration"),
        @"mapTypes": MFAppSceneStateMethodTypes(
            settings, @"interfaceOrientationMapResolver"),
        @"angleTypes": MFAppSceneStateMethodTypes(
            settings, @"angleFromHostReferenceUprightDirection")
    };
}

static void MFAppSceneStateLogSettingsAuthority(
    NSString *bundleIdentifier,
    NSString *sceneIdentifier,
    NSString *authority,
    NSDictionary<NSString *, id> *snapshot
) {
    NSLog(@"[MeiFlow] app-scene evidence stage=client-settings-v137 bundle=%@ scene=%@ authority=%@ class=%@ frameReadable=%d frame=%@ orientationReadable=%d orientation=%ld displayReadable=%d displayClass=%@ displayMatchesScreen=%d mapReadable=%d mapClass=%@ angleReadable=%d angle=%.3f businessMutation=0",
          bundleIdentifier ?: @"",
          sceneIdentifier ?: @"",
          authority ?: @"",
          snapshot[@"class"] ?: @"",
          [snapshot[@"frameReadable"] boolValue],
          snapshot[@"frame"] ?: @"",
          [snapshot[@"orientationReadable"] boolValue],
          (long)[snapshot[@"orientation"] integerValue],
          [snapshot[@"displayReadable"] boolValue],
          snapshot[@"displayClass"] ?: @"",
          [snapshot[@"displayMatchesScreen"] boolValue],
          [snapshot[@"mapReadable"] boolValue],
          snapshot[@"mapClass"] ?: @"",
          [snapshot[@"angleReadable"] boolValue],
          [snapshot[@"angle"] doubleValue]);
    NSLog(@"[MeiFlow] app-scene evidence stage=client-settings-abi-v137 bundle=%@ authority=%@ frameTypes=%@ orientationTypes=%@ displayTypes=%@ mapTypes=%@ angleTypes=%@ mutationSelectorCalled=0",
          bundleIdentifier ?: @"",
          authority ?: @"",
          snapshot[@"frameTypes"] ?: @"",
          snapshot[@"orientationTypes"] ?: @"",
          snapshot[@"displayTypes"] ?: @"",
          snapshot[@"mapTypes"] ?: @"",
          snapshot[@"angleTypes"] ?: @"");
}

static void MFAppSceneStateLogGeometryEvidence(
    NSString *bundleIdentifier,
    NSString *sceneIdentifier,
    UIWindow *hostWindow,
    UIWindowScene *windowScene,
    BOOL active
) {
    UIScreen *screen = windowScene.screen ?: UIScreen.mainScreen;
    id sceneObject = nil;
    id settings = nil;
    id clientSettings = nil;
    id parameters = nil;
    id parameterSettings = nil;
    id screenDisplayConfiguration = nil;
    MFAppSceneStateExactObjectGetter(windowScene, @"_scene", &sceneObject);
    MFAppSceneStateExactObjectGetter(sceneObject, @"settings", &settings);
    MFAppSceneStateExactObjectGetter(
        sceneObject, @"clientSettings", &clientSettings);
    MFAppSceneStateExactObjectGetter(sceneObject, @"parameters", &parameters);
    MFAppSceneStateExactObjectGetter(
        parameters, @"settings", &parameterSettings);
    MFAppSceneStateExactObjectGetter(
        screen, @"displayConfiguration", &screenDisplayConfiguration);

    CGRect sceneCoordinateBounds = windowScene == nil ? CGRectZero :
        windowScene.coordinateSpace.bounds;
    CGRect screenCoordinateBounds = screen.coordinateSpace.bounds;
    CGRect fixedCoordinateBounds = screen.fixedCoordinateSpace.bounds;
    CGRect rootBounds = hostWindow.rootViewController == nil ? CGRectZero :
        hostWindow.rootViewController.view.bounds;
    NSLog(@"[MeiFlow] app-scene evidence stage=client-ui-geometry-v137 bundle=%@ scene=%@ active=%d interfaceOrientation=%ld windowBounds=%@ windowFrame=%@ sceneCoordinateBounds=%@ screenBounds=%@ screenCoordinateBounds=%@ fixedCoordinateBounds=%@ rootBounds=%@ businessMutation=0",
          bundleIdentifier ?: @"",
          sceneIdentifier ?: @"",
          active,
          (long)(windowScene == nil ? UIInterfaceOrientationUnknown :
              windowScene.interfaceOrientation),
          hostWindow == nil ? @"" : NSStringFromCGRect(hostWindow.bounds),
          hostWindow == nil ? @"" : NSStringFromCGRect(hostWindow.frame),
          NSStringFromCGRect(sceneCoordinateBounds),
          NSStringFromCGRect(screen.bounds),
          NSStringFromCGRect(screenCoordinateBounds),
          NSStringFromCGRect(fixedCoordinateBounds),
          NSStringFromCGRect(rootBounds));
    NSLog(@"[MeiFlow] app-scene evidence stage=client-layer-geometry-v137 bundle=%@ scene=%@ windowTransform=%@ layerBounds=%@ layerFrame=%@ layerTransformAffine=%d layerTransform=%@ contentsScale=%.3f rasterizationScale=%.3f businessMutation=0",
          bundleIdentifier ?: @"",
          sceneIdentifier ?: @"",
          hostWindow == nil ? @"" :
              NSStringFromCGAffineTransform(hostWindow.transform),
          hostWindow == nil ? @"" :
              NSStringFromCGRect(hostWindow.layer.bounds),
          hostWindow == nil ? @"" :
              NSStringFromCGRect(hostWindow.layer.frame),
          hostWindow == nil ? NO :
              CATransform3DIsAffine(hostWindow.layer.transform),
          hostWindow == nil ? @"" :
              NSStringFromCGAffineTransform(CATransform3DGetAffineTransform(
                  hostWindow.layer.transform)),
          hostWindow.layer.contentsScale,
          hostWindow.layer.rasterizationScale);

    MFAppSceneStateLogSettingsAuthority(
        bundleIdentifier, sceneIdentifier, @"scene-settings",
        MFAppSceneStateSettingsSnapshot(
            settings, screenDisplayConfiguration));
    MFAppSceneStateLogSettingsAuthority(
        bundleIdentifier, sceneIdentifier, @"client-settings",
        MFAppSceneStateSettingsSnapshot(
            clientSettings, screenDisplayConfiguration));
    MFAppSceneStateLogSettingsAuthority(
        bundleIdentifier, sceneIdentifier, @"parameter-settings",
        MFAppSceneStateSettingsSnapshot(
            parameterSettings, screenDisplayConfiguration));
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
    MFAppSceneStateLogGeometryEvidence(
        bundleIdentifier, sceneIdentifier, hostWindow, windowScene, active);
    [MFBridgeTransport publishForegroundStateDictionary:@{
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
