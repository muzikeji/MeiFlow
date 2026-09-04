#import "MFWeChatHighLevelRoutePassiveProbe.h"

#import "MFABICapabilityResolver.h"
#import "MFQuickReplyPlatform.h"

#import <UIKit/UIKit.h>
#import <dlfcn.h>
#import <objc/runtime.h>
#import <stdatomic.h>
#import <stdint.h>

#if __has_feature(ptrauth_calls)
#import <ptrauth.h>
#endif

#if __has_include(<substrate.h>)
#import <substrate.h>
#else
extern void MSHookMessageEx(Class _class, SEL message, IMP hook, IMP *old);
#endif

static NSString * const MFWHManagerClassName = @"MMMsgLogicManager";
static NSString * const MFWHPushShortSelectorName =
    @"PushLogicControllerByContact:navigationController:animated:jumpToLocationNode:";
static NSString * const MFWHPushSixSelectorName =
    @"PushLogicControllerByContact:navigationController:animated:jumpToLocationNode:reuse:extraInfo:";
static NSString * const MFWHPushSelectorName =
    @"PushLogicControllerByContact:navigationController:animated:jumpToLocationNode:reuse:extraInfo:completion:";
static NSString * const MFWHPushSpecSelectorName =
    @"PushSpecLogicControllerByContact:navigationController:";
static NSString * const MFWHOpenSelectorName =
    @"OpenMsgWindowByContact:jumpToLocationNode:reuse:extraInfo:completion:";
static NSString * const MFWHPushShortTypes = @"v44@0:8@16@24B32@36";
static NSString * const MFWHPushSixTypes =
    @"v56@0:8@16@24B32@36B44@48";
static NSString * const MFWHPushTypes =
    @"v64@0:8@16@24B32@36B44@48@?56";
static NSString * const MFWHPushSpecTypes = @"v32@0:8@16@24";
static NSString * const MFWHOpenTypes = @"v52@0:8@16@24B32@36@?44";
static NSUInteger const MFWHPushShortArgumentCount = 6;
static NSUInteger const MFWHPushSixArgumentCount = 8;
static NSUInteger const MFWHPushArgumentCount = 9;
static NSUInteger const MFWHPushSpecArgumentCount = 4;
static NSUInteger const MFWHOpenArgumentCount = 7;
static NSUInteger const MFWHPushShortDiagnosticOffset = 0x43179cc;
static NSUInteger const MFWHPushSixDiagnosticOffset = 0x43184dc;
static NSUInteger const MFWHPushDiagnosticOffset = 0x3d6976c;
static NSUInteger const MFWHPushSpecDiagnosticOffset = 0x431a144;
static NSUInteger const MFWHOpenDiagnosticOffset = 0x3d6a308;
static NSUInteger const MFWHMaximumInstallAttempts = 12;
static NSTimeInterval const MFWHInstallRetryDelay = 0.2;
static NSUInteger const MFWHMaximumInvocationCount = 64;
static NSTimeInterval const MFWHSettledDelay = 0.45;
static NSUInteger const MFWHMaximumControllerDepth = 12;

typedef void (*MFWHPushShortIMP)(id, SEL, id, id, BOOL, id);
typedef void (*MFWHPushSixIMP)(id, SEL, id, id, BOOL, id, BOOL, id);
typedef void (*MFWHPushIMP)(id, SEL, id, id, BOOL, id, BOOL, id, id);
typedef void (*MFWHPushSpecIMP)(id, SEL, id, id);
typedef void (*MFWHOpenIMP)(id, SEL, id, id, BOOL, id, id);

static MFWHPushShortIMP MFWHOriginalPushShort;
static MFWHPushSixIMP MFWHOriginalPushSix;
static MFWHPushIMP MFWHOriginalPush;
static MFWHPushSpecIMP MFWHOriginalPushSpec;
static MFWHOpenIMP MFWHOriginalOpen;
static _Atomic(uint64_t) MFWHInvocationSequence = 0;
static _Atomic(uint64_t) MFWHFullRouteSequence = 0;
static _Atomic(BOOL) MFWHInvocationSuppressionLogged = NO;
static _Thread_local NSUInteger MFWHInvocationDepth = 0;

@interface MFWeChatHighLevelRoutePassiveProbe ()
@property (nonatomic, assign) BOOL started;
@property (nonatomic, assign) BOOL installationAttempted;
@property (nonatomic, assign) BOOL pushShortInstalled;
@property (nonatomic, assign) BOOL pushSixInstalled;
@property (nonatomic, assign) BOOL pushInstalled;
@property (nonatomic, assign) BOOL pushSpecInstalled;
@property (nonatomic, assign) BOOL openInstalled;
@property (nonatomic, weak) id lastFullRouteContact;
@property (nonatomic, weak) id lastFullRouteNavigation;
@property (nonatomic, assign) uint64_t lastFullRouteSequence;
- (void)installAtAttempt:(NSUInteger)attempt;
- (void)noteFullRouteContact:(id)contact
                  navigation:(id)navigation
                    sequence:(uint64_t)sequence;
@end

static const void *MFWHNormalizedIMP(IMP implementation) {
    if (implementation == NULL) {
        return NULL;
    }
#if __has_feature(ptrauth_calls)
    return ptrauth_strip((const void *)implementation,
                         ptrauth_key_function_pointer);
#else
    return (const void *)implementation;
#endif
}

static BOOL MFWHIMPEqual(IMP left, IMP right) {
    return left != NULL && right != NULL &&
        MFWHNormalizedIMP(left) == MFWHNormalizedIMP(right);
}

static NSString *MFWHClassName(id object) {
    Class cls = object == nil ? Nil : object_getClass(object);
    return cls == Nil ? @"" : NSStringFromClass(cls);
}

static UIViewController *MFWHVisibleController(UIViewController *controller,
                                                NSUInteger depth) {
    if (controller == nil || depth >= MFWHMaximumControllerDepth) {
        return controller;
    }
    UIViewController *presented = controller.presentedViewController;
    if (presented != nil && !presented.isBeingDismissed) {
        return MFWHVisibleController(presented, depth + 1);
    }
    if ([controller isKindOfClass:UINavigationController.class]) {
        UIViewController *visible =
            ((UINavigationController *)controller).visibleViewController;
        return visible == nil ? controller :
            MFWHVisibleController(visible, depth + 1);
    }
    if ([controller isKindOfClass:UITabBarController.class]) {
        UIViewController *selected =
            ((UITabBarController *)controller).selectedViewController;
        return selected == nil ? controller :
            MFWHVisibleController(selected, depth + 1);
    }
    for (UIViewController *child in controller.childViewControllers
            .reverseObjectEnumerator) {
        if (child.isViewLoaded && child.viewIfLoaded.window != nil) {
            return MFWHVisibleController(child, depth + 1);
        }
    }
    return controller;
}

static UIWindow *MFWHCurrentWindow(void) {
    if (!NSThread.isMainThread) {
        return nil;
    }
    UIWindow *fallback = nil;
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class] ||
            (scene.activationState != UISceneActivationStateForegroundActive &&
             scene.activationState !=
                UISceneActivationStateForegroundInactive)) {
            continue;
        }
        for (UIWindow *window in ((UIWindowScene *)scene).windows) {
            if (window.hidden || window.alpha <= 0.0 ||
                window.rootViewController == nil) {
                continue;
            }
            if (window.isKeyWindow) {
                return window;
            }
            fallback = fallback ?: window;
        }
    }
    return fallback;
}

static NSDictionary<NSString *, id> *MFWHUISnapshot(id navigationCandidate) {
    if (!NSThread.isMainThread) {
        return @{};
    }
    UINavigationController *navigation =
        [navigationCandidate isKindOfClass:UINavigationController.class] ?
            navigationCandidate : nil;
    UIWindow *window = nil;
    UIViewController *top = nil;
    NSUInteger navigationDepth = 0;
    @try {
        if (navigation != nil) {
            top = navigation.topViewController;
            navigationDepth = navigation.viewControllers.count;
            window = navigation.isViewLoaded ?
                navigation.viewIfLoaded.window : nil;
        } else {
            window = MFWHCurrentWindow();
            top = MFWHVisibleController(window.rootViewController, 0);
            navigation = top.navigationController;
            navigationDepth = navigation.viewControllers.count;
        }
    } @catch (__unused NSException *exception) {
        return @{};
    }
    return @{
        @"topClass": MFWHClassName(top),
        @"navigationClass": MFWHClassName(navigation),
        @"navigationDepth": @(navigationDepth),
        @"windowClass": MFWHClassName(window),
        @"sceneClass": MFWHClassName(window.windowScene),
        @"viewInWindow": @(top.isViewLoaded && top.viewIfLoaded.window != nil)
    };
}

static NSDictionary<NSString *, id> *MFWHCallerSnapshot(
    void *callerReturnAddress
) {
    Dl_info info = {0};
    uintptr_t address = (uintptr_t)callerReturnAddress;
    if (callerReturnAddress == NULL ||
        dladdr(callerReturnAddress, &info) == 0 ||
        info.dli_fname == NULL || info.dli_fbase == NULL ||
        address < (uintptr_t)info.dli_fbase) {
        return @{@"image": @"", @"returnOffset": @0,
                 @"resolved": @NO};
    }
    NSString *path = [NSString stringWithUTF8String:info.dli_fname];
    return @{
        @"image": path.lastPathComponent ?: @"",
        @"returnOffset": @(address - (uintptr_t)info.dli_fbase),
        @"resolved": @YES
    };
}

static void MFWHLogInvocation(NSString *candidate,
                              NSString *phase,
                              uint64_t sequence,
                              NSUInteger nestingDepth,
                              id manager,
                              id contact,
                              id navigationController,
                              BOOL animatedKnown,
                              BOOL animated,
                              BOOL jumpKnown,
                              id jumpNode,
                              BOOL reuseKnown,
                              BOOL reuse,
                              BOOL extraInfoKnown,
                              id extraInfo,
                              BOOL completionKnown,
                              id completion,
                              BOOL originalReturned,
                              void *callerReturnAddress) {
    NSDictionary<NSString *, id> *ui =
        MFWHUISnapshot(navigationController);
    NSDictionary<NSString *, id> *caller = phase.length > 0 &&
        [phase isEqualToString:@"before-original"] ?
            MFWHCallerSnapshot(callerReturnAddress) : @{};
    NSLog(@"[MeiFlow] wechat-high-level-route-passive event=invocation candidate=%@ phase=%@ sequence=%llu nestingDepth=%lu main=%d managerClass=%@ contactClass=%@ navigationProvided=%d navigationArgumentClass=%@ animatedKnown=%d animated=%d jumpKnown=%d jumpPresent=%d jumpClass=%@ reuseKnown=%d reuse=%d extraInfoKnown=%d extraInfoPresent=%d extraInfoClass=%@ completionKnown=%d completionPresent=%d completionClass=%@ topClass=%@ navigationClass=%@ navigationDepth=%lu windowClass=%@ sceneClass=%@ viewInWindow=%d originalReturned=%d callerResolved=%d callerImage=%@ callerReturnOffset=0x%llx routeReady=0 manualAppRoute=1 observerOnly=1 selectorInvokedByProbe=0 navigationMutated=0 fieldRead=0 identityLogged=0 nicknameLogged=0 contentCaptured=0",
          candidate, phase, (unsigned long long)sequence,
          (unsigned long)nestingDepth, NSThread.isMainThread,
          MFWHClassName(manager), MFWHClassName(contact),
          navigationController != nil, MFWHClassName(navigationController),
          animatedKnown, animated, jumpKnown, jumpNode != nil,
          MFWHClassName(jumpNode), reuseKnown, reuse, extraInfoKnown,
          extraInfo != nil, MFWHClassName(extraInfo), completionKnown,
          completion != nil,
          MFWHClassName(completion), ui[@"topClass"] ?: @"",
          ui[@"navigationClass"] ?: @"",
          (unsigned long)[ui[@"navigationDepth"] unsignedIntegerValue],
          ui[@"windowClass"] ?: @"", ui[@"sceneClass"] ?: @"",
          [ui[@"viewInWindow"] boolValue], originalReturned,
          [caller[@"resolved"] boolValue], caller[@"image"] ?: @"",
          [caller[@"returnOffset"] unsignedLongLongValue]);
}

static void MFWHScheduleSettledObservation(NSString *candidate,
                                           uint64_t sequence,
                                           id navigationController) {
    if (!NSThread.isMainThread) {
        return;
    }
    __weak id weakNavigationController = navigationController;
    dispatch_after(dispatch_time(
        DISPATCH_TIME_NOW,
        (int64_t)(MFWHSettledDelay * NSEC_PER_SEC)),
        dispatch_get_main_queue(), ^{
        NSDictionary<NSString *, id> *ui =
            MFWHUISnapshot(weakNavigationController);
        @try {
            NSLog(@"[MeiFlow] wechat-high-level-route-passive event=settled candidate=%@ sequence=%llu topClass=%@ navigationClass=%@ navigationDepth=%lu windowClass=%@ sceneClass=%@ viewInWindow=%d routeReady=0 manualAppRoute=1 observerOnly=1 selectorInvokedByProbe=0 navigationMutated=0 fieldRead=0 identityLogged=0 nicknameLogged=0 contentCaptured=0",
                  candidate, (unsigned long long)sequence,
                  ui[@"topClass"] ?: @"", ui[@"navigationClass"] ?: @"",
                  (unsigned long)
                      [ui[@"navigationDepth"] unsignedIntegerValue],
                  ui[@"windowClass"] ?: @"", ui[@"sceneClass"] ?: @"",
                  [ui[@"viewInWindow"] boolValue]);
        } @catch (__unused NSException *exception) {
        }
    });
}

static BOOL MFWHBeginObservation(uint64_t *sequenceOut,
                                 NSUInteger *depthOut) {
    uint64_t sequence = atomic_fetch_add_explicit(
        &MFWHInvocationSequence, 1, memory_order_relaxed) + 1;
    NSUInteger depth = MFWHInvocationDepth;
    MFWHInvocationDepth += 1;
    if (sequenceOut != NULL) {
        *sequenceOut = sequence;
    }
    if (depthOut != NULL) {
        *depthOut = depth;
    }
    BOOL observe = sequence <= MFWHMaximumInvocationCount;
    if (!observe && !atomic_exchange_explicit(
            &MFWHInvocationSuppressionLogged, YES, memory_order_relaxed)) {
        @try {
            NSLog(@"[MeiFlow] wechat-high-level-route-passive event=observation-suppressed maximum=%lu bounded=1 routeReady=0 observerOnly=1 selectorInvokedByProbe=0 navigationMutated=0 identityLogged=0 contentCaptured=0",
                  (unsigned long)MFWHMaximumInvocationCount);
        } @catch (__unused NSException *exception) {
        }
    }
    return observe;
}

static __attribute__((noinline)) void MFWHPushShortHook(
    id manager,
    SEL selector,
    id contact,
    id navigationController,
    BOOL animated,
    id jumpNode
) {
    uint64_t sequence = 0;
    NSUInteger depth = 0;
    BOOL observe = MFWHBeginObservation(&sequence, &depth);
    void *caller = observe ? __builtin_extract_return_addr(
        __builtin_return_address(0)) : NULL;
    if (observe) {
        @try {
            MFWHLogInvocation(@"push-short", @"before-original", sequence,
                              depth, manager, contact, navigationController,
                              YES, animated, YES, jumpNode, NO, NO, NO, nil,
                              NO, nil, NO, caller);
        } @catch (__unused NSException *exception) {
        }
    }
    BOOL originalReturned = NO;
    @try {
        MFWHOriginalPushShort(manager, selector, contact,
                              navigationController, animated, jumpNode);
        originalReturned = YES;
    } @finally {
        MFWHInvocationDepth -= 1;
        if (observe) {
            @try {
                MFWHLogInvocation(@"push-short", @"after-original",
                                  sequence, depth, manager, contact,
                                  navigationController, YES, animated, YES,
                                  jumpNode, NO, NO, NO, nil, NO, nil,
                                  originalReturned, NULL);
                if (originalReturned) {
                    MFWHScheduleSettledObservation(
                        @"push-short", sequence, navigationController);
                }
            } @catch (__unused NSException *exception) {
            }
        }
    }
}

static __attribute__((noinline)) void MFWHPushSixHook(
    id manager,
    SEL selector,
    id contact,
    id navigationController,
    BOOL animated,
    id jumpNode,
    BOOL reuse,
    id extraInfo
) {
    uint64_t sequence = 0;
    NSUInteger depth = 0;
    BOOL observe = MFWHBeginObservation(&sequence, &depth);
    void *caller = observe ? __builtin_extract_return_addr(
        __builtin_return_address(0)) : NULL;
    if (observe) {
        @try {
            MFWHLogInvocation(@"push-six", @"before-original", sequence,
                              depth, manager, contact, navigationController,
                              YES, animated, YES, jumpNode, YES, reuse, YES,
                              extraInfo, NO, nil, NO, caller);
        } @catch (__unused NSException *exception) {
        }
    }
    BOOL originalReturned = NO;
    @try {
        MFWHOriginalPushSix(manager, selector, contact,
                            navigationController, animated, jumpNode,
                            reuse, extraInfo);
        originalReturned = YES;
    } @finally {
        MFWHInvocationDepth -= 1;
        if (observe) {
            @try {
                MFWHLogInvocation(@"push-six", @"after-original", sequence,
                                  depth, manager, contact,
                                  navigationController, YES, animated, YES,
                                  jumpNode, YES, reuse, YES, extraInfo, NO,
                                  nil, originalReturned, NULL);
                if (originalReturned) {
                    MFWHScheduleSettledObservation(
                        @"push-six", sequence, navigationController);
                }
            } @catch (__unused NSException *exception) {
            }
        }
    }
}

static __attribute__((noinline)) void MFWHPushHook(
    id manager,
    SEL selector,
    id contact,
    id navigationController,
    BOOL animated,
    id jumpNode,
    BOOL reuse,
    id extraInfo,
    id completion
) {
    uint64_t fullRouteSequence = atomic_fetch_add_explicit(
        &MFWHFullRouteSequence, 1, memory_order_relaxed) + 1;
    [[MFWeChatHighLevelRoutePassiveProbe sharedProbe]
        noteFullRouteContact:contact
                   navigation:navigationController
                     sequence:fullRouteSequence];
    uint64_t sequence = 0;
    NSUInteger depth = 0;
    BOOL observe = MFWHBeginObservation(&sequence, &depth);
    void *caller = observe ? __builtin_extract_return_addr(
        __builtin_return_address(0)) : NULL;
    if (observe) {
        @try {
            MFWHLogInvocation(@"push-full", @"before-original", sequence,
                              depth, manager, contact, navigationController,
                              YES, animated, YES, jumpNode, YES, reuse,
                              YES, extraInfo, YES, completion, NO, caller);
        } @catch (__unused NSException *exception) {
        }
    }
    BOOL originalReturned = NO;
    @try {
        MFWHOriginalPush(manager, selector, contact, navigationController,
                         animated, jumpNode, reuse, extraInfo, completion);
        originalReturned = YES;
    } @finally {
        MFWHInvocationDepth -= 1;
        if (observe) {
            @try {
                MFWHLogInvocation(@"push-full", @"after-original", sequence,
                                  depth, manager, contact,
                                  navigationController, YES, animated,
                                  YES, jumpNode, YES, reuse, YES, extraInfo,
                                  YES, completion, originalReturned, NULL);
                if (originalReturned) {
                    MFWHScheduleSettledObservation(
                        @"push-full", sequence, navigationController);
                }
            } @catch (__unused NSException *exception) {
            }
        }
    }
}

static __attribute__((noinline)) void MFWHPushSpecHook(
    id manager,
    SEL selector,
    id contact,
    id navigationController
) {
    uint64_t sequence = 0;
    NSUInteger depth = 0;
    BOOL observe = MFWHBeginObservation(&sequence, &depth);
    void *caller = observe ? __builtin_extract_return_addr(
        __builtin_return_address(0)) : NULL;
    if (observe) {
        @try {
            MFWHLogInvocation(@"push-spec", @"before-original", sequence,
                              depth, manager, contact, navigationController,
                              NO, NO, NO, nil, NO, NO, NO, nil, NO, nil,
                              NO, caller);
        } @catch (__unused NSException *exception) {
        }
    }
    BOOL originalReturned = NO;
    @try {
        MFWHOriginalPushSpec(manager, selector, contact,
                             navigationController);
        originalReturned = YES;
    } @finally {
        MFWHInvocationDepth -= 1;
        if (observe) {
            @try {
                MFWHLogInvocation(@"push-spec", @"after-original",
                                  sequence, depth, manager, contact,
                                  navigationController, NO, NO, NO, nil, NO,
                                  NO, NO, nil, NO, nil, originalReturned,
                                  NULL);
                if (originalReturned) {
                    MFWHScheduleSettledObservation(
                        @"push-spec", sequence, navigationController);
                }
            } @catch (__unused NSException *exception) {
            }
        }
    }
}

static __attribute__((noinline)) void MFWHOpenHook(
    id manager,
    SEL selector,
    id contact,
    id jumpNode,
    BOOL reuse,
    id extraInfo,
    id completion
) {
    uint64_t sequence = 0;
    NSUInteger depth = 0;
    BOOL observe = MFWHBeginObservation(&sequence, &depth);
    void *caller = observe ? __builtin_extract_return_addr(
        __builtin_return_address(0)) : NULL;
    if (observe) {
        @try {
            MFWHLogInvocation(@"open-window", @"before-original", sequence,
                              depth, manager, contact, nil, NO, NO, YES,
                              jumpNode, YES, reuse, YES, extraInfo, YES,
                              completion, NO, caller);
        } @catch (__unused NSException *exception) {
        }
    }
    BOOL originalReturned = NO;
    @try {
        MFWHOriginalOpen(manager, selector, contact, jumpNode, reuse,
                         extraInfo, completion);
        originalReturned = YES;
    } @finally {
        MFWHInvocationDepth -= 1;
        if (observe) {
            @try {
                MFWHLogInvocation(@"open-window", @"after-original",
                                  sequence, depth, manager, contact, nil,
                                  NO, NO, YES, jumpNode, YES, reuse, YES,
                                  extraInfo, YES, completion,
                                  originalReturned, NULL);
                if (originalReturned) {
                    MFWHScheduleSettledObservation(
                        @"open-window", sequence, nil);
                }
            } @catch (__unused NSException *exception) {
            }
        }
    }
}

@implementation MFWeChatHighLevelRoutePassiveProbe

+ (instancetype)sharedProbe {
    static MFWeChatHighLevelRoutePassiveProbe *probe;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        probe = [MFWeChatHighLevelRoutePassiveProbe new];
    });
    return probe;
}

- (void)noteFullRouteContact:(id)contact
                  navigation:(id)navigation
                    sequence:(uint64_t)sequence {
    if (!NSThread.isMainThread || sequence == 0) {
        return;
    }
    self.lastFullRouteContact = contact;
    self.lastFullRouteNavigation = navigation;
    self.lastFullRouteSequence = sequence;
}

- (void)start {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self start];
        });
        return;
    }
    if (!MFQuickReplyCurrentProcessMatchesPlatform(
            MFQuickReplyPlatformWeChat)) {
        NSLog(@"[MeiFlow] wechat-high-level-route-passive event=install-rejected reason=host-mismatch routeReady=0 observerOnly=1 selectorInvokedByProbe=0 navigationMutated=0 identityLogged=0 contentCaptured=0");
        return;
    }
    if (self.started) {
        return;
    }
    self.started = YES;
    [self installAtAttempt:0];
}

- (void)installAtAttempt:(NSUInteger)attempt {
    if (self.installationAttempted || self.pushShortInstalled ||
        self.pushSixInstalled || self.pushInstalled ||
        self.pushSpecInstalled || self.openInstalled) {
        return;
    }
    IMP pushShortImplementation = NULL;
    IMP pushSixImplementation = NULL;
    IMP pushImplementation = NULL;
    IMP pushSpecImplementation = NULL;
    IMP openImplementation = NULL;
    NSDictionary<NSString *, id> *pushShortDecision =
        MFABICapabilityResolve(
            MFWHManagerClassName, MFWHPushShortSelectorName, NO,
            @"MMMsgLogicManager", MFWHPushShortTypes,
            MFWHPushShortArgumentCount, @"WeChat",
            MFABICapabilityImagePolicyExact,
            @(MFWHPushShortDiagnosticOffset), &pushShortImplementation);
    NSDictionary<NSString *, id> *pushSixDecision = MFABICapabilityResolve(
        MFWHManagerClassName, MFWHPushSixSelectorName, NO,
        @"MMMsgLogicManager", MFWHPushSixTypes, MFWHPushSixArgumentCount,
        @"WeChat", MFABICapabilityImagePolicyExact,
        @(MFWHPushSixDiagnosticOffset), &pushSixImplementation);
    NSDictionary<NSString *, id> *pushDecision = MFABICapabilityResolve(
        MFWHManagerClassName, MFWHPushSelectorName, NO,
        @"MMMsgLogicManager", MFWHPushTypes, MFWHPushArgumentCount,
        @"WeChat", MFABICapabilityImagePolicyExact,
        @(MFWHPushDiagnosticOffset), &pushImplementation);
    NSDictionary<NSString *, id> *pushSpecDecision = MFABICapabilityResolve(
        MFWHManagerClassName, MFWHPushSpecSelectorName, NO,
        @"MMMsgLogicManager", MFWHPushSpecTypes,
        MFWHPushSpecArgumentCount, @"WeChat",
        MFABICapabilityImagePolicyExact,
        @(MFWHPushSpecDiagnosticOffset), &pushSpecImplementation);
    NSDictionary<NSString *, id> *openDecision = MFABICapabilityResolve(
        MFWHManagerClassName, MFWHOpenSelectorName, NO,
        @"MMMsgLogicManager", MFWHOpenTypes, MFWHOpenArgumentCount,
        @"WeChat", MFABICapabilityImagePolicyExact,
        @(MFWHOpenDiagnosticOffset), &openImplementation);
    BOOL methodsReady =
        [pushShortDecision[@"methodAvailable"] boolValue] &&
        [pushSixDecision[@"methodAvailable"] boolValue] &&
        [pushDecision[@"methodAvailable"] boolValue] &&
        [pushSpecDecision[@"methodAvailable"] boolValue] &&
        [openDecision[@"methodAvailable"] boolValue];
    if (!methodsReady && attempt + 1 < MFWHMaximumInstallAttempts) {
        NSLog(@"[MeiFlow] wechat-high-level-route-passive event=install-waiting attempt=%lu pushShortMethod=%d pushSixMethod=%d pushMethod=%d pushSpecMethod=%d openMethod=%d bounded=1 routeReady=0 observerOnly=1 selectorInvokedByProbe=0 navigationMutated=0 identityLogged=0 contentCaptured=0",
              (unsigned long)attempt,
              [pushShortDecision[@"methodAvailable"] boolValue],
              [pushSixDecision[@"methodAvailable"] boolValue],
              [pushDecision[@"methodAvailable"] boolValue],
              [pushSpecDecision[@"methodAvailable"] boolValue],
              [openDecision[@"methodAvailable"] boolValue]);
        __weak typeof(self) weakSelf = self;
        dispatch_after(dispatch_time(
            DISPATCH_TIME_NOW,
            (int64_t)(MFWHInstallRetryDelay * NSEC_PER_SEC)),
            dispatch_get_main_queue(), ^{
            [weakSelf installAtAttempt:attempt + 1];
        });
        return;
    }
    self.installationAttempted = YES;
    Class targetClass = NSClassFromString(MFWHManagerClassName);

    IMP pushShortReturnedOriginal = NULL;
    BOOL pushShortAdmitted = [pushShortDecision[@"admitted"] boolValue] &&
        targetClass != Nil && pushShortImplementation != NULL;
    if (pushShortAdmitted) {
        MFWHOriginalPushShort =
            (MFWHPushShortIMP)(void *)pushShortImplementation;
        MSHookMessageEx(
            targetClass, NSSelectorFromString(MFWHPushShortSelectorName),
            (IMP)MFWHPushShortHook, &pushShortReturnedOriginal);
        if (pushShortReturnedOriginal != NULL) {
            MFWHOriginalPushShort =
                (MFWHPushShortIMP)(void *)pushShortReturnedOriginal;
        }
        IMP installed = class_getMethodImplementation(
            targetClass, NSSelectorFromString(MFWHPushShortSelectorName));
        self.pushShortInstalled =
            MFWHIMPEqual(installed, (IMP)MFWHPushShortHook) &&
            MFWHIMPEqual(pushShortReturnedOriginal,
                         pushShortImplementation) &&
            MFWHOriginalPushShort != NULL;
    }
    NSLog(@"[MeiFlow] wechat-high-level-route-passive event=install candidate=push-short admitted=%d installed=%d reason=%@ ownerMatch=%d typesMatch=%d argumentsMatch=%d imageMatch=%d directDispatchMatch=%d offset=0x%llx diagnosticOffset=0x%llx offsetMatches=%d offsetDiagnosticOnly=%d returnedOriginalMatches=%d routeReady=0 observerOnly=1 selectorInvokedByProbe=0 navigationMutated=0 identityLogged=0 contentCaptured=0",
          pushShortAdmitted, self.pushShortInstalled,
          pushShortDecision[@"reason"] ?: @"",
          [pushShortDecision[@"ownerIdentityMatches"] boolValue],
          [pushShortDecision[@"typesMatch"] boolValue],
          [pushShortDecision[@"argumentsMatch"] boolValue],
          [pushShortDecision[@"imageMatches"] boolValue],
          [pushShortDecision[@"directDispatchMatches"] boolValue],
          [pushShortDecision[@"offset"] unsignedLongLongValue],
          [pushShortDecision[@"diagnosticExpectedOffset"]
              unsignedLongLongValue],
          [pushShortDecision[@"offsetMatches"] boolValue],
          [pushShortDecision[@"offsetDiagnosticOnly"] boolValue],
          MFWHIMPEqual(pushShortReturnedOriginal,
                       pushShortImplementation));

    IMP pushSixReturnedOriginal = NULL;
    BOOL pushSixAdmitted = [pushSixDecision[@"admitted"] boolValue] &&
        targetClass != Nil && pushSixImplementation != NULL;
    if (pushSixAdmitted) {
        MFWHOriginalPushSix =
            (MFWHPushSixIMP)(void *)pushSixImplementation;
        MSHookMessageEx(
            targetClass, NSSelectorFromString(MFWHPushSixSelectorName),
            (IMP)MFWHPushSixHook, &pushSixReturnedOriginal);
        if (pushSixReturnedOriginal != NULL) {
            MFWHOriginalPushSix =
                (MFWHPushSixIMP)(void *)pushSixReturnedOriginal;
        }
        IMP installed = class_getMethodImplementation(
            targetClass, NSSelectorFromString(MFWHPushSixSelectorName));
        self.pushSixInstalled =
            MFWHIMPEqual(installed, (IMP)MFWHPushSixHook) &&
            MFWHIMPEqual(pushSixReturnedOriginal, pushSixImplementation) &&
            MFWHOriginalPushSix != NULL;
    }
    NSLog(@"[MeiFlow] wechat-high-level-route-passive event=install candidate=push-six admitted=%d installed=%d reason=%@ ownerMatch=%d typesMatch=%d argumentsMatch=%d imageMatch=%d directDispatchMatch=%d offset=0x%llx diagnosticOffset=0x%llx offsetMatches=%d offsetDiagnosticOnly=%d returnedOriginalMatches=%d routeReady=0 observerOnly=1 selectorInvokedByProbe=0 navigationMutated=0 identityLogged=0 contentCaptured=0",
          pushSixAdmitted, self.pushSixInstalled,
          pushSixDecision[@"reason"] ?: @"",
          [pushSixDecision[@"ownerIdentityMatches"] boolValue],
          [pushSixDecision[@"typesMatch"] boolValue],
          [pushSixDecision[@"argumentsMatch"] boolValue],
          [pushSixDecision[@"imageMatches"] boolValue],
          [pushSixDecision[@"directDispatchMatches"] boolValue],
          [pushSixDecision[@"offset"] unsignedLongLongValue],
          [pushSixDecision[@"diagnosticExpectedOffset"]
              unsignedLongLongValue],
          [pushSixDecision[@"offsetMatches"] boolValue],
          [pushSixDecision[@"offsetDiagnosticOnly"] boolValue],
          MFWHIMPEqual(pushSixReturnedOriginal, pushSixImplementation));

    IMP pushReturnedOriginal = NULL;
    BOOL pushAdmitted = [pushDecision[@"admitted"] boolValue] &&
        targetClass != Nil && pushImplementation != NULL;
    if (pushAdmitted) {
        MFWHOriginalPush = (MFWHPushIMP)(void *)pushImplementation;
        MSHookMessageEx(targetClass, NSSelectorFromString(MFWHPushSelectorName),
                        (IMP)MFWHPushHook, &pushReturnedOriginal);
        if (pushReturnedOriginal != NULL) {
            MFWHOriginalPush =
                (MFWHPushIMP)(void *)pushReturnedOriginal;
        }
        IMP installed = class_getMethodImplementation(
            targetClass, NSSelectorFromString(MFWHPushSelectorName));
        self.pushInstalled = MFWHIMPEqual(installed, (IMP)MFWHPushHook) &&
            MFWHIMPEqual(pushReturnedOriginal, pushImplementation) &&
            MFWHOriginalPush != NULL;
    }
    NSLog(@"[MeiFlow] wechat-high-level-route-passive event=install candidate=push-full admitted=%d installed=%d reason=%@ ownerMatch=%d typesMatch=%d argumentsMatch=%d imageMatch=%d directDispatchMatch=%d offset=0x%llx diagnosticOffset=0x%llx offsetMatches=%d offsetDiagnosticOnly=%d returnedOriginalMatches=%d routeReady=0 observerOnly=1 selectorInvokedByProbe=0 navigationMutated=0 identityLogged=0 contentCaptured=0",
          pushAdmitted, self.pushInstalled, pushDecision[@"reason"] ?: @"",
          [pushDecision[@"ownerIdentityMatches"] boolValue],
          [pushDecision[@"typesMatch"] boolValue],
          [pushDecision[@"argumentsMatch"] boolValue],
          [pushDecision[@"imageMatches"] boolValue],
          [pushDecision[@"directDispatchMatches"] boolValue],
          [pushDecision[@"offset"] unsignedLongLongValue],
          [pushDecision[@"diagnosticExpectedOffset"] unsignedLongLongValue],
          [pushDecision[@"offsetMatches"] boolValue],
          [pushDecision[@"offsetDiagnosticOnly"] boolValue],
          MFWHIMPEqual(pushReturnedOriginal, pushImplementation));

    IMP pushSpecReturnedOriginal = NULL;
    BOOL pushSpecAdmitted = [pushSpecDecision[@"admitted"] boolValue] &&
        targetClass != Nil && pushSpecImplementation != NULL;
    if (pushSpecAdmitted) {
        MFWHOriginalPushSpec =
            (MFWHPushSpecIMP)(void *)pushSpecImplementation;
        MSHookMessageEx(
            targetClass, NSSelectorFromString(MFWHPushSpecSelectorName),
            (IMP)MFWHPushSpecHook, &pushSpecReturnedOriginal);
        if (pushSpecReturnedOriginal != NULL) {
            MFWHOriginalPushSpec =
                (MFWHPushSpecIMP)(void *)pushSpecReturnedOriginal;
        }
        IMP installed = class_getMethodImplementation(
            targetClass, NSSelectorFromString(MFWHPushSpecSelectorName));
        self.pushSpecInstalled =
            MFWHIMPEqual(installed, (IMP)MFWHPushSpecHook) &&
            MFWHIMPEqual(pushSpecReturnedOriginal,
                         pushSpecImplementation) &&
            MFWHOriginalPushSpec != NULL;
    }
    NSLog(@"[MeiFlow] wechat-high-level-route-passive event=install candidate=push-spec admitted=%d installed=%d reason=%@ ownerMatch=%d typesMatch=%d argumentsMatch=%d imageMatch=%d directDispatchMatch=%d offset=0x%llx diagnosticOffset=0x%llx offsetMatches=%d offsetDiagnosticOnly=%d returnedOriginalMatches=%d routeReady=0 observerOnly=1 selectorInvokedByProbe=0 navigationMutated=0 identityLogged=0 contentCaptured=0",
          pushSpecAdmitted, self.pushSpecInstalled,
          pushSpecDecision[@"reason"] ?: @"",
          [pushSpecDecision[@"ownerIdentityMatches"] boolValue],
          [pushSpecDecision[@"typesMatch"] boolValue],
          [pushSpecDecision[@"argumentsMatch"] boolValue],
          [pushSpecDecision[@"imageMatches"] boolValue],
          [pushSpecDecision[@"directDispatchMatches"] boolValue],
          [pushSpecDecision[@"offset"] unsignedLongLongValue],
          [pushSpecDecision[@"diagnosticExpectedOffset"]
              unsignedLongLongValue],
          [pushSpecDecision[@"offsetMatches"] boolValue],
          [pushSpecDecision[@"offsetDiagnosticOnly"] boolValue],
          MFWHIMPEqual(pushSpecReturnedOriginal,
                       pushSpecImplementation));

    IMP openReturnedOriginal = NULL;
    BOOL openAdmitted = [openDecision[@"admitted"] boolValue] &&
        targetClass != Nil && openImplementation != NULL;
    if (openAdmitted) {
        MFWHOriginalOpen = (MFWHOpenIMP)(void *)openImplementation;
        MSHookMessageEx(targetClass, NSSelectorFromString(MFWHOpenSelectorName),
                        (IMP)MFWHOpenHook, &openReturnedOriginal);
        if (openReturnedOriginal != NULL) {
            MFWHOriginalOpen =
                (MFWHOpenIMP)(void *)openReturnedOriginal;
        }
        IMP installed = class_getMethodImplementation(
            targetClass, NSSelectorFromString(MFWHOpenSelectorName));
        self.openInstalled = MFWHIMPEqual(installed, (IMP)MFWHOpenHook) &&
            MFWHIMPEqual(openReturnedOriginal, openImplementation) &&
            MFWHOriginalOpen != NULL;
    }
    NSLog(@"[MeiFlow] wechat-high-level-route-passive event=install candidate=open-window admitted=%d installed=%d reason=%@ ownerMatch=%d typesMatch=%d argumentsMatch=%d imageMatch=%d directDispatchMatch=%d offset=0x%llx diagnosticOffset=0x%llx offsetMatches=%d offsetDiagnosticOnly=%d returnedOriginalMatches=%d routeReady=0 observerOnly=1 selectorInvokedByProbe=0 navigationMutated=0 identityLogged=0 contentCaptured=0",
          openAdmitted, self.openInstalled, openDecision[@"reason"] ?: @"",
          [openDecision[@"ownerIdentityMatches"] boolValue],
          [openDecision[@"typesMatch"] boolValue],
          [openDecision[@"argumentsMatch"] boolValue],
          [openDecision[@"imageMatches"] boolValue],
          [openDecision[@"directDispatchMatches"] boolValue],
          [openDecision[@"offset"] unsignedLongLongValue],
          [openDecision[@"diagnosticExpectedOffset"] unsignedLongLongValue],
          [openDecision[@"offsetMatches"] boolValue],
          [openDecision[@"offsetDiagnosticOnly"] boolValue],
          MFWHIMPEqual(openReturnedOriginal, openImplementation));
    NSLog(@"[MeiFlow] wechat-high-level-route-passive event=install-summary pushShort=%d pushSix=%d push=%d pushSpec=%d open=%d all=%d routeReady=0 manualAppRoute=1 observerOnly=1 selectorInvokedByProbe=0 navigationMutated=0 identityLogged=0 contentCaptured=0",
          self.pushShortInstalled, self.pushSixInstalled,
          self.pushInstalled, self.pushSpecInstalled, self.openInstalled,
          self.pushShortInstalled && self.pushSixInstalled &&
              self.pushInstalled && self.pushSpecInstalled &&
              self.openInstalled);
}

@end

BOOL MFWeChatShortRouteObservationReady(void) {
    if (!NSThread.isMainThread) {
        return NO;
    }
    MFWeChatHighLevelRoutePassiveProbe *probe =
        [MFWeChatHighLevelRoutePassiveProbe sharedProbe];
    return probe.pushShortInstalled && probe.pushInstalled;
}

uint64_t MFWeChatLatestFullRouteSequence(void) {
    return atomic_load_explicit(&MFWHFullRouteSequence,
                                memory_order_acquire);
}

BOOL MFWeChatFullRouteObservationMatches(
    uint64_t sequenceBeforeInvocation,
    id targetContact,
    id navigationController) {
    if (!NSThread.isMainThread || targetContact == nil ||
        navigationController == nil) {
        return NO;
    }
    uint64_t latest = MFWeChatLatestFullRouteSequence();
    MFWeChatHighLevelRoutePassiveProbe *probe =
        [MFWeChatHighLevelRoutePassiveProbe sharedProbe];
    return latest == sequenceBeforeInvocation + 1 &&
        probe.lastFullRouteSequence == latest &&
        probe.lastFullRouteContact == targetContact &&
        probe.lastFullRouteNavigation == navigationController;
}
