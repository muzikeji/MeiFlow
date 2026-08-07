#import "MFSceneHostAdapterIOS17.h"

#import "MFSmallWindowSceneDiscovery.h"

#import <float.h>
#import <math.h>
#import <objc/message.h>
#import <objc/runtime.h>

static NSErrorDomain const MFSceneHostAdapterErrorDomain =
    @"com.xcode.meiflow.scene-host.ios17";

@interface MFSceneHostAdapterIOS17 ()

@property (nonatomic, strong, nullable) id scene;
@property (nonatomic, copy) NSArray *sourceLayers;
@property (nonatomic, strong, nullable) UIView *containerView;
@property (nonatomic, copy) NSArray<UIView *> *layerHostViews;
@property (nonatomic, copy, nullable) NSString *preparedBundleIdentifier;

@end


static NSString *MFAdapterMethodTypes(Class candidate, NSString *selectorName) {
    Method method = candidate == Nil ? NULL :
        class_getInstanceMethod(candidate, NSSelectorFromString(selectorName));
    const char *types = method == NULL ? NULL : method_getTypeEncoding(method);
    return types == NULL ? @"" : [NSString stringWithUTF8String:types];
}

static BOOL MFAdapterMethodMatches(Class candidate,
                                   NSString *selectorName,
                                   NSString *types) {
    return [MFAdapterMethodTypes(candidate, selectorName) isEqualToString:types];
}

static id MFAdapterSendObjectNoArgument(id target, NSString *selectorName) {
    id (*sendObject)(id, SEL) = (void *)objc_msgSend;
    return target == nil ? nil :
        sendObject(target, NSSelectorFromString(selectorName));
}

static double MFAdapterSendDoubleNoArgument(id target,
                                             NSString *selectorName) {
    double (*sendValue)(id, SEL) = (void *)objc_msgSend;
    return sendValue(target, NSSelectorFromString(selectorName));
}

static NSError *MFAdapterError(NSInteger code, NSString *description) {
    return [NSError errorWithDomain:MFSceneHostAdapterErrorDomain
                               code:code
                           userInfo:@{NSLocalizedDescriptionKey: description}];
}

@implementation MFSceneHostAdapterIOS17

- (void)prepareSceneForBundleIdentifier:(NSString *)bundleIdentifier
                              completion:(void (^)(NSError *error))completion {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self prepareSceneForBundleIdentifier:bundleIdentifier
                                        completion:completion];
        });
        return;
    }
    if (![bundleIdentifier isEqualToString:@"com.apple.Preferences"]) {
        completion(MFAdapterError(1,
            @"The 0.5.5 prototype only permits the Settings Scene."));
        return;
    }

    id scene = [MFSmallWindowSceneDiscovery
        sceneForBundleIdentifier:bundleIdentifier
                 requiringLayers:YES];
    if (scene == nil) {
        completion(MFAdapterError(2,
            @"The Settings Scene is unavailable or has no active layers."));
        return;
    }
    id layerManager = MFAdapterSendObjectNoArgument(scene, @"layerManager");
    id layers = MFAdapterSendObjectNoArgument(layerManager, @"layers");
    if (![layers conformsToProtocol:@protocol(NSFastEnumeration)]) {
        completion(MFAdapterError(3, @"The Scene layer collection is unavailable."));
        return;
    }

    NSMutableArray *boundedLayers = [NSMutableArray array];
    for (id layer in layers) {
        Class layerClass = [layer class];
        if (layer == nil ||
            !MFAdapterMethodMatches(layerClass, @"level", @"d16@0:8")) {
            continue;
        }
        double level = MFAdapterSendDoubleNoArgument(layer, @"level");
        if (fabs(level) <= DBL_EPSILON) {
            [boundedLayers addObject:layer];
            // The target device has one level-zero App content layer and one
            // level-ten system/status overlay layer. The visible prototype
            // intentionally hosts only the content surface.
            break;
        }
    }
    if (boundedLayers.count == 0) {
        completion(MFAdapterError(4,
            @"The Settings Scene has no level-zero content layer."));
        return;
    }

    self.scene = scene;
    self.sourceLayers = [boundedLayers copy];
    self.preparedBundleIdentifier = bundleIdentifier;
    completion(nil);
}

- (UIView *)hostViewForBundleIdentifier:(NSString *)bundleIdentifier
                                    error:(NSError **)error {
    if (![bundleIdentifier isEqualToString:self.preparedBundleIdentifier] ||
        self.scene == nil || self.sourceLayers.count == 0) {
        if (error != NULL) {
            *error = MFAdapterError(5, @"The requested Scene was not prepared.");
        }
        return nil;
    }

    Class layerHostClass = NSClassFromString(@"_UIContextLayerHostView");
    BOOL ABIIsCompatible = MFAdapterMethodMatches(
        layerHostClass,
        @"initWithSceneLayer:",
        @"@24@0:8@16"
    );
    if (!ABIIsCompatible) {
        if (error != NULL) {
            *error = MFAdapterError(6,
                @"The direct iOS 17 context-layer host ABI does not match.");
        }
        return nil;
    }

    UIView *container = [[UIView alloc] initWithFrame:UIScreen.mainScreen.bounds];
    container.backgroundColor = UIColor.clearColor;
    container.clipsToBounds = YES;
    UIView *layerHostView = nil;
    @try {
        id (*sendAlloc)(id, SEL) = (void *)objc_msgSend;
        id (*sendInitializer)(id, SEL, id) = (void *)objc_msgSend;
        id allocatedHost = sendAlloc(layerHostClass, @selector(alloc));
        id candidate = sendInitializer(
            allocatedHost,
            NSSelectorFromString(@"initWithSceneLayer:"),
            self.sourceLayers.firstObject
        );
        if ([candidate isKindOfClass:UIView.class]) {
            layerHostView = candidate;
        }
    } @catch (__unused NSException *exception) {
        layerHostView = nil;
    }
    if (layerHostView == nil) {
        if (error != NULL) {
            *error = MFAdapterError(7,
                @"The level-zero Scene layer did not create a direct host view.");
        }
        return nil;
    }

    layerHostView.frame = container.bounds;
    layerHostView.autoresizingMask =
        UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [container addSubview:layerHostView];
    NSLog(@"[MeiFlow] small-window scene-host strategy=direct-context-layer hostClass=%@ containerClass=%@ sourceLayerCount=%lu",
          NSStringFromClass(layerHostView.class),
          NSStringFromClass(container.class),
          (unsigned long)self.sourceLayers.count);

    self.containerView = container;
    self.layerHostViews = @[layerHostView];
    return container;
}

- (void)activateHostedSceneForBundleIdentifier:(NSString *)bundleIdentifier {
    // The 0.5.5 diagnostic may mirror either the foreground Settings Scene or
    // the same Scene after the user leaves Settings. It still does not mutate
    // foreground settings or acquire a RunningBoard assertion.
    // Foreground settings and RunningBoard assertions are deliberately unchanged.
    (void)bundleIdentifier;
}

- (void)releaseHostedSceneForBundleIdentifier:(NSString *)bundleIdentifier {
    (void)bundleIdentifier;
    [self.containerView removeFromSuperview];
    self.layerHostViews = @[];
    self.containerView = nil;
    self.sourceLayers = @[];
    self.scene = nil;
    self.preparedBundleIdentifier = nil;
}

@end
