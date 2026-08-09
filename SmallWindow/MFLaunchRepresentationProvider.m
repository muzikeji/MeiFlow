#import "MFLaunchRepresentationProvider.h"

#import "MFSmallWindowEnvironment.h"

#import <QuartzCore/QuartzCore.h>
#import <objc/message.h>
#import <objc/runtime.h>

static NSUInteger const MFLaunchRepresentationCacheCountLimit = 64;
static NSUInteger const MFLaunchRepresentationCacheCostLimit =
    64 * 1024 * 1024;

static NSString *MFLaunchMethodTypes(Class candidate,
                                     NSString *selectorName,
                                     BOOL classMethod) {
    if (candidate == Nil || selectorName.length == 0) {
        return @"";
    }
    SEL selector = NSSelectorFromString(selectorName);
    Method method = classMethod
        ? class_getClassMethod(candidate, selector)
        : class_getInstanceMethod(candidate, selector);
    const char *types = method == NULL ? NULL : method_getTypeEncoding(method);
    return types == NULL ? @"" : [NSString stringWithUTF8String:types];
}

static BOOL MFLaunchObjectGetterContract(Class candidate,
                                         NSString *selectorName,
                                         BOOL classMethod) {
    if (candidate == Nil || selectorName.length == 0) {
        return NO;
    }
    Method method = classMethod
        ? class_getClassMethod(candidate, NSSelectorFromString(selectorName))
        : class_getInstanceMethod(candidate, NSSelectorFromString(selectorName));
    NSMethodSignature *signature = method == NULL ? nil :
        [NSMethodSignature signatureWithObjCTypes:method_getTypeEncoding(method)];
    return signature != nil && signature.numberOfArguments == 2 &&
        signature.methodReturnType[0] == '@';
}

static BOOL MFLaunchOneObjectObjectContract(Class candidate,
                                            NSString *selectorName) {
    Method method = candidate == Nil ? NULL : class_getInstanceMethod(
        candidate, NSSelectorFromString(selectorName));
    NSMethodSignature *signature = method == NULL ? nil :
        [NSMethodSignature signatureWithObjCTypes:method_getTypeEncoding(method)];
    return signature != nil && signature.numberOfArguments == 3 &&
        signature.methodReturnType[0] == '@' &&
        [signature getArgumentTypeAtIndex:2][0] == '@';
}

static BOOL MFLaunchBoolGetterContract(Class candidate,
                                       NSString *selectorName) {
    Method method = candidate == Nil ? NULL : class_getInstanceMethod(
        candidate, NSSelectorFromString(selectorName));
    NSMethodSignature *signature = method == NULL ? nil :
        [NSMethodSignature signatureWithObjCTypes:method_getTypeEncoding(method)];
    if (signature == nil || signature.numberOfArguments != 2) {
        return NO;
    }
    char returnType = signature.methodReturnType[0];
    return returnType == 'B' || returnType == 'c' || returnType == 'C';
}

static NSDictionary<NSString *, id> *MFLaunchInterfaceCapability(void) {
    Class storeClass = NSClassFromString(@"XBApplicationDataStore");
    Class compatibilityClass = NSClassFromString(
        @"XBApplicationLaunchCompatibilityInfo");
    Class launchInterfaceClass = NSClassFromString(@"XBLaunchInterface");

    NSString *sharedTypes = MFLaunchMethodTypes(
        storeClass, @"sharedInstance", YES);
    NSString *loadTypes = MFLaunchMethodTypes(
        storeClass, @"_loadCompatibilityInfoForBundleIdentifier:", NO);
    NSString *defaultInterfaceTypes = MFLaunchMethodTypes(
        compatibilityClass, @"defaultLaunchInterface", NO);
    NSString *nameTypes = MFLaunchMethodTypes(
        launchInterfaceClass, @"name", NO);
    NSString *bundlePathTypes = MFLaunchMethodTypes(
        compatibilityClass, @"bundlePath", NO);
    NSString *isStoryboardTypes = MFLaunchMethodTypes(
        launchInterfaceClass, @"isStoryboard", NO);
    NSString *isXIBTypes = MFLaunchMethodTypes(
        launchInterfaceClass, @"isXIB", NO);

    BOOL storeContractComplete =
        MFLaunchObjectGetterContract(storeClass, @"sharedInstance", YES) &&
        MFLaunchOneObjectObjectContract(
            storeClass, @"_loadCompatibilityInfoForBundleIdentifier:");
    BOOL modelContractComplete =
        compatibilityClass != Nil && launchInterfaceClass != Nil &&
        MFLaunchObjectGetterContract(
            compatibilityClass, @"defaultLaunchInterface", NO) &&
        MFLaunchObjectGetterContract(
            compatibilityClass, @"bundlePath", NO) &&
        MFLaunchObjectGetterContract(launchInterfaceClass, @"name", NO) &&
        MFLaunchBoolGetterContract(launchInterfaceClass, @"isStoryboard") &&
        MFLaunchBoolGetterContract(launchInterfaceClass, @"isXIB");

    return @{
        @"contract": @"XBApplicationDataStore-defaultLaunchInterface-v1",
        @"contractComplete": @(storeContractComplete &&
                                modelContractComplete),
        @"storeClass": storeClass == Nil ? @"" :
            NSStringFromClass(storeClass),
        @"compatibilityClass": compatibilityClass == Nil ? @"" :
            NSStringFromClass(compatibilityClass),
        @"launchInterfaceClass": launchInterfaceClass == Nil ? @"" :
            NSStringFromClass(launchInterfaceClass),
        @"methodTypes": @{
            @"+[XBApplicationDataStore sharedInstance]": sharedTypes ?: @"",
            @"-[XBApplicationDataStore _loadCompatibilityInfoForBundleIdentifier:]":
                loadTypes ?: @"",
            @"-[XBApplicationLaunchCompatibilityInfo defaultLaunchInterface]":
                defaultInterfaceTypes ?: @"",
            @"-[XBLaunchInterface name]": nameTypes ?: @"",
            @"-[XBApplicationLaunchCompatibilityInfo bundlePath]":
                bundlePathTypes ?: @"",
            @"-[XBLaunchInterface isStoryboard]":
                isStoryboardTypes ?: @"",
            @"-[XBLaunchInterface isXIB]": isXIBTypes ?: @""
        },
        @"cacheCountLimit": @(MFLaunchRepresentationCacheCountLimit),
        @"cacheCostLimitBytes": @(MFLaunchRepresentationCacheCostLimit),
        @"readOnlyMetadataPath": @YES,
        @"callsNormalAppOpen": @NO,
        @"createsScene": @NO,
        @"launchesProcess": @NO
    };
}

static NSCache<NSString *, UIImage *> *MFLaunchScreenImageCache(void) {
    static NSCache<NSString *, UIImage *> *cache = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        cache = [NSCache new];
        cache.name = @"com.xcode.meiflow.launch-representation";
        cache.countLimit = MFLaunchRepresentationCacheCountLimit;
        cache.totalCostLimit = MFLaunchRepresentationCacheCostLimit;
    });
    return cache;
}

static UIView *MFLaunchCard(CGRect frame) {
    UIView *card = [[UIView alloc] initWithFrame:frame];
    card.backgroundColor = UIColor.systemBackgroundColor;
    card.layer.cornerRadius = 18.0;
    card.layer.cornerCurve = kCACornerCurveContinuous;
    card.layer.shadowColor = UIColor.blackColor.CGColor;
    card.layer.shadowOpacity = 0.30;
    card.layer.shadowRadius = 18.0;
    card.layer.shadowOffset = CGSizeMake(0.0, 8.0);
    return card;
}

static NSString *MFLaunchCacheKey(NSString *bundleIdentifier,
                                  CGSize size) {
    CGFloat scale = MAX(UIScreen.mainScreen.scale, 1.0);
    NSInteger pixelWidth = MAX((NSInteger)llround(size.width * scale), 2);
    NSInteger pixelHeight = MAX((NSInteger)llround(size.height * scale), 2);
    NSInteger style = UIScreen.mainScreen.traitCollection.userInterfaceStyle;
    return [NSString stringWithFormat:@"%@#%ldx%ld#style%ld",
        bundleIdentifier,
        (long)pixelWidth,
        (long)pixelHeight,
        (long)style];
}

static UIViewController *MFLaunchControllerFromInterface(
    id compatibility,
    id launchInterface,
    Class compatibilityClass,
    Class launchInterfaceClass,
    NSString *targetBundleIdentifier,
    NSString **interfaceKind,
    NSString **interfaceName,
    NSString **bundlePath
) {
    if (compatibility == nil || compatibilityClass == Nil ||
        ![compatibility isKindOfClass:compatibilityClass] ||
        launchInterface == nil || launchInterfaceClass == Nil ||
        ![launchInterface isKindOfClass:launchInterfaceClass]) {
        return nil;
    }
    id (*sendObject)(id, SEL) = (void *)objc_msgSend;
    BOOL (*sendBool)(id, SEL) = (void *)objc_msgSend;
    NSString *name = sendObject(launchInterface, NSSelectorFromString(@"name"));
    NSString *path = sendObject(
        compatibility, NSSelectorFromString(@"bundlePath"));
    if (![name isKindOfClass:NSString.class] || name.length == 0 ||
        ![path isKindOfClass:NSString.class] || path.length == 0 ||
        !path.isAbsolutePath) {
        return nil;
    }
    BOOL storyboard = sendBool(
        launchInterface, NSSelectorFromString(@"isStoryboard"));
    BOOL xib = sendBool(launchInterface, NSSelectorFromString(@"isXIB"));
    if (!storyboard && !xib) {
        return nil;
    }

    NSBundle *bundle = [[NSBundle alloc] initWithPath:path];
    if (bundle == nil || targetBundleIdentifier.length == 0 ||
        ![bundle.bundleIdentifier isEqualToString:targetBundleIdentifier]) {
        return nil;
    }
    UIViewController *controller = nil;
    if (storyboard) {
        UIStoryboard *launchStoryboard = [UIStoryboard
            storyboardWithName:name bundle:bundle];
        controller = [launchStoryboard instantiateInitialViewController];
    } else {
        UINib *launchNib = [UINib nibWithNibName:name bundle:bundle];
        NSArray *objects = [launchNib instantiateWithOwner:nil options:nil];
        id rootObject = objects.firstObject;
        if ([rootObject isKindOfClass:UIViewController.class]) {
            controller = rootObject;
        } else if ([rootObject isKindOfClass:UIView.class]) {
            controller = [UIViewController new];
            controller.view = rootObject;
        }
    }
    if (![controller isKindOfClass:UIViewController.class]) {
        return nil;
    }
    if (interfaceKind != NULL) {
        *interfaceKind = storyboard ? @"storyboard" : @"xib";
    }
    if (interfaceName != NULL) {
        *interfaceName = name;
    }
    if (bundlePath != NULL) {
        *bundlePath = path;
    }
    return controller;
}

static UIImage *MFRenderLaunchController(UIViewController *controller,
                                         CGSize size) {
    if (controller == nil || size.width < 2.0 || size.height < 2.0 ||
        !isfinite(size.width) || !isfinite(size.height)) {
        return nil;
    }
    UIView *view = controller.view;
    if (view == nil) {
        return nil;
    }
    CGRect bounds = (CGRect){CGPointZero, size};
    view.frame = bounds;
    view.bounds = bounds;
    [view setNeedsLayout];
    [view layoutIfNeeded];

    UIGraphicsImageRendererFormat *format =
        [UIGraphicsImageRendererFormat defaultFormat];
    format.scale = MAX(UIScreen.mainScreen.scale, 1.0);
    format.opaque = NO;
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc]
        initWithSize:size format:format];
    return [renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
        [view.layer renderInContext:context.CGContext];
    }];
}

@implementation MFLaunchRepresentationProvider

+ (NSDictionary<NSString *, id> *)launchInterfaceCapabilityMetadata {
    return MFLaunchInterfaceCapability();
}

- (UIView *)representationViewForBundleIdentifier:(NSString *)bundleIdentifier
                                             frame:(CGRect)frame
                                          metadata:
        (NSDictionary<NSString *, id> **)metadata {
    NSDictionary<NSString *, id> *capability =
        MFLaunchInterfaceCapability();
    NSMutableDictionary<NSString *, id> *result = [@{
        @"kind": @"unavailable",
        @"bundleIdentifier": bundleIdentifier ?: @"",
        @"requestedFrame": NSStringFromCGRect(frame),
        @"requestedRenderSizePoints": NSStringFromCGSize(frame.size),
        @"containsSyntheticAppContent": @NO,
        @"mainThread": @(NSThread.isMainThread),
        @"launchInterfaceCapability": capability,
        @"callsNormalAppOpen": @NO,
        @"createsScene": @NO,
        @"launchesProcess": @NO,
        @"cacheHit": @NO
    } mutableCopy];
    if (!NSThread.isMainThread) {
        result[@"kind"] = @"unavailable-main-thread-required";
        if (metadata != NULL) {
            *metadata = [result copy];
        }
        return nil;
    }
    if (bundleIdentifier.length == 0 || CGRectIsEmpty(frame) ||
        !isfinite(frame.size.width) || !isfinite(frame.size.height) ||
        frame.size.width < 2.0 || frame.size.height < 2.0) {
        result[@"kind"] = @"unavailable-invalid-input";
        if (metadata != NULL) {
            *metadata = [result copy];
        }
        return nil;
    }

    NSString *cacheKey = MFLaunchCacheKey(bundleIdentifier, frame.size);
    result[@"cacheKey"] = cacheKey;
    UIImage *launchImage = [MFLaunchScreenImageCache()
        objectForKey:cacheKey];
    if (launchImage != nil) {
        result[@"kind"] = @"system-launch-screen";
        result[@"cacheHit"] = @YES;
        result[@"launchImageAvailable"] = @YES;
    } else if ([capability[@"contractComplete"] boolValue]) {
        @try {
            Class storeClass = NSClassFromString(@"XBApplicationDataStore");
            Class compatibilityClass = NSClassFromString(
                @"XBApplicationLaunchCompatibilityInfo");
            Class launchInterfaceClass = NSClassFromString(@"XBLaunchInterface");
            id (*sendObject)(id, SEL) = (void *)objc_msgSend;
            id (*sendObjectWithObject)(id, SEL, id) =
                (void *)objc_msgSend;
            id store = sendObject(
                storeClass, NSSelectorFromString(@"sharedInstance"));
            if (![store isKindOfClass:storeClass]) {
                result[@"launchInterfaceFailure"] =
                    @"unexpected-data-store-object";
            } else {
                id compatibility = sendObjectWithObject(
                    store,
                    NSSelectorFromString(
                        @"_loadCompatibilityInfoForBundleIdentifier:"),
                    bundleIdentifier);
                if (![compatibility isKindOfClass:compatibilityClass]) {
                    result[@"launchInterfaceFailure"] =
                        @"unexpected-compatibility-object";
                } else {
                    id launchInterface = sendObject(
                        compatibility,
                        NSSelectorFromString(@"defaultLaunchInterface"));
                    NSString *interfaceKind = nil;
                    NSString *interfaceName = nil;
                    NSString *interfaceBundlePath = nil;
                    UIViewController *controller =
                        MFLaunchControllerFromInterface(
                            compatibility,
                            launchInterface,
                            compatibilityClass,
                            launchInterfaceClass,
                            bundleIdentifier,
                            &interfaceKind,
                            &interfaceName,
                            &interfaceBundlePath);
                    if (controller == nil) {
                        result[@"launchInterfaceFailure"] =
                            @"launch-interface-not-renderable";
                    } else {
                        launchImage = MFRenderLaunchController(
                            controller, frame.size);
                        if (launchImage == nil) {
                            result[@"launchInterfaceFailure"] =
                                @"launch-interface-render-failed";
                        } else {
                            NSUInteger pixelWidth = MAX(
                                (NSUInteger)llround(frame.size.width *
                                    MAX(launchImage.scale, 1.0)), 2);
                            NSUInteger pixelHeight = MAX(
                                (NSUInteger)llround(frame.size.height *
                                    MAX(launchImage.scale, 1.0)), 2);
                            NSUInteger cost = pixelWidth > NSUIntegerMax /
                                MAX(pixelHeight, 1) / 4
                                ? MFLaunchRepresentationCacheCostLimit
                                : MIN(pixelWidth * pixelHeight * 4,
                                      MFLaunchRepresentationCacheCostLimit);
                            [MFLaunchScreenImageCache()
                                setObject:launchImage
                                forKey:cacheKey
                                cost:cost];
                            result[@"kind"] = @"system-launch-screen";
                            result[@"launchImageAvailable"] = @YES;
                            result[@"interfaceKind"] =
                                interfaceKind ?: @"";
                            result[@"interfaceName"] =
                                interfaceName ?: @"";
                            result[@"interfaceBundlePath"] =
                                interfaceBundlePath ?: @"";
                        }
                    }
                }
            }
        } @catch (NSException *exception) {
            result[@"launchInterfaceFailure"] = @"exception";
            result[@"exception"] = @{
                @"name": exception.name ?: @"",
                @"reason": exception.reason ?: @""
            };
            launchImage = nil;
        }
    } else {
        result[@"launchInterfaceFailure"] = @"abi-contract-incomplete";
    }

    if (launchImage != nil) {
        result[@"renderedImageSizePoints"] =
            NSStringFromCGSize(launchImage.size);
        result[@"renderedImageScale"] = @(launchImage.scale);
        result[@"renderedImagePixelSize"] = NSStringFromCGSize(CGSizeMake(
            launchImage.size.width * launchImage.scale,
            launchImage.size.height * launchImage.scale
        ));
        UIView *card = MFLaunchCard(frame);
        UIImageView *imageView = [[UIImageView alloc]
            initWithFrame:card.bounds];
        imageView.autoresizingMask = UIViewAutoresizingFlexibleWidth |
            UIViewAutoresizingFlexibleHeight;
        imageView.image = launchImage;
        imageView.contentMode = UIViewContentModeScaleAspectFill;
        imageView.clipsToBounds = YES;
        imageView.layer.cornerRadius = card.layer.cornerRadius;
        imageView.layer.cornerCurve = kCACornerCurveContinuous;
        [card addSubview:imageView];
        if (metadata != NULL) {
            *metadata = [result copy];
        }
        return card;
    }

    UIImage *icon = MFApplicationIconImage(bundleIdentifier);
    if (icon == nil) {
        result[@"kind"] = @"unavailable-no-system-icon";
        result[@"iconAvailable"] = @NO;
        if (metadata != NULL) {
            *metadata = [result copy];
        }
        return nil;
    }

    UIView *card = MFLaunchCard(frame);

    UIImageView *iconView = [[UIImageView alloc] initWithImage:icon];
    CGFloat iconSize = MIN(76.0, frame.size.width * 0.28);
    iconView.bounds = CGRectMake(0.0, 0.0, iconSize, iconSize);
    iconView.center = CGPointMake(CGRectGetMidX(card.bounds),
                                  CGRectGetMidY(card.bounds));
    iconView.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin |
        UIViewAutoresizingFlexibleRightMargin |
        UIViewAutoresizingFlexibleTopMargin |
        UIViewAutoresizingFlexibleBottomMargin;
    iconView.contentMode = UIViewContentModeScaleAspectFill;
    iconView.layer.cornerRadius = iconSize * 0.235;
    iconView.layer.cornerCurve = kCACornerCurveContinuous;
    iconView.clipsToBounds = YES;
    [card addSubview:iconView];

    result[@"kind"] = @"system-app-icon-fallback";
    result[@"iconAvailable"] = @YES;
    result[@"renderedImageSizePoints"] = NSStringFromCGSize(icon.size);
    result[@"renderedImageScale"] = @(icon.scale);
    result[@"renderedImagePixelSize"] = NSStringFromCGSize(CGSizeMake(
        icon.size.width * icon.scale,
        icon.size.height * icon.scale
    ));
    if (metadata != NULL) {
        *metadata = [result copy];
    }
    return card;
}

@end
