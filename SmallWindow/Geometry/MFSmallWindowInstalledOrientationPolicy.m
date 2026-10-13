#import "MFSmallWindowInstalledOrientationPolicy.h"

#import <UIKit/UIKit.h>
#import <dlfcn.h>
#import <objc/message.h>
#import <objc/runtime.h>

#import "MFSmallWindowOrientationGeometry.h"

static BOOL MFInstalledOrientationObjectMethod(
    Class candidate,
    BOOL classMethod,
    NSString *selectorName,
    NSUInteger argumentCount
) {
    if (candidate == Nil || selectorName.length == 0) {
        return NO;
    }
    Method method = classMethod
        ? class_getClassMethod(candidate, NSSelectorFromString(selectorName))
        : class_getInstanceMethod(candidate, NSSelectorFromString(selectorName));
    if (method == NULL || method_getNumberOfArguments(method) != argumentCount) {
        return NO;
    }
    char *returnType = method_copyReturnType(method);
    BOOL objectReturn = returnType != NULL && returnType[0] == '@';
    free(returnType);
    if (!objectReturn) {
        return NO;
    }
    if (argumentCount == 3) {
        char *argumentType = method_copyArgumentType(method, 2);
        BOOL objectArgument = argumentType != NULL && argumentType[0] == '@';
        free(argumentType);
        return objectArgument;
    }
    return YES;
}

static id MFInstalledOrientationObjectGetter(id target,
                                             NSString *selectorName) {
    if (target == nil || !MFInstalledOrientationObjectMethod(
            [target class], NO, selectorName, 2)) {
        return nil;
    }
    @try {
        id (*sendObject)(id, SEL) = (void *)objc_msgSend;
        return sendObject(target, NSSelectorFromString(selectorName));
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

static NSString *MFInstalledOrientationAspectName(
    MFSmallWindowOrientationAspect aspect
) {
    if (aspect == MFSmallWindowOrientationAspectPortrait) {
        return @"portrait";
    }
    if (aspect == MFSmallWindowOrientationAspectLandscape) {
        return @"landscape";
    }
    return @"unresolved";
}

static UIInterfaceOrientation MFInstalledOrientationValue(NSString *value) {
    if ([value isEqualToString:@"UIInterfaceOrientationPortrait"]) {
        return UIInterfaceOrientationPortrait;
    }
    if ([value isEqualToString:
            @"UIInterfaceOrientationPortraitUpsideDown"]) {
        return UIInterfaceOrientationPortraitUpsideDown;
    }
    if ([value isEqualToString:@"UIInterfaceOrientationLandscapeLeft"]) {
        return UIInterfaceOrientationLandscapeLeft;
    }
    if ([value isEqualToString:@"UIInterfaceOrientationLandscapeRight"]) {
        return UIInterfaceOrientationLandscapeRight;
    }
    return UIInterfaceOrientationUnknown;
}

static UIInterfaceOrientationMask MFInstalledOrientationMask(
    UIInterfaceOrientation orientation
) {
    switch (orientation) {
        case UIInterfaceOrientationPortrait:
            return UIInterfaceOrientationMaskPortrait;
        case UIInterfaceOrientationPortraitUpsideDown:
            return UIInterfaceOrientationMaskPortraitUpsideDown;
        case UIInterfaceOrientationLandscapeLeft:
            return UIInterfaceOrientationMaskLandscapeLeft;
        case UIInterfaceOrientationLandscapeRight:
            return UIInterfaceOrientationMaskLandscapeRight;
        case UIInterfaceOrientationUnknown:
            return 0;
    }
    return 0;
}

// The Info.plist declaration of one installed App. Building the
// LaunchServices proxy reads hundreds of record properties on the caller's
// thread (tens of ms, inside the Full -> floating gesture), so a verified
// declaration is reused while its exact Info.plist is unchanged on disk.
@interface MFInstalledOrientationDeclaration : NSObject
@property (nonatomic, copy) NSString *infoPlistPath;
@property (nonatomic, strong) NSDate *infoPlistModificationDate;
@property (nonatomic, copy) NSArray *values;
@property (nonatomic, copy) NSString *sourceKey;
@end
@implementation MFInstalledOrientationDeclaration
@end

static NSDate *MFInstalledOrientationModificationDate(NSString *path) {
    if (path.length == 0) return nil;
    NSDictionary *attributes = [NSFileManager.defaultManager attributesOfItemAtPath:path error:NULL];
    id date = attributes[NSFileModificationDate];
    return [date isKindOfClass:NSDate.class] ? date : nil;
}

static NSMutableDictionary<NSString *, MFInstalledOrientationDeclaration *> *MFInstalledOrientationCache(void) {
    static NSMutableDictionary *cache;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ cache = [NSMutableDictionary dictionary]; });
    return cache;
}

static NSString *MFInstalledOrientationResolveDeclaration(NSString *bundleIdentifier,
                                                          NSMutableDictionary *result,
                                                          NSArray **valuesOut,
                                                          NSString **sourceKeyOut,
                                                          BOOL *cacheHitOut) {
    NSMutableDictionary *cache = MFInstalledOrientationCache();
    MFInstalledOrientationDeclaration *cached = nil;
    @synchronized (cache) { cached = cache[bundleIdentifier]; }
    NSDate *cachedDate = MFInstalledOrientationModificationDate(cached.infoPlistPath);
    if (cached != nil && cachedDate != nil &&
        [cachedDate isEqualToDate:cached.infoPlistModificationDate]) {
        result[@"bundleIdentityMatches"] = @YES;
        *valuesOut = cached.values;*sourceKeyOut = cached.sourceKey;*cacheHitOut = YES;
        return nil;
    }
    Class proxyClass = NSClassFromString(@"LSApplicationProxy");
    if (proxyClass == Nil) {
        dlopen("/System/Library/Frameworks/MobileCoreServices.framework/MobileCoreServices",
               RTLD_LAZY | RTLD_LOCAL);
        proxyClass = NSClassFromString(@"LSApplicationProxy");
    }
    id proxy = nil;
    if (MFInstalledOrientationObjectMethod(
            proxyClass, YES, @"applicationProxyForIdentifier:", 3)) {
        @try {
            id (*sendObject)(id, SEL, id) = (void *)objc_msgSend;
            proxy = sendObject(proxyClass,
                NSSelectorFromString(@"applicationProxyForIdentifier:"),
                bundleIdentifier);
        } @catch (__unused NSException *exception) {
            proxy = nil;
        }
    }
    if (proxy == nil) {
        Class workspaceClass = NSClassFromString(@"LSApplicationWorkspace");
        id workspace = nil;
        if (MFInstalledOrientationObjectMethod(
                workspaceClass, YES, @"defaultWorkspace", 2)) {
            @try {
                id (*sendObject)(id, SEL) = (void *)objc_msgSend;
                workspace = sendObject(
                    workspaceClass, NSSelectorFromString(@"defaultWorkspace"));
            } @catch (__unused NSException *exception) {
                workspace = nil;
            }
        }
        id applications = MFInstalledOrientationObjectGetter(
            workspace, @"allApplications");
        if ([applications conformsToProtocol:@protocol(NSFastEnumeration)]) {
            for (id candidate in applications) {
                NSString *candidateIdentifier =
                    MFInstalledOrientationObjectGetter(
                        candidate, @"bundleIdentifier");
                if ([candidateIdentifier isEqualToString:bundleIdentifier]) {
                    proxy = candidate;
                    break;
                }
            }
        }
    }
    NSString *actualIdentifier = MFInstalledOrientationObjectGetter(
        proxy, @"bundleIdentifier");
    NSURL *bundleURL = MFInstalledOrientationObjectGetter(proxy, @"bundleURL");
    BOOL proxyIdentityMatches =
        [actualIdentifier isKindOfClass:NSString.class] &&
        [actualIdentifier isEqualToString:bundleIdentifier] &&
        [bundleURL isKindOfClass:NSURL.class] &&
        [bundleURL.pathExtension.lowercaseString isEqualToString:@"app"];
    if (!proxyIdentityMatches) {
        return @"application-proxy-identity-mismatch";
    }

    NSBundle *bundle = [NSBundle bundleWithURL:bundleURL];
    BOOL bundleMatches = bundle != nil &&
        [bundle.bundleIdentifier isEqualToString:bundleIdentifier];
    result[@"bundleIdentityMatches"] = @(bundleMatches);
    if (!bundleMatches) {
        return @"application-bundle-identity-mismatch";
    }

    NSString *deviceSuffix = UIDevice.currentDevice.userInterfaceIdiom ==
        UIUserInterfaceIdiomPad ? @"~ipad" : @"~iphone";
    NSString *deviceKey = [@"UISupportedInterfaceOrientations"
        stringByAppendingString:deviceSuffix];
    id deviceValue = bundle.infoDictionary[deviceKey];
    id baseValue = bundle.infoDictionary[@"UISupportedInterfaceOrientations"];
    NSArray *values = [deviceValue isKindOfClass:NSArray.class]
        ? deviceValue : ([baseValue isKindOfClass:NSArray.class]
            ? baseValue : nil);
    NSString *sourceKey = [deviceValue isKindOfClass:NSArray.class]
        ? deviceKey : @"UISupportedInterfaceOrientations";
    if (values.count > 0) {
        MFInstalledOrientationDeclaration *declaration = [MFInstalledOrientationDeclaration new];
        declaration.infoPlistPath = [bundle.bundlePath stringByAppendingPathComponent:@"Info.plist"];
        declaration.infoPlistModificationDate =
            MFInstalledOrientationModificationDate(declaration.infoPlistPath);
        declaration.values = values;declaration.sourceKey = sourceKey;
        if (declaration.infoPlistModificationDate != nil) {
            @synchronized (cache) { cache[bundleIdentifier] = declaration; }
        }
    }
    *valuesOut = values;*sourceKeyOut = sourceKey;*cacheHitOut = NO;
    return nil;
}

NSDictionary<NSString *, id> *MFSmallWindowInstalledOrientationPolicy(
    NSString *bundleIdentifier,
    NSInteger currentInterfaceOrientation
) {
    NSMutableDictionary<NSString *, id> *result = [@{
        @"resolved": @NO,
        @"constrained": @NO,
        @"aspect": @"unresolved",
        @"aspectValue": @(MFSmallWindowOrientationAspectUnresolved),
        @"orientationMask": @0,
        @"preferredOrientation": @(UIInterfaceOrientationUnknown),
        @"supportsPortrait": @NO,
        @"supportsLandscape": @NO,
        @"source": @"LSApplicationProxy.bundleURL-NSBundle-Info.plist",
        @"sourceKey": @"",
        @"bundleIdentityMatches": @NO,
        @"declaredOrientationCount": @0,
        @"failureReason": @"application-proxy-unavailable",
        @"readOnly": @YES,
        @"privateOrientationSetterUsed": @NO
    } mutableCopy];
    if (bundleIdentifier.length == 0) {
        result[@"failureReason"] = @"bundle-identifier-empty";
        return [result copy];
    }

    NSArray *values = nil;
    NSString *sourceKey = @"";
    BOOL cacheHit = NO;
    NSString *declarationFailure = MFInstalledOrientationResolveDeclaration(
        bundleIdentifier, result, &values, &sourceKey, &cacheHit);
    result[@"declarationCacheHit"] = @(cacheHit);
    if (declarationFailure != nil) {
        result[@"failureReason"] = declarationFailure;
        return [result copy];
    }
    result[@"sourceKey"] = sourceKey ?: @"";
    result[@"declaredOrientationCount"] = @(values.count);
    if (values.count == 0) {
        result[@"failureReason"] = @"orientation-array-unavailable";
        return [result copy];
    }

    UIInterfaceOrientationMask mask = 0;
    UIInterfaceOrientation firstOrientation = UIInterfaceOrientationUnknown;
    BOOL valuesValid = YES;
    for (id candidate in values) {
        if (![candidate isKindOfClass:NSString.class]) {
            valuesValid = NO;
            break;
        }
        UIInterfaceOrientation orientation =
            MFInstalledOrientationValue(candidate);
        UIInterfaceOrientationMask orientationMask =
            MFInstalledOrientationMask(orientation);
        if (orientationMask == 0) {
            valuesValid = NO;
            break;
        }
        if (firstOrientation == UIInterfaceOrientationUnknown) {
            firstOrientation = orientation;
        }
        mask |= orientationMask;
    }
    if (!valuesValid || mask == 0) {
        result[@"failureReason"] = @"orientation-array-invalid";
        return [result copy];
    }

    BOOL supportsPortrait = (mask &
        (UIInterfaceOrientationMaskPortrait |
         UIInterfaceOrientationMaskPortraitUpsideDown)) != 0;
    BOOL supportsLandscape = (mask &
        UIInterfaceOrientationMaskLandscape) != 0;
    MFSmallWindowOrientationAspect aspect =
        MFSmallWindowOrientationAspectForSupport(
            supportsPortrait, supportsLandscape);
    UIInterfaceOrientation current =
        (UIInterfaceOrientation)currentInterfaceOrientation;
    UIInterfaceOrientation preferred =
        (MFInstalledOrientationMask(current) & mask) != 0
            ? current : firstOrientation;
    result[@"resolved"] = @YES;
    result[@"constrained"] = @(
        aspect != MFSmallWindowOrientationAspectUnresolved);
    result[@"aspect"] = MFInstalledOrientationAspectName(aspect);
    result[@"aspectValue"] = @(aspect);
    result[@"orientationMask"] = @((NSUInteger)mask);
    result[@"preferredOrientation"] = @(preferred);
    result[@"supportsPortrait"] = @(supportsPortrait);
    result[@"supportsLandscape"] = @(supportsLandscape);
    result[@"failureReason"] = @"";
    return [result copy];
}
