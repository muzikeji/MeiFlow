#import "MFColdSceneOrientation.h"
#import "MFSmallWindowInterfaceOrientation.h"
#include <math.h>
#include <string.h>

@protocol MFColdNativeOrientationResolver <NSObject>
- (instancetype)initWithTargetOrientation:(long long)target currentOrientation:(long long)current;
- (long long)interfaceOrientationForSupportedOrientations:(unsigned long long)mask
                                    preferredOrientation:(long long)preferred;
@end

static const char *MFColdOrientationType(const char *type) {
    if (type == NULL) return "";
    while (*type && strchr("rnNoORV", *type)) type++;
    return type;
}

static BOOL MFColdOrientationAccessor(id object, NSString *name,
                                       const char *type, BOOL setter,
                                       void *value) {
    SEL selector = NSSelectorFromString(name);
    if (object == nil || ![object respondsToSelector:selector]) return NO;
    NSMethodSignature *signature = [object methodSignatureForSelector:selector];
    if (signature.numberOfArguments != (setter ? 3 : 2)) return NO;
    const char *actual = MFColdOrientationType(setter ?
        [signature getArgumentTypeAtIndex:2] : signature.methodReturnType);
    BOOL matches = *type == '@' ? *actual == '@' : strcmp(actual, type) == 0;
    if (!matches || (setter && strcmp(MFColdOrientationType(signature.methodReturnType), "v"))) return NO;
    if (value == NULL) return YES;
    @try {
        NSInvocation *invocation = [NSInvocation invocationWithMethodSignature:signature];
        invocation.target = object;
        invocation.selector = selector;
        if (setter) [invocation setArgument:value atIndex:2];
        [invocation invoke];
        if (!setter) [invocation getReturnValue:value];
        return YES;
    } @catch (__unused NSException *exception) { return NO; }
}

BOOL MFSeedColdSceneSettings(id settings, NSUInteger supportedOrientations,
                             NSInteger workspaceOrientation, CGRect fixedBounds,
                             NSDictionary<NSString *, id> **details) {
    if (details != NULL) *details = @{ @"accepted": @NO };
    // UIKit's four concrete orientations occupy bits 1 through 4.
    NSUInteger mask = supportedOrientations & 0x1e;
    if (settings == nil || mask == 0 || mask != supportedOrientations ||
        !isfinite(fixedBounds.origin.x) || !isfinite(fixedBounds.origin.y) ||
        !isfinite(fixedBounds.size.width) || !isfinite(fixedBounds.size.height) ||
        fixedBounds.size.width <= 0 || fixedBounds.size.height <= 0) return NO;
    Class resolverClass = NSClassFromString(@"BSCanonicalOrientationMapResolver");
    NSMethodSignature *initializer = [resolverClass instanceMethodSignatureForSelector:
        @selector(initWithTargetOrientation:currentOrientation:)];
    NSMethodSignature *resolve = [resolverClass instanceMethodSignatureForSelector:
        @selector(interfaceOrientationForSupportedOrientations:preferredOrientation:)];
    BOOL resolverABI = initializer.numberOfArguments == 4 && resolve.numberOfArguments == 4 &&
        *MFColdOrientationType(initializer.methodReturnType) == '@' &&
        !strcmp(MFColdOrientationType([initializer getArgumentTypeAtIndex:2]), "q") &&
        !strcmp(MFColdOrientationType([initializer getArgumentTypeAtIndex:3]), "q") &&
        !strcmp(MFColdOrientationType(resolve.methodReturnType), "q") &&
        !strcmp(MFColdOrientationType([resolve getArgumentTypeAtIndex:2]), "Q") &&
        !strcmp(MFColdOrientationType([resolve getArgumentTypeAtIndex:3]), "q");
    if (!resolverABI) return NO;

    struct { const char *name; const char *type; } setters[] = {
        {"setFrame:", @encode(CGRect)}, {"setForeground:", @encode(BOOL)},
        {"setInterfaceOrientation:", "q"}, {"setInterfaceOrientationMode:", "q"},
        {"setInterfaceOrientationMapResolver:", "@"}
    };
    for (NSUInteger i = 0; i < sizeof(setters)/sizeof(setters[0]); i++) {
        if (!MFColdOrientationAccessor(settings, @(setters[i].name), setters[i].type, YES, NULL)) return NO;
    }
    // 1.0.2-002: the host reference angle pair exists from iOS 17 (21B91);
    // iOS 16 (20A380) settings carry only the interface orientation, its mode
    // and the map resolver. The pair is written and verified as one unit: all
    // four accessors, or none of them.
    NSUInteger hostAngleAccessors =
        (MFColdOrientationAccessor(settings, @"setHostReferenceAngleMode:", "Q", YES, NULL) ? 1 : 0) +
        (MFColdOrientationAccessor(settings, @"setAngleFromHostReferenceUprightDirection:", "d", YES, NULL) ? 1 : 0) +
        (MFColdOrientationAccessor(settings, @"hostReferenceAngleMode", "Q", NO, NULL) ? 1 : 0) +
        (MFColdOrientationAccessor(settings, @"angleFromHostReferenceUprightDirection", "d", NO, NULL) ? 1 : 0);
    if (hostAngleAccessors != 0 && hostAngleAccessors != 4) return NO;
    BOOL hostAnglePair = hostAngleAccessors == 4;
    @try {
        BOOL workspaceResolved = MFSmallWindowInterfaceOrientationIsValid(workspaceOrientation);
        NSInteger basis = workspaceResolved ? workspaceOrientation : UIInterfaceOrientationPortrait;
        id<MFColdNativeOrientationResolver> selector = [(id<MFColdNativeOrientationResolver>)[resolverClass alloc]
            initWithTargetOrientation:basis currentOrientation:basis];
        long long orientation = [selector interfaceOrientationForSupportedOrientations:mask preferredOrientation:0];
        if (!MFSmallWindowInterfaceOrientationIsValid(orientation) || !(mask & (1ULL << orientation))) return NO;
        id resolver = [(id<MFColdNativeOrientationResolver>)[resolverClass alloc]
            initWithTargetOrientation:orientation currentOrientation:orientation];
        if (resolver == nil) return NO;

        // 21B91 main-display contract: natural portrait reference frame,
        // application orientation mode 1, host reference mode 2. Angles are
        // degrees from portrait upright, not the current workspace's aspect.
        // 20A380 has no host reference angle: orientation, mode and resolver.
        long long mode = 1;
        unsigned long long hostMode = 2;
        double angle = orientation == UIInterfaceOrientationLandscapeRight ? 90.0 :
            orientation == UIInterfaceOrientationLandscapeLeft ? -90.0 :
            orientation == UIInterfaceOrientationPortraitUpsideDown ? 180.0 : 0.0;
        BOOL foreground = YES;
        BOOL written = MFColdOrientationAccessor(settings, @"setFrame:", @encode(CGRect), YES, &fixedBounds) &&
            MFColdOrientationAccessor(settings, @"setInterfaceOrientation:", "q", YES, &orientation) &&
            MFColdOrientationAccessor(settings, @"setInterfaceOrientationMode:", "q", YES, &mode) &&
            (!hostAnglePair ||
             (MFColdOrientationAccessor(settings, @"setHostReferenceAngleMode:", "Q", YES, &hostMode) &&
              MFColdOrientationAccessor(settings, @"setAngleFromHostReferenceUprightDirection:", "d", YES, &angle))) &&
            MFColdOrientationAccessor(settings, @"setInterfaceOrientationMapResolver:", "@", YES, &resolver) &&
            MFColdOrientationAccessor(settings, @"setForeground:", @encode(BOOL), YES, &foreground);
        CGRect frameRead = CGRectZero;
        long long orientationRead = 0, modeRead = 0;
        unsigned long long hostModeRead = 0;
        double angleRead = 0;
        BOOL foregroundRead = NO, backgroundRead = YES;
        __unsafe_unretained id resolverRead = nil;
        BOOL verified = written &&
            MFColdOrientationAccessor(settings, @"frame", @encode(CGRect), NO, &frameRead) && CGRectEqualToRect(frameRead, fixedBounds) &&
            MFColdOrientationAccessor(settings, @"interfaceOrientation", "q", NO, &orientationRead) && orientationRead == orientation &&
            MFColdOrientationAccessor(settings, @"interfaceOrientationMode", "q", NO, &modeRead) && modeRead == mode &&
            (!hostAnglePair ||
             (MFColdOrientationAccessor(settings, @"hostReferenceAngleMode", "Q", NO, &hostModeRead) && hostModeRead == hostMode &&
              MFColdOrientationAccessor(settings, @"angleFromHostReferenceUprightDirection", "d", NO, &angleRead) && angleRead == angle)) &&
            MFColdOrientationAccessor(settings, @"interfaceOrientationMapResolver", "@", NO, &resolverRead) && resolverRead == resolver &&
            MFColdOrientationAccessor(settings, @"isForeground", @encode(BOOL), NO, &foregroundRead) && foregroundRead &&
            MFColdOrientationAccessor(settings, @"isBackgrounded", @encode(BOOL), NO, &backgroundRead) && !backgroundRead;
        if (details != NULL) *details = @{
            @"accepted": @(verified), @"mask": @(mask), @"orientation": @(orientation),
            @"workspaceOrientation": @(workspaceOrientation), @"workspaceResolved": @(workspaceResolved),
            @"frame": NSStringFromCGRect(frameRead), @"angle": @(angleRead),
            @"orientationMode": @(modeRead), @"hostReferenceAngleMode": @(hostModeRead),
            @"hostReferenceAngleContract": hostAnglePair ?
                @"ios17-host-reference-angle" : @"ios16-interface-orientation-only",
            @"source": @"cold-install-mask-system-canonical-resolver",
            @"scope": @"unissued-main-display-parameters-only"
        };
        return verified;
    } @catch (__unused NSException *exception) { return NO; }
}
