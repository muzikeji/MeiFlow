#import "MFWeChatSessionInventory.h"
#import "../../Runtime/MFPrivateABI.h"
#import "../../Runtime/MFVerboseLogging.h"
#import "../Shared/MFABICapabilityResolver.h"
#import "../Shared/MFABIContractMetadata.h"
#import "MFWeChatContextProvider.h"
#import "MFWeChatDisplayCapabilityRegistry.h"
#import "MFWeChatLiveDisplayProducer.h"
#import "../Shared/MFQuickReplyLimits.h"
#import "../Shared/MFQuickReplyPlatform.h"
#import "../Shared/MFQuickReplyDockDemand.h"

#import <UIKit/UIKit.h>
#import <dlfcn.h>
#import <objc/message.h>
#import <objc/runtime.h>
#include <math.h>
#include <stdlib.h>
#include <string.h>
#if __has_feature(ptrauth_calls)
#import <ptrauth.h>
#endif

static uint32_t const MFInventoryMaximumReportedSessionCount =
    MFQuickReplySessionCountSafetyLimit;
static NSUInteger const MFInventoryMaximumClassChainDepth = 8;
static NSUInteger const MFInventoryMaximumSessionInfoMethodCount = 64;
static NSUInteger const MFInventoryMaximumSessionInfoPropertyCount = 64;
static NSUInteger const MFInventoryMaximumContactMetadataClassCount = 2;
static NSUInteger const MFInventoryMaximumContactMethodScanCount = 1024;
static NSUInteger const MFInventoryMaximumContactPropertyScanCount = 256;
static NSUInteger const MFInventoryMaximumNicknameCandidateCount = 32;
static NSUInteger const MFInventoryMaximumActivationWindowCount = 16;
static NSUInteger const MFInventoryMaximumActivationControllerCount = 32;
static NSUInteger const MFInventoryMaximumActivationControllerDepth = 8;
static NSTimeInterval const MFInventoryInitialDelay = 0.35;
static NSTimeInterval const MFInventoryRetryDelay = 0.40;
static NSUInteger const MFInventoryMaximumStartupAttempts = 6;
// B24: while WeChat is still launching, the first attempt waits for
// did-become-active; a launch that stays inactive gets this bounded fallback.
static NSTimeInterval const MFInventoryLaunchFallbackDelay = 6.0;
static NSUInteger const MFInventoryLaunchFallbackRounds = 5;

static uintptr_t const MFInventoryDefaultCenterOffset = 3483668;
static uintptr_t const MFInventoryContextGetServiceOffset = 361882672;
static uintptr_t const MFInventoryWrapperMethodSignatureOffset = 361826088;
static uintptr_t const MFInventoryGetSessionCountOffset = 64871392;
static uintptr_t const MFInventoryGetSessionAtIndexOffset = 64871456;
static uintptr_t const MFInventoryGetSessionByUsernameOffset = 64873332;
static uintptr_t const MFInventorySessionInfoContactOffset = 66321956;
static uintptr_t const MFInventorySessionInfoUsernameOffset = 66321860;
static uintptr_t const MFInventorySessionInfoIsChatSessionOffset = 66321620;
static uintptr_t const MFInventorySessionInfoIsHiddenOffset = 66321240;
static uintptr_t const MFInventorySessionInfoIsInChatBoxOffset = 66320888;

typedef id _Nullable (*MFInventoryObjectIMP)(id, SEL);
typedef id _Nullable (*MFInventoryServiceIMP)(id, SEL, Class);
typedef NSMethodSignature * _Nullable (*MFInventorySignatureIMP)(id, SEL, SEL);
typedef uint32_t (*MFInventoryCountIMP)(id, SEL);
typedef id _Nullable (*MFInventoryIndexIMP)(id, SEL, uint32_t);
typedef BOOL (*MFInventoryBooleanIMP)(id, SEL);
typedef int64_t (*MFInventoryUnreadCountIMP)(id, SEL, id);

@interface MFWeChatSessionInventory ()
@property (nonatomic, assign) BOOL started;
@property (nonatomic, assign) BOOL invocationFinished;
@property (nonatomic, assign) NSUInteger inventoryAttemptGeneration;
@property (nonatomic, assign) BOOL abiMetadataEmitted;
@property (nonatomic, assign) BOOL capability190MetadataEmitted;
@property (nonatomic, strong, nullable) MFWeChatDisplayCapabilityRegistry *displayCapabilities;
@property (nonatomic, assign) BOOL activationSurfaceMetadataEmitted;
@property (nonatomic, assign) BOOL runtimeShapeMetadataEmitted;
@property (nonatomic, assign) BOOL eventRefreshScheduled;
@property (nonatomic, copy) NSString *pendingRefreshReason;
// B39: WeChat reported list events while SpringBoard hosted no WeChat Dock.
@property (nonatomic, assign) BOOL refreshDeferredUntilDockDemand;
- (void)runInventoryAttempt:(NSUInteger)attempt;
- (void)scheduleInventoryAttempt:(NSUInteger)attempt
                            delay:(NSTimeInterval)delay
                           reason:(NSString *)reason;
@end

@implementation MFWeChatSessionInventory

+ (instancetype)sharedProbe {
    static MFWeChatSessionInventory *probe;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        probe = [MFWeChatSessionInventory new];
    });
    return probe;
}

static BOOL MFInventoryHostMatches(void) {
    return MFQuickReplyCurrentProcessMatchesPlatform(
        MFQuickReplyPlatformWeChat);
}

// B24: UIKit's scene-create watchdog budgets WeChat's CPU until its first
// scene is active (device, 2026-10-12: WeChat killed at 7.54 s with this
// enumeration on the main thread). Before UIApplicationMain and while the
// process is Inactive it is still launching; Background (a launch without a
// scene) and Active are not.
static BOOL MFInventoryProcessStillLaunching(void) {
    UIApplication *application = UIApplication.sharedApplication;
    return application == nil ||
        application.applicationState == UIApplicationStateInactive;
}

// 2026-11-27: only a WeChat the user is looking at holds its list back for a
// Dock host. In the background it publishes as before 1.0.4-015, so
// SpringBoard's unread marks stay the App's own and the Dock opens current.
static BOOL MFInventoryApplicationInForeground(void) {
    UIApplication *application = UIApplication.sharedApplication;
    return application == nil ||
        application.applicationState != UIApplicationStateBackground;
}

static BOOL MFInventoryClassBelongsToFamily(Class runtimeClass,
                                             Class expectedClass) {
    if (runtimeClass == Nil || expectedClass == Nil) {
        return NO;
    }
    for (Class current = runtimeClass; current != Nil;
         current = class_getSuperclass(current)) {
        if (current == expectedClass) {
            return YES;
        }
    }
    return NO;
}

static NSString *MFInventoryClassChainSummary(id object) {
    Class runtimeClass = object == nil ? Nil : object_getClass(object);
    if (runtimeClass == Nil) {
        return @"none";
    }
    NSMutableArray<NSString *> *classNames = [NSMutableArray array];
    Class current = runtimeClass;
    for (NSUInteger depth = 0;
         current != Nil && depth < MFInventoryMaximumClassChainDepth;
         depth += 1, current = class_getSuperclass(current)) {
        NSString *className = NSStringFromClass(current);
        [classNames addObject:className.length > 0 ? className : @"unknown"];
    }
    if (current != Nil) {
        [classNames addObject:@"truncated"];
    }
    return [classNames componentsJoinedByString:@">"];
}

static NSString *MFInventoryClassName(id object) {
    Class runtimeClass = object == nil ? Nil : object_getClass(object);
    return runtimeClass == Nil ? @"none" :
        (NSStringFromClass(runtimeClass) ?: @"unknown");
}

static NSUInteger MFInventoryEmitActivationContainerSnapshot(
    UIWindow *window,
    NSUInteger windowIndex,
    BOOL *truncatedOut,
    NSUInteger *inspectedOut,
    UINavigationController **candidateOut
) {
    UIViewController *root = window.rootViewController;
    NSMutableArray<UIViewController *> *controllerQueue =
        [NSMutableArray array];
    NSMutableArray<NSNumber *> *depthQueue = [NSMutableArray array];
    NSMutableArray<NSString *> *routeQueue = [NSMutableArray array];
    NSHashTable<UIViewController *> *visited = [NSHashTable
        hashTableWithOptions:NSPointerFunctionsStrongMemory |
            NSPointerFunctionsObjectPointerPersonality];
    __block BOOL truncated = NO;
    void (^enqueueController)(UIViewController *, NSUInteger, NSString *) =
        ^(UIViewController *controller, NSUInteger depth, NSString *route) {
        if (controller == nil || [visited containsObject:controller]) {
            return;
        }
        if (depth > MFInventoryMaximumActivationControllerDepth ||
            controllerQueue.count >=
                MFInventoryMaximumActivationControllerCount) {
            truncated = YES;
            return;
        }
        [visited addObject:controller];
        [controllerQueue addObject:controller];
        [depthQueue addObject:@(depth)];
        [routeQueue addObject:route.length > 0 ? route : @"unknown"];
    };
    enqueueController(root, 0, @"root");

    Class listClass = NSClassFromString(@"NewMainFrameViewController");
    BOOL windowVisible = !window.hidden && window.alpha > 0.0 && root != nil;
    NSUInteger inspectedCount = 0;
    NSUInteger listRootCandidateCount = 0;
    UINavigationController *listRootCandidateNavigation = nil;
    for (NSUInteger cursor = 0; cursor < controllerQueue.count; cursor += 1) {
        UIViewController *controller = controllerQueue[cursor];
        NSUInteger depth = depthQueue[cursor].unsignedIntegerValue;
        NSString *route = routeQueue[cursor];
        inspectedCount += 1;

        UINavigationController *navigation =
            [controller isKindOfClass:UINavigationController.class] ?
                (UINavigationController *)controller : nil;
        UITabBarController *tab =
            [controller isKindOfClass:UITabBarController.class] ?
                (UITabBarController *)controller : nil;
        UIViewController *presented = controller.presentedViewController;
        UIViewController *selected = tab.selectedViewController;
        UIViewController *visible = navigation.visibleViewController;
        NSArray<UIViewController *> *children =
            controller.childViewControllers ?: @[];
        NSArray<UIViewController *> *stack =
            navigation.viewControllers ?: @[];
        UIViewController *first = stack.firstObject;
        UIViewController *top = navigation.topViewController;
        BOOL controllerViewInWindow = controller.isViewLoaded &&
            controller.viewIfLoaded.window == window;
        BOOL firstIsList = listClass != Nil && first != nil &&
            [first isKindOfClass:listClass];
        BOOL topIsList = listClass != Nil && top != nil &&
            [top isKindOfClass:listClass];
        BOOL listRootCandidate = windowVisible && controllerViewInWindow &&
            navigation != nil && stack.count == 1 && first == top &&
            firstIsList && topIsList;
        if (listRootCandidate) {
            listRootCandidateCount += 1;
            listRootCandidateNavigation = listRootCandidateCount == 1 ?
                navigation : nil;
        }
        MFVerboseLog(@"[MeiFlow] quick-reply-activation-context event=container-controller windowIndex=%lu nodeIndex=%lu depth=%lu route=%@ controllerClass=%@ controllerViewInWindow=%d navigation=%d tab=%d presentedClass=%@ selectedClass=%@ visibleClass=%@ childCount=%lu stackCount=%lu firstClass=%@ topClass=%@ firstEqualsTop=%d firstIsList=%d topIsList=%d listRootCandidate=%d maximumControllers=32 maximumDepth=8 main=1 observerOnly=1 publicUIKitContainmentOnly=1 privateInvocation=0 objectAddressLogged=0 identityLogged=0 contentCaptured=0 navigationMutated=0 managerMessageInvoked=0 dockInteractionMutated=0 rebindCompleteMutated=0",
              (unsigned long)windowIndex, (unsigned long)cursor,
              (unsigned long)depth, route,
              MFInventoryClassName(controller), controllerViewInWindow,
              navigation != nil, tab != nil, MFInventoryClassName(presented),
              MFInventoryClassName(selected), MFInventoryClassName(visible),
              (unsigned long)children.count, (unsigned long)stack.count,
              MFInventoryClassName(first), MFInventoryClassName(top),
              first != nil && first == top, firstIsList, topIsList,
              listRootCandidate);

        enqueueController(presented, depth + 1,
            [route stringByAppendingString:@".presented"]);
        enqueueController(selected, depth + 1,
            [route stringByAppendingString:@".selected"]);
        enqueueController(visible, depth + 1,
            [route stringByAppendingString:@".visible"]);
        [children enumerateObjectsUsingBlock:^(
            UIViewController *child,
            NSUInteger childIndex,
            __unused BOOL *stop
        ) {
            enqueueController(child, depth + 1,
                [route stringByAppendingFormat:@".child[%lu]",
                    (unsigned long)childIndex]);
        }];
    }
    MFVerboseLog(@"[MeiFlow] quick-reply-activation-context event=container-completed windowIndex=%lu inspectedControllerCount=%lu listRootCandidateCount=%lu maximumControllers=32 maximumDepth=8 truncated=%d main=1 observerOnly=1 publicUIKitContainmentOnly=1 privateInvocation=0 objectAddressLogged=0 identityLogged=0 contentCaptured=0 navigationMutated=0 managerMessageInvoked=0 dockInteractionMutated=0 rebindCompleteMutated=0",
          (unsigned long)windowIndex, (unsigned long)inspectedCount,
          (unsigned long)listRootCandidateCount, truncated);
    if (truncatedOut != NULL) {
        *truncatedOut = truncated;
    }
    if (inspectedOut != NULL) {
        *inspectedOut = inspectedCount;
    }
    if (candidateOut != NULL) {
        *candidateOut = listRootCandidateCount == 1 && !truncated ?
            listRootCandidateNavigation : nil;
    }
    return listRootCandidateCount;
}

static UINavigationController *
MFInventoryEmitActivationSurfaceSnapshot(void) {
    NSCAssert(NSThread.isMainThread,
              @"activation surface snapshot must run on main");
    UIApplication *application = UIApplication.sharedApplication;
    Class listClass = NSClassFromString(@"NewMainFrameViewController");
    NSUInteger connectedSceneCount = application.connectedScenes.count;
    NSUInteger windowSceneCount = 0;
    NSUInteger reportedWindowCount = 0;
    NSUInteger inspectedWindowCount = 0;
    NSUInteger visibleWindowCount = 0;
    NSUInteger listRootCandidateCount = 0;
    NSUInteger inspectedControllerCount = 0;
    UINavigationController *uniqueListNavigation = nil;
    BOOL controllerTraversalTruncated = NO;
    BOOL truncated = NO;
    for (UIScene *scene in application.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class]) {
            continue;
        }
        windowSceneCount += 1;
        UIWindowScene *windowScene = (UIWindowScene *)scene;
        reportedWindowCount += windowScene.windows.count;
        for (UIWindow *window in windowScene.windows) {
            if (inspectedWindowCount >=
                MFInventoryMaximumActivationWindowCount) {
                truncated = YES;
                break;
            }
            NSUInteger index = inspectedWindowCount;
            inspectedWindowCount += 1;
            UIViewController *root = window.rootViewController;
            UINavigationController *navigation =
                [root isKindOfClass:UINavigationController.class] ?
                    (UINavigationController *)root : root.navigationController;
            NSArray<UIViewController *> *stack =
                navigation.viewControllers ?: @[];
            UIViewController *first = stack.firstObject;
            UIViewController *top = navigation.topViewController;
            BOOL windowVisible = !window.hidden && window.alpha > 0.0 &&
                root != nil;
            BOOL navigationPresent = navigation != nil;
            BOOL rootEqualsNavigation = root != nil && root == navigation;
            BOOL firstIsList = listClass != Nil && first != nil &&
                [first isKindOfClass:listClass];
            BOOL topIsList = listClass != Nil && top != nil &&
                [top isKindOfClass:listClass];
            BOOL listRootCandidate = windowVisible && navigationPresent &&
                stack.count == 1 && first == top && firstIsList && topIsList;
            if (windowVisible) {
                visibleWindowCount += 1;
            }
            MFVerboseLog(@"[MeiFlow] quick-reply-activation-context event=surface-window index=%lu sceneActivationState=%ld windowKey=%d windowHidden=%d windowAlphaPositive=%d rootClass=%@ navigationPresent=%d navigationClass=%@ rootEqualsNavigation=%d stackCount=%lu firstClass=%@ topClass=%@ firstEqualsTop=%d firstIsList=%d topIsList=%d listRootCandidate=%d main=1 observerOnly=1 privateInvocation=0 objectAddressLogged=0 identityLogged=0 contentCaptured=0 navigationMutated=0 managerMessageInvoked=0 dockInteractionMutated=0 rebindCompleteMutated=0",
                  (unsigned long)index, (long)windowScene.activationState,
                  window.isKeyWindow, window.hidden, window.alpha > 0.0,
                  MFInventoryClassName(root), navigationPresent,
                  MFInventoryClassName(navigation), rootEqualsNavigation,
                  (unsigned long)stack.count, MFInventoryClassName(first),
                  MFInventoryClassName(top), first != nil && first == top,
                  firstIsList, topIsList, listRootCandidate);
            BOOL windowTraversalTruncated = NO;
            NSUInteger windowInspectedControllerCount = 0;
            UINavigationController *windowListNavigation = nil;
            NSUInteger windowCandidateCount =
                MFInventoryEmitActivationContainerSnapshot(
                    window,
                    index,
                    &windowTraversalTruncated,
                    &windowInspectedControllerCount,
                    &windowListNavigation);
            if (listRootCandidateCount == 0 && windowCandidateCount == 1) {
                uniqueListNavigation = windowListNavigation;
            } else if (windowCandidateCount > 0) {
                uniqueListNavigation = nil;
            }
            listRootCandidateCount += windowCandidateCount;
            inspectedControllerCount += windowInspectedControllerCount;
            controllerTraversalTruncated = controllerTraversalTruncated ||
                windowTraversalTruncated;
        }
        if (truncated) {
            break;
        }
    }
    MFVerboseLog(@"[MeiFlow] quick-reply-activation-context event=surface-completed applicationState=%ld connectedSceneCount=%lu windowSceneCount=%lu reportedWindowCount=%lu inspectedWindowCount=%lu visibleWindowCount=%lu inspectedControllerCount=%lu listRootCandidateCount=%lu maximumWindows=16 maximumControllersPerWindow=32 maximumDepth=8 windowTraversalTruncated=%d controllerTraversalTruncated=%d main=1 observerOnly=1 publicUIKitContainmentOnly=1 privateInvocation=0 objectAddressLogged=0 identityLogged=0 contentCaptured=0 navigationMutated=0 managerMessageInvoked=0 dockInteractionMutated=0 rebindCompleteMutated=0",
          (long)application.applicationState,
          (unsigned long)connectedSceneCount,
          (unsigned long)windowSceneCount,
          (unsigned long)reportedWindowCount,
          (unsigned long)inspectedWindowCount,
          (unsigned long)visibleWindowCount,
          (unsigned long)inspectedControllerCount,
          (unsigned long)listRootCandidateCount,
          truncated, controllerTraversalTruncated);
    return listRootCandidateCount == 1 && !truncated &&
        !controllerTraversalTruncated ? uniqueListNavigation : nil;
}

static NSString *MFInventoryMethodSignatureSummary(
    NSMethodSignature *signature
) {
    if (signature == nil) {
        return @"none";
    }
    NSMutableArray<NSString *> *argumentTypes = [NSMutableArray array];
    NSUInteger argumentCount = signature.numberOfArguments;
    for (NSUInteger index = 0; index < argumentCount; index += 1) {
        const char *type = [signature getArgumentTypeAtIndex:index];
        NSString *typeString = type == NULL ? @"unknown" :
            ([NSString stringWithUTF8String:type] ?: @"unknown");
        [argumentTypes addObject:typeString];
    }
    const char *returnType = signature.methodReturnType;
    NSString *returnTypeString = returnType == NULL ? @"unknown" :
        ([NSString stringWithUTF8String:returnType] ?: @"unknown");
    return [NSString stringWithFormat:@"return=%@;args=%lu;types=%@",
            returnTypeString, (unsigned long)argumentCount,
            [argumentTypes componentsJoinedByString:@","]];
}

static void MFInventoryEmitSessionInfoABIMetadata(Class runtimeClass) {
    Class expectedClass = NSClassFromString(@"MMSessionInfo");
    if (runtimeClass == Nil || expectedClass == Nil ||
        runtimeClass != expectedClass) {
        return;
    }

    unsigned int methodCount = 0;
    Method *methods = class_copyMethodList(runtimeClass, &methodCount);
    NSUInteger inspectedMethodCount = MIN(
        (NSUInteger)methodCount,
        MFInventoryMaximumSessionInfoMethodCount);
    NSMutableArray<NSDictionary<NSString *, id> *> *methodRows =
        [NSMutableArray arrayWithCapacity:inspectedMethodCount];
    for (NSUInteger index = 0; index < inspectedMethodCount; index += 1) {
        Method method = methods[index];
        SEL selector = method_getName(method);
        const char *types = method_getTypeEncoding(method);
        IMP implementation = method_getImplementation(method);
        NSString *image = @"unknown";
        uintptr_t offset = 0;
        BOOL locationKnown =
            MFPrivateABIImageLocation(implementation, &image, &offset);
        image = image ?: @"unknown";
        NSString *selectorName = selector == NULL ? @"unknown" :
            (NSStringFromSelector(selector) ?: @"unknown");
        NSString *typeString = types == NULL ? @"unknown" :
            ([NSString stringWithUTF8String:types] ?: @"unknown");
        [methodRows addObject:@{
            @"selector": selectorName,
            @"types": typeString,
            @"argumentCount": @(method_getNumberOfArguments(method)),
            @"image": image,
            @"offsetKnown": @(locationKnown),
            @"offset": @(offset)
        }];
    }
    free(methods);
    [methodRows sortUsingComparator:^NSComparisonResult(
        NSDictionary<NSString *, id> *left,
        NSDictionary<NSString *, id> *right
    ) {
        return [left[@"selector"] compare:right[@"selector"]];
    }];
    NSUInteger emittedMethodCount = methodRows.count;
    for (NSUInteger index = 0; index < emittedMethodCount; index += 1) {
        NSDictionary<NSString *, id> *row = methodRows[index];
        MFVerboseLog(@"[MeiFlow] quick-reply-session-info-abi event=method index=%lu selector=%@ types=%@ argumentCount=%@ owner=MMSessionInfo image=%@ offsetKnown=%@ offset=%@ metadataOnly=1 newSelectorInvocation=0 identityRead=0 contentCaptured=0",
              (unsigned long)index, row[@"selector"], row[@"types"],
              row[@"argumentCount"], row[@"image"],
              row[@"offsetKnown"], row[@"offset"]);
    }

    unsigned int propertyCount = 0;
    objc_property_t *properties =
        class_copyPropertyList(runtimeClass, &propertyCount);
    NSUInteger inspectedPropertyCount = MIN(
        (NSUInteger)propertyCount,
        MFInventoryMaximumSessionInfoPropertyCount);
    NSMutableArray<NSDictionary<NSString *, NSString *> *> *propertyRows =
        [NSMutableArray arrayWithCapacity:inspectedPropertyCount];
    for (NSUInteger index = 0; index < inspectedPropertyCount; index += 1) {
        const char *name = property_getName(properties[index]);
        const char *attributes = property_getAttributes(properties[index]);
        [propertyRows addObject:@{
            @"name": name == NULL ? @"unknown" :
                ([NSString stringWithUTF8String:name] ?: @"unknown"),
            @"attributes": attributes == NULL ? @"unknown" :
                ([NSString stringWithUTF8String:attributes] ?: @"unknown")
        }];
    }
    free(properties);
    [propertyRows sortUsingComparator:^NSComparisonResult(
        NSDictionary<NSString *, NSString *> *left,
        NSDictionary<NSString *, NSString *> *right
    ) {
        return [left[@"name"] compare:right[@"name"]];
    }];
    NSUInteger emittedPropertyCount = propertyRows.count;
    for (NSUInteger index = 0; index < emittedPropertyCount; index += 1) {
        NSDictionary<NSString *, NSString *> *row = propertyRows[index];
        MFVerboseLog(@"[MeiFlow] quick-reply-session-info-abi event=property index=%lu name=%@ attributes=%@ owner=MMSessionInfo metadataOnly=1 getterInvoked=0 identityRead=0 contentCaptured=0",
              (unsigned long)index, row[@"name"], row[@"attributes"]);
    }
    MFVerboseLog(@"[MeiFlow] quick-reply-session-info-abi event=completed class=MMSessionInfo directMethodCount=%u emittedMethodCount=%lu methodTruncated=%d directPropertyCount=%u emittedPropertyCount=%lu propertyTruncated=%d maximumMethods=64 maximumProperties=64 metadataOnly=1 newSelectorInvocation=0 ivarValueRead=0 identityRead=0 contentCaptured=0 snapshotPublished=0 navigationMutated=0",
          methodCount, (unsigned long)emittedMethodCount,
          (NSUInteger)methodCount > emittedMethodCount,
          propertyCount, (unsigned long)emittedPropertyCount,
          (NSUInteger)propertyCount > emittedPropertyCount);
}

static BOOL MFInventoryNameLooksLikeNicknameCandidate(NSString *name) {
    if (name.length == 0) {
        return NO;
    }
    return [[name lowercaseString] containsString:@"nick"];
}

static void MFInventoryEmitContactNicknameABIMetadata(Class runtimeClass) {
    Class contactClass = NSClassFromString(@"CContact");
    Class baseContactClass = NSClassFromString(@"CBaseContact");
    if (runtimeClass == Nil || contactClass == Nil ||
        baseContactClass == Nil || runtimeClass != contactClass ||
        !MFInventoryClassBelongsToFamily(runtimeClass, baseContactClass)) {
        return;
    }

    NSUInteger inspectedClassCount = 0;
    NSUInteger emittedCandidateCount = 0;
    for (Class current = runtimeClass;
         current != Nil &&
             inspectedClassCount < MFInventoryMaximumContactMetadataClassCount;
         current = class_getSuperclass(current)) {
        if (current != contactClass && current != baseContactClass) {
            break;
        }
        inspectedClassCount += 1;
        NSString *ownerName = NSStringFromClass(current) ?: @"unknown";

        unsigned int methodCount = 0;
        Method *methods = class_copyMethodList(current, &methodCount);
        NSUInteger inspectedMethodCount = MIN(
            (NSUInteger)methodCount,
            MFInventoryMaximumContactMethodScanCount);
        NSMutableArray<NSDictionary<NSString *, id> *> *methodRows =
            [NSMutableArray array];
        for (NSUInteger index = 0; index < inspectedMethodCount; index += 1) {
            Method method = methods[index];
            SEL selector = method_getName(method);
            NSString *selectorName = selector == NULL ? @"unknown" :
                (NSStringFromSelector(selector) ?: @"unknown");
            if (!MFInventoryNameLooksLikeNicknameCandidate(selectorName) ||
                methodRows.count >= MFInventoryMaximumNicknameCandidateCount) {
                continue;
            }
            const char *types = method_getTypeEncoding(method);
            IMP implementation = method_getImplementation(method);
            NSString *image = @"unknown";
            uintptr_t offset = 0;
            BOOL locationKnown =
                MFPrivateABIImageLocation(implementation, &image, &offset);
            image = image ?: @"unknown";
            [methodRows addObject:@{
                @"selector": selectorName,
                @"types": types == NULL ? @"unknown" :
                    ([NSString stringWithUTF8String:types] ?: @"unknown"),
                @"argumentCount": @(method_getNumberOfArguments(method)),
                @"image": image,
                @"offsetKnown": @(locationKnown),
                @"offset": @(offset)
            }];
        }
        free(methods);
        [methodRows sortUsingComparator:^NSComparisonResult(
            NSDictionary<NSString *, id> *left,
            NSDictionary<NSString *, id> *right
        ) {
            return [left[@"selector"] compare:right[@"selector"]];
        }];
        for (NSDictionary<NSString *, id> *row in methodRows) {
            if (emittedCandidateCount >=
                MFInventoryMaximumNicknameCandidateCount) {
                break;
            }
            MFVerboseLog(@"[MeiFlow] quick-reply-contact-nickname-abi event=method index=%lu selector=%@ types=%@ argumentCount=%@ owner=%@ image=%@ offsetKnown=%@ offset=%@ candidateBasis=runtime-name-contains-nick metadataOnly=1 getterInvoked=0 valueRead=0 valueLogged=0 aliasTargeted=0 contentCaptured=0",
                  (unsigned long)emittedCandidateCount,
                  row[@"selector"], row[@"types"], row[@"argumentCount"],
                  ownerName, row[@"image"], row[@"offsetKnown"],
                  row[@"offset"]);
            emittedCandidateCount += 1;
        }

        unsigned int propertyCount = 0;
        objc_property_t *properties =
            class_copyPropertyList(current, &propertyCount);
        NSUInteger inspectedPropertyCount = MIN(
            (NSUInteger)propertyCount,
            MFInventoryMaximumContactPropertyScanCount);
        NSMutableArray<NSDictionary<NSString *, NSString *> *> *propertyRows =
            [NSMutableArray array];
        for (NSUInteger index = 0;
             index < inspectedPropertyCount &&
                 propertyRows.count < MFInventoryMaximumNicknameCandidateCount;
             index += 1) {
            const char *name = property_getName(properties[index]);
            NSString *propertyName = name == NULL ? @"unknown" :
                ([NSString stringWithUTF8String:name] ?: @"unknown");
            if (!MFInventoryNameLooksLikeNicknameCandidate(propertyName)) {
                continue;
            }
            const char *attributes = property_getAttributes(properties[index]);
            [propertyRows addObject:@{
                @"name": propertyName,
                @"attributes": attributes == NULL ? @"unknown" :
                    ([NSString stringWithUTF8String:attributes] ?: @"unknown")
            }];
        }
        free(properties);
        [propertyRows sortUsingComparator:^NSComparisonResult(
            NSDictionary<NSString *, NSString *> *left,
            NSDictionary<NSString *, NSString *> *right
        ) {
            return [left[@"name"] compare:right[@"name"]];
        }];
        for (NSDictionary<NSString *, NSString *> *row in propertyRows) {
            if (emittedCandidateCount >=
                MFInventoryMaximumNicknameCandidateCount) {
                break;
            }
            MFVerboseLog(@"[MeiFlow] quick-reply-contact-nickname-abi event=property index=%lu name=%@ attributes=%@ owner=%@ candidateBasis=runtime-name-contains-nick metadataOnly=1 getterInvoked=0 valueRead=0 valueLogged=0 aliasTargeted=0 contentCaptured=0",
                  (unsigned long)emittedCandidateCount, row[@"name"],
                  row[@"attributes"], ownerName);
            emittedCandidateCount += 1;
        }
        MFVerboseLog(@"[MeiFlow] quick-reply-contact-nickname-abi event=class-completed owner=%@ directMethodCount=%u inspectedMethodCount=%lu methodScanTruncated=%d directPropertyCount=%u inspectedPropertyCount=%lu propertyScanTruncated=%d candidateCount=%lu maximumMethodScan=1024 maximumPropertyScan=256 maximumCandidates=32 metadataOnly=1 getterInvoked=0 valueRead=0 valueLogged=0 aliasTargeted=0 contentCaptured=0",
              ownerName, methodCount, (unsigned long)inspectedMethodCount,
              (NSUInteger)methodCount > inspectedMethodCount,
              propertyCount, (unsigned long)inspectedPropertyCount,
              (NSUInteger)propertyCount > inspectedPropertyCount,
              (unsigned long)emittedCandidateCount);
    }
    MFVerboseLog(@"[MeiFlow] quick-reply-contact-nickname-abi event=completed exactContactClass=1 baseContactInChain=1 inspectedClassCount=%lu candidateCount=%lu maximumClasses=2 maximumCandidates=32 metadataOnly=1 newSelectorInvocation=0 ivarValueRead=0 nicknameValueRead=0 usernameValueRead=0 aliasTargeted=0 contentCaptured=0 snapshotPublished=0 navigationMutated=0",
          (unsigned long)inspectedClassCount,
          (unsigned long)emittedCandidateCount);
}

static BOOL MFInventoryMethodSignatureMatches(
    NSMethodSignature *signature,
    const char *returnType,
    NSUInteger argumentCount,
    const char * const *argumentTypes
) {
    if (signature == nil || returnType == NULL || argumentTypes == NULL ||
        signature.methodReturnType == NULL ||
        strcmp(signature.methodReturnType, returnType) != 0 ||
        signature.numberOfArguments != argumentCount) {
        return NO;
    }
    for (NSUInteger index = 0; index < argumentCount; index += 1) {
        const char *actualType =
            [signature getArgumentTypeAtIndex:index];
        if (actualType == NULL || argumentTypes[index] == NULL ||
            strcmp(actualType, argumentTypes[index]) != 0) {
            return NO;
        }
    }
    return YES;
}

static NSDictionary<NSString *, id> *MFInventoryABI189ClassSnapshot(
    NSString *className
) {
    Class runtimeClass = NSClassFromString(className);
    NSMutableArray<NSString *> *chain = [NSMutableArray array];
    Class current = runtimeClass;
    for (NSUInteger depth = 0;
         current != Nil && depth < MFInventoryMaximumClassChainDepth;
         depth += 1, current = class_getSuperclass(current)) {
        NSString *name = NSStringFromClass(current);
        [chain addObject:name.length > 0 ? name : @"unknown"];
    }
    return @{
        @"class": className ?: @"",
        @"classAvailable": @(runtimeClass != Nil),
        @"chain": chain.count > 0 ?
            [chain componentsJoinedByString:@">"] : @"none",
        @"chainDepth": @(chain.count),
        @"chainTruncated": @(current != Nil)
    };
}

static void MFInventoryEmitABI189ClassSnapshot(NSString *className) {
    NSDictionary<NSString *, id> *snapshot =
        MFInventoryABI189ClassSnapshot(className);
    NSLog(@"[MeiFlow] abi-189 event=class-chain platform=wechat class=%@ classAvailable=%d chain=%@ chainDepth=%lu chainTruncated=%d maximumClassChainDepth=%lu metadataOnly=1 privateInvocation=0 receiverRead=0 getterInvoked=0 impCalled=0 kvcRead=0 objectValueRead=0 ivarValueRead=0 objectAddressLogged=0 identityRead=0 identityLogged=0 nicknameValueRead=0 nicknameLogged=0 avatarValueRead=0 avatarLogged=0 eligibilityValueRead=0 eligibilityLogged=0 kindValueRead=0 kindLogged=0 contentCaptured=0 snapshotPublished=0 navigationMutated=0 storeMutated=0 dockInteractionMutated=0 transportMutated=0 retryChanged=0",
          snapshot[@"class"], [snapshot[@"classAvailable"] boolValue],
          snapshot[@"chain"],
          (unsigned long)[snapshot[@"chainDepth"] unsignedIntegerValue],
          [snapshot[@"chainTruncated"] boolValue],
          (unsigned long)MFInventoryMaximumClassChainDepth);
}

static void MFInventoryEmitABI189Contract(
    NSString *className,
    NSString *selectorName,
    BOOL classMethod,
    NSString *expectedOwnerName,
    NSString *expectedTypes,
    NSUInteger expectedArgumentCount,
    NSString *expectedImageName,
    NSNumber *expectedOffset,
    BOOL inheritedCContactLookup
) {
    NSDictionary<NSString *, id> *snapshot = MFABIContractMetadataSnapshot(
        className, selectorName, classMethod, expectedOwnerName,
        expectedTypes, expectedArgumentCount, expectedImageName,
        expectedOffset);
    BOOL directCContactOverride = inheritedCContactLookup &&
        [snapshot[@"directOwner"] isEqualToString:@"CContact"];
    NSLog(@"[MeiFlow] abi-189 event=contract platform=wechat class=%@ selector=%@ classMethod=%d expectedOwner=%@ expectedTypes=%@ expectedArguments=%lu expectedImage=%@ expectedOffsetRequired=%d expectedOffset=0x%llx inheritedCContactLookup=%d directCContactOverride=%d classAvailable=%d methodAvailable=%d directOwner=%@ ownerMatches=%d types=%@ typesMatch=%d arguments=%lu argumentsMatch=%d image=%@ imageMatches=%d offsetKnown=%d offset=0x%llx offsetRequired=%d offsetMatches=%d contract=%d metadataOnly=1 privateInvocation=0 receiverRead=0 getterInvoked=0 impCalled=0 kvcRead=0 objectValueRead=0 ivarValueRead=0 objectAddressLogged=0 identityRead=0 identityLogged=0 nicknameValueRead=0 nicknameLogged=0 avatarValueRead=0 avatarLogged=0 eligibilityValueRead=0 eligibilityLogged=0 kindValueRead=0 kindLogged=0 contentCaptured=0 snapshotPublished=0 navigationMutated=0 storeMutated=0 dockInteractionMutated=0 transportMutated=0 retryChanged=0",
          snapshot[@"class"], snapshot[@"selector"],
          [snapshot[@"classMethod"] boolValue], expectedOwnerName,
          expectedTypes, (unsigned long)expectedArgumentCount,
          expectedImageName, expectedOffset != nil,
          expectedOffset.unsignedLongLongValue, inheritedCContactLookup,
          directCContactOverride, [snapshot[@"classAvailable"] boolValue],
          [snapshot[@"methodAvailable"] boolValue], snapshot[@"directOwner"],
          [snapshot[@"ownerMatches"] boolValue], snapshot[@"types"],
          [snapshot[@"typesMatch"] boolValue],
          (unsigned long)[snapshot[@"arguments"] unsignedIntegerValue],
          [snapshot[@"argumentsMatch"] boolValue], snapshot[@"image"],
          [snapshot[@"imageMatches"] boolValue],
          [snapshot[@"offsetKnown"] boolValue],
          [snapshot[@"offset"] unsignedLongLongValue],
          [snapshot[@"offsetRequired"] boolValue],
          [snapshot[@"offsetMatches"] boolValue],
          [snapshot[@"contract"] boolValue]);
}

static void MFInventoryEmitABI189Metadata(void) {
    NSArray<NSString *> *classNames = @[
        @"MMServiceCenter", @"MMContext", @"MMServiceWrapper",
        @"MMNewSessionMgr", @"MMSessionInfo", @"CContact", @"CBaseContact"
    ];
    for (NSString *className in classNames) {
        MFInventoryEmitABI189ClassSnapshot(className);
    }

    MFInventoryEmitABI189Contract(
        @"MMServiceCenter", @"defaultCenter", YES, @"MMServiceCenter", @"@@:", 2, @"GMLite-90786a3f84f28c65-MiYou.dylib", @(MFInventoryDefaultCenterOffset), NO);
    MFInventoryEmitABI189Contract(
        @"MMContext", @"getService:", NO, @"MMContext", @"@24@0:8#16", 3, @"WeChat", @(MFInventoryContextGetServiceOffset), NO);
    MFInventoryEmitABI189Contract(
        @"MMServiceWrapper", @"methodSignatureForSelector:", NO, @"MMServiceWrapper", @"@24@0:8:16", 3, @"WeChat", @(MFInventoryWrapperMethodSignatureOffset), NO);
    MFInventoryEmitABI189Contract(
        @"MMNewSessionMgr", @"GetSessionCount", NO, @"MMNewSessionMgr", @"I16@0:8", 2, @"WeChat", @(MFInventoryGetSessionCountOffset), NO);
    MFInventoryEmitABI189Contract(
        @"MMNewSessionMgr", @"GetSessionAtIndex:", NO, @"MMNewSessionMgr", @"@20@0:8I16", 3, @"WeChat", @(MFInventoryGetSessionAtIndexOffset), NO);
    MFInventoryEmitABI189Contract(
        @"MMNewSessionMgr", @"GetSessionByUserName:", NO, @"MMNewSessionMgr", @"@24@0:8@16", 3, @"WeChat", @(MFInventoryGetSessionByUsernameOffset), NO);
    MFInventoryEmitABI189Contract(
        @"MMSessionInfo", @"m_contact", NO, @"MMSessionInfo", @"@16@0:8", 2, @"WeChat", @(MFInventorySessionInfoContactOffset), NO);
    MFInventoryEmitABI189Contract(
        @"MMSessionInfo", @"m_nsUserName", NO, @"MMSessionInfo", @"@16@0:8", 2, @"WeChat", @(MFInventorySessionInfoUsernameOffset), NO);
    MFInventoryEmitABI189Contract(
        @"MMSessionInfo", @"isChatSession", NO, @"MMSessionInfo", @"B16@0:8", 2, @"WeChat", @(MFInventorySessionInfoIsChatSessionOffset), NO);
    MFInventoryEmitABI189Contract(
        @"MMSessionInfo", @"isHidden", NO, @"MMSessionInfo", @"B16@0:8", 2, @"WeChat", @(MFInventorySessionInfoIsHiddenOffset), NO);
    MFInventoryEmitABI189Contract(
        @"MMSessionInfo", @"isInChatBox", NO, @"MMSessionInfo", @"B16@0:8", 2, @"WeChat", @(MFInventorySessionInfoIsInChatBoxOffset), NO);

    MFInventoryEmitABI189Contract(
        @"CContact", @"m_nsUsrName", NO, @"CBaseContact", @"@16@0:8", 2, @"WeChat", @(0x00cadd10), YES);
    MFInventoryEmitABI189Contract(
        @"CContact", @"m_nsNickName", NO, @"CBaseContact", @"@16@0:8", 2, @"WeChat", @(0x00caa130), YES);
    MFInventoryEmitABI189Contract(
        @"CContact", @"getContactHeadImage", NO, @"CBaseContact", @"@16@0:8", 2, @"WeChat", @(0x00cacfd0), YES);
    MFInventoryEmitABI189Contract(
        @"CContact", @"isBrandContact", NO, @"CContact", @"B16@0:8", 2, @"WeChat", @(0x00cb5284), NO);
    MFInventoryEmitABI189Contract(
        @"CContact", @"isChatroom", NO, @"CBaseContact", @"B16@0:8", 2, @"WeChat", nil, YES);
    MFInventoryEmitABI189Contract(
        @"CContact", @"isOpenIMChatroom", NO, @"CBaseContact", @"B16@0:8", 2, @"WeChat", nil, YES);
    MFInventoryEmitABI189Contract(
        @"MMKernelUtil", @"IsOpenIMChatRoom:", YES, @"MMKernelUtil", @"B24@0:8@16", 3, @"WeChat", nil, NO);
}

static void MFInventoryEmitCapability190Contract(
    NSString *className,
    NSString *selectorName,
    BOOL classMethod,
    NSString *expectedOwnerName,
    NSString *expectedTypes,
    NSUInteger expectedArgumentCount,
    NSString *expectedImageName,
    MFABICapabilityImagePolicy imagePolicy,
    NSNumber *diagnosticExpectedOffset
) {
    NSDictionary<NSString *, id> *capability = MFABICapabilityResolve(
        className, selectorName, classMethod, expectedOwnerName,
        expectedTypes, expectedArgumentCount, expectedImageName, imagePolicy,
        diagnosticExpectedOffset, NULL);
    NSLog(@"[MeiFlow] abi-capability-190 event=shadow platform=wechat surface=inventory class=%@ selector=%@ classMethod=%@ expectedOwner=%@ directOwner=%@ ownerNameMatches=%@ ownerIdentityMatches=%@ expectedTypes=%@ types=%@ typesMatch=%@ expectedArguments=%@ arguments=%@ argumentsMatch=%@ expectedImage=%@ image=%@ imagePolicy=%@ imageResolved=%@ imageMatches=%@ directImplementationPresent=%@ dispatchImplementationPresent=%@ directDispatchMatches=%@ diagnosticExpectedOffsetPresent=%@ diagnosticExpectedOffset=%@ offsetKnown=%@ offset=%@ offsetMatches=%@ offsetDiagnosticOnly=1 admitted=%@ reason=%@ metadataOnly=1 privateInvocation=0 receiverRead=0 getterInvoked=0 impCalled=0 resultConsumedByProduction=0 behaviorMutated=0 snapshotPublished=0 activationMutated=0 navigationMutated=0 storeMutated=0 dockInteractionMutated=0 transportMutated=0",
          capability[@"class"], capability[@"selector"],
          capability[@"classMethod"], capability[@"expectedOwner"],
          capability[@"directOwner"], capability[@"ownerNameMatches"],
          capability[@"ownerIdentityMatches"], capability[@"expectedTypes"],
          capability[@"types"], capability[@"typesMatch"],
          capability[@"expectedArguments"], capability[@"arguments"],
          capability[@"argumentsMatch"], capability[@"expectedImage"],
          capability[@"image"], capability[@"imagePolicy"],
          capability[@"imageResolved"], capability[@"imageMatches"],
          capability[@"directImplementationPresent"],
          capability[@"dispatchImplementationPresent"],
          capability[@"directDispatchMatches"],
          capability[@"diagnosticExpectedOffsetPresent"],
          capability[@"diagnosticExpectedOffset"], capability[@"offsetKnown"],
          capability[@"offset"], capability[@"offsetMatches"],
          capability[@"admitted"], capability[@"reason"]);
}

static void MFInventoryEmitCapability190Metadata(void) {
    MFInventoryEmitCapability190Contract(
        @"MMServiceCenter", @"defaultCenter", YES, @"MMServiceCenter", @"@@:", 2, @"GMLite-<16hex>-MiYou.dylib", MFABICapabilityImagePolicyWeChatMiYou, @(MFInventoryDefaultCenterOffset));
    MFInventoryEmitCapability190Contract(
        @"MMContext", @"getService:", NO, @"MMContext", @"@24@0:8#16", 3, @"WeChat", MFABICapabilityImagePolicyExact, @(MFInventoryContextGetServiceOffset));
    MFInventoryEmitCapability190Contract(
        @"MMServiceWrapper", @"methodSignatureForSelector:", NO, @"MMServiceWrapper", @"@24@0:8:16", 3, @"WeChat", MFABICapabilityImagePolicyExact, @(MFInventoryWrapperMethodSignatureOffset));
    MFInventoryEmitCapability190Contract(
        @"MMNewSessionMgr", @"GetSessionCount", NO, @"MMNewSessionMgr", @"I16@0:8", 2, @"WeChat", MFABICapabilityImagePolicyExact, @(MFInventoryGetSessionCountOffset));
    MFInventoryEmitCapability190Contract(
        @"MMNewSessionMgr", @"GetSessionAtIndex:", NO, @"MMNewSessionMgr", @"@20@0:8I16", 3, @"WeChat", MFABICapabilityImagePolicyExact, @(MFInventoryGetSessionAtIndexOffset));
    MFInventoryEmitCapability190Contract(
        @"MMNewSessionMgr", @"GetSessionByUserName:", NO, @"MMNewSessionMgr", @"@24@0:8@16", 3, @"WeChat", MFABICapabilityImagePolicyExact, @(MFInventoryGetSessionByUsernameOffset));
    MFInventoryEmitCapability190Contract(
        @"MMSessionInfo", @"m_contact", NO, @"MMSessionInfo", @"@16@0:8", 2, @"WeChat", MFABICapabilityImagePolicyExact, @(MFInventorySessionInfoContactOffset));
    MFInventoryEmitCapability190Contract(
        @"MMSessionInfo", @"m_nsUserName", NO, @"MMSessionInfo", @"@16@0:8", 2, @"WeChat", MFABICapabilityImagePolicyExact, @(MFInventorySessionInfoUsernameOffset));
    MFInventoryEmitCapability190Contract(
        @"MMSessionInfo", @"isChatSession", NO, @"MMSessionInfo", @"B16@0:8", 2, @"WeChat", MFABICapabilityImagePolicyExact, @(MFInventorySessionInfoIsChatSessionOffset));
    MFInventoryEmitCapability190Contract(
        @"MMSessionInfo", @"isHidden", NO, @"MMSessionInfo", @"B16@0:8", 2, @"WeChat", MFABICapabilityImagePolicyExact, @(MFInventorySessionInfoIsHiddenOffset));
    MFInventoryEmitCapability190Contract(
        @"MMSessionInfo", @"isInChatBox", NO, @"MMSessionInfo", @"B16@0:8", 2, @"WeChat", MFABICapabilityImagePolicyExact, @(MFInventorySessionInfoIsInChatBoxOffset));
    MFInventoryEmitCapability190Contract(
        @"CContact", @"m_nsUsrName", NO, @"CBaseContact", @"@16@0:8", 2, @"WeChat", MFABICapabilityImagePolicyExact, @(0x00cadd10));
    MFInventoryEmitCapability190Contract(
        @"CContact", @"m_nsNickName", NO, @"CContact", @"@16@0:8", 2, @"GMLite-<16hex>-MiYou.dylib", MFABICapabilityImagePolicyWeChatMiYou, @(0x00caa130));
    MFInventoryEmitCapability190Contract(
        @"CContact", @"getContactHeadImage", NO, @"CBaseContact", @"@16@0:8", 2, @"WeChat", MFABICapabilityImagePolicyExact, @(0x00cacfd0));
    MFInventoryEmitCapability190Contract(
        @"CContact", @"isBrandContact", NO, @"CContact", @"B16@0:8", 2, @"WeChat", MFABICapabilityImagePolicyExact, @(0x00cb5284));
    MFInventoryEmitCapability190Contract(
        @"CContact", @"isChatroom", NO, @"CBaseContact", @"B16@0:8", 2, @"WeChat", MFABICapabilityImagePolicyExact, nil);
    MFInventoryEmitCapability190Contract(
        @"CContact", @"isOpenIMChatroom", NO, @"CBaseContact", @"B16@0:8", 2, @"WeChat", MFABICapabilityImagePolicyExact, nil);
    MFInventoryEmitCapability190Contract(
        @"MMKernelUtil", @"IsOpenIMChatRoom:", YES, @"MMKernelUtil", @"B24@0:8@16", 3, @"WeChat", MFABICapabilityImagePolicyExact, nil);
}

- (void)runInventoryAttempt:(NSUInteger)attempt {
    NSParameterAssert(NSThread.isMainThread);
    if (self.invocationFinished || !MFInventoryHostMatches()) {
        return;
    }

    UINavigationController *activationNavigationController = nil;
    BOOL activationSurfaceSampled = NO;
    if (!self.activationSurfaceMetadataEmitted) {
        self.activationSurfaceMetadataEmitted = YES;
        activationSurfaceSampled = YES;
        activationNavigationController =
            MFInventoryEmitActivationSurfaceSnapshot();
    }

    Class contextClass = NSClassFromString(@"MMContext");
    Class serviceWrapperClass = NSClassFromString(@"MMServiceWrapper");
    Class sessionManagerClass = NSClassFromString(@"MMNewSessionMgr");
    Class logicManagerClass = NSClassFromString(@"MMMsgLogicManager");
    Class sessionInfoClass = NSClassFromString(@"MMSessionInfo");
    SEL getServiceSelector = NSSelectorFromString(@"getService:");
    SEL countSelector = NSSelectorFromString(@"GetSessionCount");
    SEL indexSelector = NSSelectorFromString(@"GetSessionAtIndex:");
    SEL lookupSelector = NSSelectorFromString(@"GetSessionByUserName:");
    SEL unreadCountSelector =
        NSSelectorFromString(@"getUnreadCountInSession:");
    SEL sessionInfoContactSelector = NSSelectorFromString(@"m_contact");
    SEL sessionInfoUsernameSelector = NSSelectorFromString(@"m_nsUserName");
    SEL sessionInfoIsChatSessionSelector =
        NSSelectorFromString(@"isChatSession");
    SEL sessionInfoIsHiddenSelector = NSSelectorFromString(@"isHidden");
    SEL sessionInfoIsInChatBoxSelector =
        NSSelectorFromString(@"isInChatBox");
    SEL sessionInfoIsInBrandServiceBoxSelector =
        NSSelectorFromString(@"isInBrandServiceBox");
    SEL methodSignatureSelector =
        NSSelectorFromString(@"methodSignatureForSelector:");
    SEL sourcePushSelector = NSSelectorFromString(
        @"PushOtherBaseMsgControllerByContact:navigationController:animated:");
    MFWeChatDisplayCapabilityRegistry *displayCapabilities =
        self.displayCapabilities;
    BOOL capabilityCacheHit = displayCapabilities != nil;
    if (displayCapabilities == nil) {
        displayCapabilities =
            [MFWeChatDisplayCapabilityRegistry resolveCurrentRuntime];
        if (displayCapabilities.inventoryReady &&
            displayCapabilities.avatarReady) {
            self.displayCapabilities = displayCapabilities;
        }
    }
    IMP defaultCenterImplementation = [displayCapabilities
        implementationForCapability:MFWeChatDisplayCapabilityDefaultCenter];
    IMP getServiceImplementation = [displayCapabilities
        implementationForCapability:
            MFWeChatDisplayCapabilityContextGetService];
    IMP methodSignatureImplementation = [displayCapabilities
        implementationForCapability:
            MFWeChatDisplayCapabilityWrapperMethodSignature];
    IMP countImplementation = [displayCapabilities
        implementationForCapability:MFWeChatDisplayCapabilitySessionCount];
    IMP indexImplementation = [displayCapabilities
        implementationForCapability:MFWeChatDisplayCapabilitySessionAtIndex];
    IMP sessionInfoContactImplementation = [displayCapabilities
        implementationForCapability:
            MFWeChatDisplayCapabilitySessionInfoContact];
    IMP sessionInfoUsernameImplementation = [displayCapabilities
        implementationForCapability:
            MFWeChatDisplayCapabilitySessionInfoUsername];
    IMP sessionInfoIsChatSessionImplementation = [displayCapabilities
        implementationForCapability:
            MFWeChatDisplayCapabilityIsChatSession];
    IMP sessionInfoIsHiddenImplementation = [displayCapabilities
        implementationForCapability:MFWeChatDisplayCapabilityIsHidden];
    IMP sessionInfoIsInChatBoxImplementation = [displayCapabilities
        implementationForCapability:MFWeChatDisplayCapabilityIsInChatBox];
    IMP sessionInfoIsInBrandServiceBoxImplementation = [displayCapabilities
        implementationForCapability:
            MFWeChatDisplayCapabilityIsInBrandServiceBox];
    BOOL defaultCenterContract = defaultCenterImplementation != NULL;
    BOOL getServiceContract = getServiceImplementation != NULL;
    BOOL methodSignatureContract = methodSignatureImplementation != NULL;
    BOOL countContract = countImplementation != NULL;
    BOOL indexContract = indexImplementation != NULL;
    BOOL lookupContract = [displayCapabilities implementationForCapability:
        MFWeChatDisplayCapabilitySessionByUsername] != NULL;
    BOOL sessionInfoContactContract =
        sessionInfoContactImplementation != NULL;
    BOOL sessionInfoUsernameContract =
        sessionInfoUsernameImplementation != NULL;
    BOOL sessionInfoIsChatSessionContract =
        sessionInfoIsChatSessionImplementation != NULL;
    BOOL sessionInfoIsHiddenContract =
        sessionInfoIsHiddenImplementation != NULL;
    BOOL sessionInfoIsInChatBoxContract =
        sessionInfoIsInChatBoxImplementation != NULL;
    MFWeChatContextProviderResult *contextProvider = nil;
    if (displayCapabilities.inventoryReady) {
        contextProvider = MFWeChatResolveContextProvider(displayCapabilities);
    }
    BOOL contextProviderReady = contextProvider.ready;
    BOOL allContracts = displayCapabilities.inventoryReady &&
        contextProviderReady;
    if (!self.abiMetadataEmitted) {
        self.abiMetadataEmitted = YES;
        MFInventoryEmitABI189Metadata();
    }
    if (!self.capability190MetadataEmitted) {
        self.capability190MetadataEmitted = YES;
        MFInventoryEmitCapability190Metadata();
    }
    if (!allContracts) {
        [[MFWeChatLiveDisplayProducer sharedProducer] invalidateInventory];
        NSLog(@"[MeiFlow] quick-reply-session-inventory event=contract-rejected defaultCenter=%d contextProviderReady=%d contextProviderRoute=%@ contextProviderReason=%@ getService=%d methodSignature=%d count=%d index=%d lookup=%d contact=%d username=%d isChatSession=%d isHidden=%d isInChatBox=%d sessionCountSafetyLimit=%u main=1 privateInvocation=0 objectClassRead=0 identityRead=0 contentCaptured=0",
              defaultCenterContract, contextProviderReady,
              contextProvider.route ?: @"none",
              contextProvider.reason ?: @"unavailable",
              getServiceContract, methodSignatureContract, countContract,
              indexContract,
              lookupContract,
              sessionInfoContactContract, sessionInfoUsernameContract,
              sessionInfoIsChatSessionContract, sessionInfoIsHiddenContract,
              sessionInfoIsInChatBoxContract,
              MFQuickReplySessionCountSafetyLimit);
        [self scheduleInventoryAttempt:attempt + 1
                                 delay:MFInventoryRetryDelay
                                reason:@"private-contract-not-ready"];
        return;
    }

    id context = nil;
    id sessionManager = nil;
    id logicManagerService = nil;
    BOOL contextProviderReturned = NO;
    BOOL contextExactClass = NO;
    BOOL getServiceReturned = NO;
    BOOL serviceWrapperExactClass = NO;
    BOOL countSignatureReturned = NO;
    BOOL indexSignatureReturned = NO;
    BOOL lookupSignatureReturned = NO;
    BOOL unreadCountSignatureReturned = NO;
    BOOL countSignatureMatches = NO;
    BOOL indexSignatureMatches = NO;
    BOOL lookupSignatureMatches = NO;
    BOOL unreadCountSignatureMatches = NO;
    BOOL sessionManagerExactClass = NO;
    BOOL sessionManagerClassFamily = NO;
    BOOL logicManagerClassAvailable = logicManagerClass != Nil;
    BOOL logicManagerServiceReturned = NO;
    BOOL logicManagerServiceWrapperExactClass = NO;
    BOOL logicManagerExactClass = NO;
    BOOL logicManagerClassFamily = NO;
    BOOL logicManagerSameObjectAsSessionManager = NO;
    BOOL logicSourcePushSignatureReturned = NO;
    BOOL logicSourcePushSignatureMatches = NO;
    NSUInteger logicManagerExceptionCount = 0;
    BOOL countReturned = NO;
    uint32_t reportedCount = 0;
    NSUInteger enumeratedCount = 0;
    NSUInteger visiblePrimarySessionCount = 0;
    NSUInteger chatSessionCount = 0;
    NSUInteger hiddenSessionCount = 0;
    NSUInteger nonChatSessionCount = 0;
    NSUInteger inChatBoxCount = 0;
    NSUInteger inBrandServiceBoxCount = 0;
    NSUInteger visibilityContractFailureCount = 0;
    NSUInteger nilCount = 0;
    NSUInteger exactContactCount = 0;
    NSUInteger otherClassCount = 0;
    NSUInteger exactSessionInfoCount = 0;
    NSUInteger sessionInfoContactReturnedCount = 0;
    NSUInteger sessionInfoContactNilCount = 0;
    NSUInteger sessionInfoContactExactClassCount = 0;
    NSUInteger sessionInfoContactOtherClassCount = 0;
    NSUInteger sessionInfoUsernameAttemptedCount = 0;
    NSUInteger sessionInfoUsernameNilCount = 0;
    NSUInteger sessionInfoUsernameStringCount = 0;
    NSUInteger sessionInfoUsernameNonStringCount = 0;
    NSUInteger sessionInfoUsernameEmptyCount = 0;
    NSUInteger sessionInfoUsernameLength1To16Count = 0;
    NSUInteger sessionInfoUsernameLength17To32Count = 0;
    NSUInteger sessionInfoUsernameLength33To64Count = 0;
    NSUInteger sessionInfoUsernameLength65To128Count = 0;
    NSUInteger sessionInfoUsernameLength129OrMoreCount = 0;
    NSUInteger unreadInvocationAttemptCount = 0;
    NSUInteger unreadValueReadCount = 0;
    NSUInteger unreadPositiveCount = 0;
    NSUInteger unreadNegativeValueCount = 0;
    NSUInteger unreadExceptionCount = 0;
    NSUInteger exceptionCount = 0;
    Class observedSessionInfoClass = Nil;
    Class observedExactContactClass = Nil;
    NSMutableSet<NSString *> *returnedClasses = [NSMutableSet set];
    NSMutableSet<NSString *> *sessionInfoContactClasses =
        [NSMutableSet set];
    NSMutableArray<NSDictionary<NSString *, id> *> *rebindCandidates =
        [NSMutableArray arrayWithCapacity:(NSUInteger)reportedCount];

    context = contextProvider.context;
    contextProviderReturned = context != nil;
    contextExactClass = context != nil &&
        object_getClass(context) == contextClass;
    NSString *contextClassChain = MFInventoryClassChainSummary(context);
    if (contextExactClass) {
        @try {
            sessionManager = ((MFInventoryServiceIMP)(void *)
                getServiceImplementation)(context,
                                           getServiceSelector,
                                           sessionManagerClass);
            getServiceReturned = sessionManager != nil;
            serviceWrapperExactClass = sessionManager != nil &&
                object_getClass(sessionManager) == serviceWrapperClass;
            sessionManagerExactClass = sessionManager != nil &&
                object_getClass(sessionManager) == sessionManagerClass;
            sessionManagerClassFamily = sessionManager != nil &&
                MFInventoryClassBelongsToFamily(
                    object_getClass(sessionManager), sessionManagerClass);
        } @catch (__unused NSException *exception) {
            exceptionCount += 1;
        }
        if (logicManagerClassAvailable) {
            @try {
                logicManagerService = ((MFInventoryServiceIMP)(void *)
                    getServiceImplementation)(context,
                                               getServiceSelector,
                                               logicManagerClass);
                logicManagerServiceReturned = logicManagerService != nil;
                logicManagerServiceWrapperExactClass =
                    logicManagerService != nil &&
                    object_getClass(logicManagerService) == serviceWrapperClass;
                logicManagerExactClass = logicManagerService != nil &&
                    object_getClass(logicManagerService) == logicManagerClass;
                logicManagerClassFamily = logicManagerService != nil &&
                    MFInventoryClassBelongsToFamily(
                        object_getClass(logicManagerService),
                        logicManagerClass);
                logicManagerSameObjectAsSessionManager =
                    logicManagerService != nil &&
                    logicManagerService == sessionManager;
            } @catch (__unused NSException *exception) {
                logicManagerExceptionCount += 1;
            }
        }
    }
    NSString *sessionManagerClassChain =
        MFInventoryClassChainSummary(sessionManager);
    NSString *countSignatureSummary = @"none";
    NSString *indexSignatureSummary = @"none";
    NSString *lookupSignatureSummary = @"none";
    NSString *unreadCountSignatureSummary = @"none";
    if (serviceWrapperExactClass) {
        @try {
            NSMethodSignature *countSignature =
                ((MFInventorySignatureIMP)(void *)
                    methodSignatureImplementation)(sessionManager,
                        methodSignatureSelector, countSelector);
            NSMethodSignature *indexSignature =
                ((MFInventorySignatureIMP)(void *)
                    methodSignatureImplementation)(sessionManager,
                        methodSignatureSelector, indexSelector);
            NSMethodSignature *lookupSignature =
                ((MFInventorySignatureIMP)(void *)
                    methodSignatureImplementation)(sessionManager,
                        methodSignatureSelector, lookupSelector);
            NSMethodSignature *unreadCountSignature =
                ((MFInventorySignatureIMP)(void *)
                    methodSignatureImplementation)(sessionManager,
                        methodSignatureSelector, unreadCountSelector);
            countSignatureReturned = countSignature != nil;
            indexSignatureReturned = indexSignature != nil;
            lookupSignatureReturned = lookupSignature != nil;
            unreadCountSignatureReturned = unreadCountSignature != nil;
            const char *countArgumentTypes[] = {"@", ":"};
            const char *indexArgumentTypes[] = {"@", ":", "I"};
            const char *lookupArgumentTypes[] = {"@", ":", "@"};
            countSignatureMatches = MFInventoryMethodSignatureMatches(
                countSignature, "I", 2, countArgumentTypes);
            indexSignatureMatches = MFInventoryMethodSignatureMatches(
                indexSignature, "@", 3, indexArgumentTypes);
            lookupSignatureMatches = MFInventoryMethodSignatureMatches(
                lookupSignature, "@", 3, lookupArgumentTypes);
            const char *unreadCountArgumentTypes[] = {"@", ":", "@"};
            unreadCountSignatureMatches = MFInventoryMethodSignatureMatches(
                unreadCountSignature, "q", 3, unreadCountArgumentTypes);
            countSignatureSummary =
                MFInventoryMethodSignatureSummary(countSignature);
            indexSignatureSummary =
                MFInventoryMethodSignatureSummary(indexSignature);
            lookupSignatureSummary =
                MFInventoryMethodSignatureSummary(lookupSignature);
            unreadCountSignatureSummary =
                MFInventoryMethodSignatureSummary(unreadCountSignature);
        } @catch (__unused NSException *exception) {
            exceptionCount += 1;
        }
    }
    MFVerboseLog(@"[MeiFlow] quick-reply-contact-resolution-context event=session-manager-service serviceReturned=%d serviceWrapperExactClass=%d sessionManagerClassFamily=%d lookupContract=%d lookupSignatureReturned=%d lookupSignatureMatches=%d lookupSignature=%@ resultApplied=0 anchorMutated=0 navigationMutated=0 managerMessageInvoked=0 usernameLogged=0 nicknameLogged=0 contentCaptured=0",
          getServiceReturned, serviceWrapperExactClass,
          sessionManagerClassFamily, lookupContract,
          lookupSignatureReturned, lookupSignatureMatches,
          lookupSignatureSummary);
    MFVerboseLog(@"[MeiFlow] quick-reply-unread-probe event=forward-signature serviceReturned=%d serviceWrapperExactClass=%d signatureReturned=%d signatureMatches=%d signature=%@ expectedReturn=q expectedArguments=3 signatureOnly=1 unreadMethodInvoked=0 sessionObjectPassed=0 unreadValueRead=0 identityLogged=0 contentCaptured=0",
          getServiceReturned,
          serviceWrapperExactClass,
          unreadCountSignatureReturned,
          unreadCountSignatureMatches,
          unreadCountSignatureSummary);
    NSString *logicManagerClassChain =
        MFInventoryClassChainSummary(logicManagerService);
    NSString *logicSourcePushSignatureSummary = @"none";
    if (logicManagerServiceWrapperExactClass) {
        @try {
            NSMethodSignature *sourcePushSignature =
                ((MFInventorySignatureIMP)(void *)
                    methodSignatureImplementation)(logicManagerService,
                        methodSignatureSelector, sourcePushSelector);
            logicSourcePushSignatureReturned =
                sourcePushSignature != nil;
            const char *sourcePushArgumentTypes[] =
                {"@", ":", "@", "@", "B"};
            logicSourcePushSignatureMatches =
                MFInventoryMethodSignatureMatches(
                    sourcePushSignature, "v", 5,
                    sourcePushArgumentTypes);
            logicSourcePushSignatureSummary =
                MFInventoryMethodSignatureSummary(sourcePushSignature);
        } @catch (__unused NSException *exception) {
            logicManagerExceptionCount += 1;
        }
    }
    MFVerboseLog(@"[MeiFlow] quick-reply-activation-context event=manager-service contextExactClass=%d getServiceContract=%d logicManagerClassAvailable=%d serviceReturned=%d serviceClassChain=%@ serviceWrapperExactClass=%d exactManagerClass=%d managerClassFamily=%d sameObjectAsSessionManager=%d sourcePushSignatureReturned=%d sourcePushSignatureMatches=%d sourcePushSignature=%@ exceptionCount=%lu main=1 observerOnly=1 privateInvocation=1 serviceLookupOnly=1 signatureRead=1 managerMessageInvoked=0 objectAddressLogged=0 identityLogged=0 contentCaptured=0 navigationMutated=0 dockInteractionMutated=0 rebindCompleteMutated=0",
          contextExactClass, getServiceContract, logicManagerClassAvailable,
          logicManagerServiceReturned, logicManagerClassChain,
          logicManagerServiceWrapperExactClass, logicManagerExactClass,
          logicManagerClassFamily, logicManagerSameObjectAsSessionManager,
          logicSourcePushSignatureReturned,
          logicSourcePushSignatureMatches,
          logicSourcePushSignatureSummary,
          (unsigned long)logicManagerExceptionCount);
    BOOL forwardingSignaturesMatch = serviceWrapperExactClass &&
        countSignatureMatches && indexSignatureMatches;
    NSString *invocationRoute = @"none";
    if (sessionManagerClassFamily) {
        @try {
            reportedCount = ((MFInventoryCountIMP)(void *)
                countImplementation)(sessionManager, countSelector);
            countReturned = YES;
            invocationRoute = @"direct-manager-imp";
        } @catch (__unused NSException *exception) {
            exceptionCount += 1;
        }
    } else if (forwardingSignaturesMatch) {
        @try {
            reportedCount = ((MFInventoryCountIMP)(void *)objc_msgSend)(
                sessionManager, countSelector);
            countReturned = YES;
            invocationRoute = @"proxy-forwarding";
        } @catch (__unused NSException *exception) {
            exceptionCount += 1;
        }
    }
    BOOL countWithinBound = countReturned &&
        reportedCount <= MFInventoryMaximumReportedSessionCount;
    if (countWithinBound) {
        Class contactClass = NSClassFromString(@"CContact");
        for (NSUInteger index = 0; index < (NSUInteger)reportedCount;
             index += 1) {
            id object = nil;
            @try {
                if (sessionManagerClassFamily) {
                    object = ((MFInventoryIndexIMP)(void *)
                        indexImplementation)(sessionManager, indexSelector,
                                             (uint32_t)index);
                } else if (forwardingSignaturesMatch) {
                    object = ((MFInventoryIndexIMP)(void *)objc_msgSend)(
                        sessionManager, indexSelector, (uint32_t)index);
                }
            } @catch (__unused NSException *exception) {
                exceptionCount += 1;
                break;
            }
            enumeratedCount += 1;
            if (object == nil) {
                nilCount += 1;
                continue;
            }
            Class runtimeClass = object_getClass(object);
            NSString *className = runtimeClass == Nil ? @"unknown" :
                (NSStringFromClass(runtimeClass) ?: @"unknown");
            [returnedClasses addObject:className];
            if ([className isEqualToString:@"MMSessionInfo"] &&
                runtimeClass == sessionInfoClass) {
                exactSessionInfoCount += 1;
                observedSessionInfoClass = runtimeClass;
                BOOL isChatSession = NO;
                BOOL isHidden = YES;
                BOOL isInChatBox = NO;
                BOOL isInBrandServiceBox = NO;
                BOOL visibilityReturned = NO;
                @try {
                    isChatSession = ((MFInventoryBooleanIMP)(void *)
                        sessionInfoIsChatSessionImplementation)(
                            object, sessionInfoIsChatSessionSelector);
                    isHidden = ((MFInventoryBooleanIMP)(void *)
                        sessionInfoIsHiddenImplementation)(
                            object, sessionInfoIsHiddenSelector);
                    isInChatBox = ((MFInventoryBooleanIMP)(void *)
                        sessionInfoIsInChatBoxImplementation)(
                            object, sessionInfoIsInChatBoxSelector);
                    if (sessionInfoIsInBrandServiceBoxImplementation != NULL) {
                        isInBrandServiceBox = ((MFInventoryBooleanIMP)(void *)
                            sessionInfoIsInBrandServiceBoxImplementation)(
                                object, sessionInfoIsInBrandServiceBoxSelector);
                    }
                    visibilityReturned = YES;
                } @catch (__unused NSException *exception) {
                    exceptionCount += 1;
                    visibilityContractFailureCount += 1;
                }
                if (!visibilityReturned) {
                    continue;
                }
                if (isHidden) {
                    hiddenSessionCount += 1;
                    continue;
                }
                // Device evidence from 0.8.8-19 shows `isInChatBox` marks
                // sessions folded into WeChat's chat-box container, not
                // membership in the primary conversation list. The product
                // contract mirrors every structurally visible primary-list
                // entry; isChatSession remains diagnostic-only.
                if (isInChatBox) {
                    inChatBoxCount += 1;
                    continue;
                }
                // Device evidence (8.0.80.34, 2026-11-19): of 284 reported
                // rows the main list shows 216. The 68 it leaves out are the
                // accounts folded into the service account box; the box's
                // own row stays on the list.
                if (isInBrandServiceBox) {
                    inBrandServiceBoxCount += 1;
                    continue;
                }
                visiblePrimarySessionCount += 1;
                if (isChatSession) {
                    chatSessionCount += 1;
                } else {
                    nonChatSessionCount += 1;
                }
                BOOL unreadStateKnown = NO;
                BOOL hasUnread = NO;
                id exactContactValue = nil;
                NSString *exactInternalUsername = nil;
                if (sessionInfoContactContract) {
                    id contact = nil;
                    BOOL contactInvocationReturned = NO;
                    @try {
                        contact = ((MFInventoryObjectIMP)(void *)
                            sessionInfoContactImplementation)(
                                object, sessionInfoContactSelector);
                        contactInvocationReturned = YES;
                        sessionInfoContactReturnedCount += 1;
                    } @catch (__unused NSException *exception) {
                        exceptionCount += 1;
                    }
                    if (!contactInvocationReturned) {
                        // Keep exceptions separate from legitimate nil values.
                    } else if (contact == nil) {
                        sessionInfoContactNilCount += 1;
                    } else {
                        Class contactRuntimeClass = object_getClass(contact);
                        NSString *contactClassName =
                            contactRuntimeClass == Nil ? @"unknown" :
                            (NSStringFromClass(contactRuntimeClass) ?:
                                @"unknown");
                        [sessionInfoContactClasses
                            addObject:contactClassName];
                        if (contactClass != Nil &&
                            contactRuntimeClass == contactClass) {
                            sessionInfoContactExactClassCount += 1;
                            observedExactContactClass = contactRuntimeClass;
                            exactContactValue = contact;
                        } else {
                            sessionInfoContactOtherClassCount += 1;
                        }
                    }
                }
                if (sessionInfoUsernameContract) {
                    id usernameValue = nil;
                    BOOL usernameInvocationReturned = NO;
                    sessionInfoUsernameAttemptedCount += 1;
                    @try {
                        usernameValue = ((MFInventoryObjectIMP)(void *)
                            sessionInfoUsernameImplementation)(
                                object, sessionInfoUsernameSelector);
                        usernameInvocationReturned = YES;
                    } @catch (__unused NSException *exception) {
                        exceptionCount += 1;
                    }
                    if (!usernameInvocationReturned) {
                        // Keep exceptions separate from legitimate nil values.
                    } else if (usernameValue == nil) {
                        sessionInfoUsernameNilCount += 1;
                    } else if (![usernameValue isKindOfClass:NSString.class]) {
                        sessionInfoUsernameNonStringCount += 1;
                    } else {
                        NSString *username = usernameValue;
                        sessionInfoUsernameStringCount += 1;
                        if (username.length == 0) {
                            sessionInfoUsernameEmptyCount += 1;
                        } else if (username.length <= 16) {
                            sessionInfoUsernameLength1To16Count += 1;
                        } else if (username.length <= 32) {
                            sessionInfoUsernameLength17To32Count += 1;
                        } else if (username.length <= 64) {
                            sessionInfoUsernameLength33To64Count += 1;
                        } else if (username.length <= 128) {
                            sessionInfoUsernameLength65To128Count += 1;
                        } else {
                            sessionInfoUsernameLength129OrMoreCount += 1;
                        }
                        if (username.length > 0 && username.length <= 256 &&
                            [username lengthOfBytesUsingEncoding:
                                NSUTF8StringEncoding] <= 512 &&
                            [username rangeOfCharacterFromSet:
                                NSCharacterSet.controlCharacterSet].location ==
                                NSNotFound) {
                            exactInternalUsername = username;
                        }
                    }
                }
                if (exactInternalUsername.length > 0 &&
                    serviceWrapperExactClass &&
                    unreadCountSignatureMatches) {
                    unreadInvocationAttemptCount += 1;
                    @try {
                        int64_t unreadCount =
                            ((MFInventoryUnreadCountIMP)(void *)objc_msgSend)(
                                sessionManager,
                                unreadCountSelector,
                                exactInternalUsername);
                        if (unreadCount >= 0) {
                            unreadStateKnown = YES;
                            hasUnread = unreadCount > 0;
                            unreadValueReadCount += 1;
                            unreadPositiveCount += hasUnread ? 1 : 0;
                        } else {
                            unreadNegativeValueCount += 1;
                        }
                    } @catch (__unused NSException *exception) {
                        unreadExceptionCount += 1;
                    }
                }
                if (exactInternalUsername.length > 0) {
                    [rebindCandidates addObject:@{
                        @"contact": exactContactValue ?: NSNull.null,
                        @"internalUsername": exactInternalUsername,
                        @"hasUnread": @(hasUnread),
                        @"unreadStateKnown": @(unreadStateKnown)
                    }];
                }
            }
            if (contactClass != Nil && runtimeClass == contactClass) {
                exactContactCount += 1;
            } else {
                otherClassCount += 1;
            }
        }
    }
    NSArray<NSString *> *sortedClasses = [[returnedClasses allObjects]
        sortedArrayUsingSelector:@selector(compare:)];
    NSString *classSummary = sortedClasses.count == 0 ? @"none" :
        [sortedClasses componentsJoinedByString:@","];
    NSArray<NSString *> *sortedContactClasses =
        [[sessionInfoContactClasses allObjects]
            sortedArrayUsingSelector:@selector(compare:)];
    NSString *contactClassSummary = sortedContactClasses.count == 0 ?
        @"none" :
        [sortedContactClasses componentsJoinedByString:@","];
    BOOL runtimeShapeMetadataEmittedNow = NO;
    if (!self.runtimeShapeMetadataEmitted &&
        observedSessionInfoClass != Nil &&
        observedExactContactClass != Nil) {
        self.runtimeShapeMetadataEmitted = YES;
        runtimeShapeMetadataEmittedNow = YES;
        MFInventoryEmitSessionInfoABIMetadata(observedSessionInfoClass);
        MFInventoryEmitContactNicknameABIMetadata(observedExactContactClass);
    }
    BOOL enumerationComplete = countWithinBound &&
        enumeratedCount == (NSUInteger)reportedCount && nilCount == 0 &&
        exactSessionInfoCount == (NSUInteger)reportedCount &&
        visibilityContractFailureCount == 0;
    // A nonzero, completely read native list can prove an empty primary
    // projection when every exact row is hidden/folded. Raw count zero still
    // lacks evidence distinguishing an empty list from an unready manager.
    BOOL nonemptyVisibleInventory = reportedCount > 0 &&
        visiblePrimarySessionCount > 0 && rebindCandidates.count > 0;
    BOOL identityMappingComplete = enumerationComplete && reportedCount > 0 &&
        rebindCandidates.count == visiblePrimarySessionCount;
    BOOL activationContextContract =
        activationNavigationController != nil && contextExactClass &&
        getServiceContract && logicManagerServiceWrapperExactClass &&
        logicSourcePushSignatureMatches &&
        logicManagerExceptionCount == 0;
    id routeManagerProxy =
        logicManagerServiceWrapperExactClass &&
        logicSourcePushSignatureMatches &&
        logicManagerExceptionCount == 0 ? logicManagerService : nil;
    BOOL displayProjectionReady = NO;
    if (identityMappingComplete) {
        displayProjectionReady = [[MFWeChatLiveDisplayProducer sharedProducer]
            publishInventoryCandidates:rebindCandidates
            capabilities:displayCapabilities
            routeManagerProxy:routeManagerProxy];
    } else {
        [[MFWeChatLiveDisplayProducer sharedProducer] invalidateInventory];
    }
    MFVerboseLog(@"[MeiFlow] quick-reply-session-inventory event=completed contextProviderReturned=%d contextProviderRoute=%@ contextExactClass=%d contextClassChain=%@ getServiceReturned=%d serviceWrapperExactClass=%d sessionManagerExactClass=%d sessionManagerClassFamily=%d sessionManagerClassChain=%@ countSignatureReturned=%d countSignatureMatches=%d countSignature=%@ indexSignatureReturned=%d indexSignatureMatches=%d indexSignature=%@ forwardingSignaturesMatch=%d invocationRoute=%@ countReturned=%d countWithinBound=%d reportedCount=%u enumeratedCount=%lu visiblePrimarySessionCount=%lu chatSessionCount=%lu nonChatSessionCount=%lu hiddenSessionCount=%lu inChatBoxCount=%lu inBrandServiceBoxCount=%lu visibilityContractFailureCount=%lu nilCount=%lu exactContactCount=%lu otherClassCount=%lu returnedClasses=%@ sessionInfoContactContract=%d sessionInfoContactReturnedCount=%lu sessionInfoContactNilCount=%lu sessionInfoContactExactClassCount=%lu sessionInfoContactOtherClassCount=%lu sessionInfoContactClasses=%@ sessionInfoUsernameContract=%d sessionInfoUsernameAttemptedCount=%lu sessionInfoUsernameNilCount=%lu sessionInfoUsernameStringCount=%lu sessionInfoUsernameNonStringCount=%lu sessionInfoUsernameEmptyCount=%lu sessionInfoUsernameLength1To16Count=%lu sessionInfoUsernameLength17To32Count=%lu sessionInfoUsernameLength33To64Count=%lu sessionInfoUsernameLength65To128Count=%lu sessionInfoUsernameLength129OrMoreCount=%lu usernameValueLogged=0 usernameDisplayed=0 usernamePersisted=0 usernameTransmitted=0 exceptionCount=%lu sessionCountSafetyLimit=%u enumeratedReportedCount=1 primaryListStructuralFilter=1 isChatSessionDiagnosticOnly=1 nonemptyVisibleInventory=%d maximumClassChainDepth=8 main=1 privateInvocation=1 objectClassRead=1 signatureRead=1 visibilityValueRead=1 contactObjectRead=1 usernameValueRead=1 contentCaptured=0 snapshotPublished=0 navigationMutated=0",
          contextProviderReturned, contextProvider.route ?: @"none",
          contextExactClass, contextClassChain,
          getServiceReturned, serviceWrapperExactClass,
          sessionManagerExactClass,
          sessionManagerClassFamily, sessionManagerClassChain,
          countSignatureReturned, countSignatureMatches,
          countSignatureSummary, indexSignatureReturned,
          indexSignatureMatches, indexSignatureSummary,
          forwardingSignaturesMatch, invocationRoute,
          countReturned, countWithinBound, reportedCount,
          (unsigned long)enumeratedCount,
          (unsigned long)visiblePrimarySessionCount,
          (unsigned long)chatSessionCount,
          (unsigned long)nonChatSessionCount,
          (unsigned long)hiddenSessionCount,
          (unsigned long)inChatBoxCount,
          (unsigned long)inBrandServiceBoxCount,
          (unsigned long)visibilityContractFailureCount,
          (unsigned long)nilCount,
          (unsigned long)exactContactCount, (unsigned long)otherClassCount,
          classSummary, sessionInfoContactContract,
          (unsigned long)sessionInfoContactReturnedCount,
          (unsigned long)sessionInfoContactNilCount,
          (unsigned long)sessionInfoContactExactClassCount,
          (unsigned long)sessionInfoContactOtherClassCount,
          contactClassSummary, sessionInfoUsernameContract,
          (unsigned long)sessionInfoUsernameAttemptedCount,
          (unsigned long)sessionInfoUsernameNilCount,
          (unsigned long)sessionInfoUsernameStringCount,
          (unsigned long)sessionInfoUsernameNonStringCount,
          (unsigned long)sessionInfoUsernameEmptyCount,
          (unsigned long)sessionInfoUsernameLength1To16Count,
          (unsigned long)sessionInfoUsernameLength17To32Count,
          (unsigned long)sessionInfoUsernameLength33To64Count,
          (unsigned long)sessionInfoUsernameLength65To128Count,
          (unsigned long)sessionInfoUsernameLength129OrMoreCount,
          (unsigned long)exceptionCount,
          MFQuickReplySessionCountSafetyLimit,
          nonemptyVisibleInventory);
    MFVerboseLog(@"[MeiFlow] quick-reply-unread-probe event=inventory-completed signatureMatches=%d visibleSessions=%lu invocationAttempts=%lu valuesRead=%lu positiveSessions=%lu negativeValues=%lu exceptions=%lu stateTransmitted=%d unreadCountsLogged=0 identityLogged=0 contentCaptured=0",
          unreadCountSignatureMatches,
          (unsigned long)visiblePrimarySessionCount,
          (unsigned long)unreadInvocationAttemptCount,
          (unsigned long)unreadValueReadCount,
          (unsigned long)unreadPositiveCount,
          (unsigned long)unreadNegativeValueCount,
          (unsigned long)unreadExceptionCount,
          identityMappingComplete);
    MFVerboseLog(@"[MeiFlow] quick-reply-session-inventory event=rebind-handoff candidates=%lu enumerationComplete=%d nonemptyVisibleInventory=%d identityMappingComplete=%d activationContextContract=%d navigationAnchor=%d managerProxyAnchor=%d sourcePushSignature=%d capabilityCacheHit=%d activationSurfaceSampled=%d runtimeShapeMetadataEmittedNow=%d identityLogged=0 nicknameLogged=0 avatarBytesLogged=0 contentCaptured=0",
          (unsigned long)rebindCandidates.count, enumerationComplete,
          nonemptyVisibleInventory, identityMappingComplete,
          activationContextContract,
          activationNavigationController != nil,
          logicManagerService != nil,
          logicSourcePushSignatureMatches,
          capabilityCacheHit,
          activationSurfaceSampled,
          runtimeShapeMetadataEmittedNow);
    if (identityMappingComplete && displayProjectionReady) {
        self.invocationFinished = YES;
    } else {
        [self scheduleInventoryAttempt:attempt + 1
                                 delay:MFInventoryRetryDelay
                                reason:identityMappingComplete ?
            @"display-projection-not-ready" :
            @"identity-inventory-not-ready"];
    }
}

- (void)scheduleInventoryAttempt:(NSUInteger)attempt
                            delay:(NSTimeInterval)delay
                           reason:(NSString *)reason {
    NSParameterAssert(NSThread.isMainThread);
    if (self.invocationFinished || !self.started ||
        !MFInventoryHostMatches()) {
        return;
    }
    if (attempt >= MFInventoryMaximumStartupAttempts) {
        self.invocationFinished = YES;
        NSLog(@"[MeiFlow] quick-reply-session-inventory event=startup-retry-exhausted attempts=%lu reason=%@ maximumAttempts=%lu main=1 privateInvocation=0 identityLogged=0 contentCaptured=0",
              (unsigned long)attempt,
              reason ?: @"unknown",
              (unsigned long)MFInventoryMaximumStartupAttempts);
        return;
    }
    NSUInteger generation = self.inventoryAttemptGeneration;
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(
        DISPATCH_TIME_NOW,
        (int64_t)(MAX(0.0, delay) * NSEC_PER_SEC)),
        dispatch_get_main_queue(), ^{
        typeof(self) strongSelf = weakSelf;
        if (strongSelf == nil || strongSelf.inventoryAttemptGeneration != generation)
            return;
        // 2026-11-25 audit B39, step 0: what one attempt (enumeration and, when the
        // list changed, the publication) costs the main thread. Verbose only.
        CFAbsoluteTime attemptStartedAt __attribute__((unused)) = CFAbsoluteTimeGetCurrent();
        [strongSelf runInventoryAttempt:attempt];
        MFVerboseLog(@"[MeiFlow] quick-reply-session-inventory event=attempt-cost attempt=%lu elapsedMs=%.1f identityLogged=0 nicknameLogged=0 avatarBytesLogged=0",
              (unsigned long)attempt, (CFAbsoluteTimeGetCurrent() - attemptStartedAt) * 1000.0);
    });
    MFVerboseLog(@"[MeiFlow] quick-reply-session-inventory event=attempt-scheduled attempt=%lu delayMs=%lu reason=%@ maximumAttempts=%lu enumerateReportedCount=1 primaryListStructuralFilter=1 isChatSessionDiagnosticOnly=1 sessionCountSafetyLimit=%u main=1 privateInvocation=0 objectClassRead=0 identityRead=0 contentCaptured=0",
          (unsigned long)attempt,
          (unsigned long)llround(MAX(0.0, delay) * 1000.0),
          reason ?: @"unknown",
          (unsigned long)MFInventoryMaximumStartupAttempts,
          MFQuickReplySessionCountSafetyLimit);
}

- (void)start {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self start];
        });
        return;
    }
    if (self.started || !MFInventoryHostMatches()) {
        return;
    }
    self.started = YES;
    self.inventoryAttemptGeneration += 1;
    [[NSNotificationCenter defaultCenter]
        addObserver:self
           selector:@selector(applicationDidBecomeActive:)
               name:UIApplicationDidBecomeActiveNotification
             object:nil];
    [[NSNotificationCenter defaultCenter]
        addObserver:self
           selector:@selector(applicationDidEnterBackground:)
               name:UIApplicationDidEnterBackgroundNotification
             object:nil];
    // 2026-11-25 audit B39: a WeChat Dock host attached in SpringBoard. Bring
    // the list up to date only if events were skipped while nobody saw it.
    __weak typeof(self) weakDemandSelf = self;
    MFQuickReplyDockDemandObserve(MFQuickReplyPlatformWeChat, ^{
        typeof(self) demandSelf = weakDemandSelf;
        if (demandSelf.refreshDeferredUntilDockDemand &&
            MFQuickReplyDockDemandIsActive(MFQuickReplyPlatformWeChat)) {
            [demandSelf requestRefreshForReason:@"dock-host-attached"];
        }
    });
    if (MFInventoryProcessStillLaunching()) {
        // did-become-active starts the first round once the launch is over;
        // the fallback covers a launch that never activates.
        MFVerboseLog(@"[MeiFlow] quick-reply-session-inventory event=first-attempt-deferred reason=process-launching fallbackDelayMs=%lu fallbackRounds=%lu main=1 privateInvocation=0 identityLogged=0 contentCaptured=0",
              (unsigned long)llround(MFInventoryLaunchFallbackDelay * 1000.0),
              (unsigned long)MFInventoryLaunchFallbackRounds);
        [self scheduleLaunchFallbackAttempt:0];
        return;
    }
    [self scheduleInventoryAttempt:0
                             delay:MFInventoryInitialDelay
                            reason:@"wechat-process-started"];
}

// B24: re-armed while the process is still launching, bounded by
// MFInventoryLaunchFallbackRounds; a round started by did-become-active
// (newer generation) retires it. The attempt itself goes through the normal
// scheduler, never inline from this timer.
- (void)scheduleLaunchFallbackAttempt:(NSUInteger)round {
    if (round >= MFInventoryLaunchFallbackRounds) {
        NSLog(@"[MeiFlow] quick-reply-session-inventory event=launch-fallback-exhausted rounds=%lu main=1 privateInvocation=0 identityLogged=0 contentCaptured=0",
              (unsigned long)round);
        return;
    }
    NSUInteger generation = self.inventoryAttemptGeneration;
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
        (int64_t)(MFInventoryLaunchFallbackDelay * NSEC_PER_SEC)),
        dispatch_get_main_queue(), ^{
        typeof(self) strongSelf = weakSelf;
        if (strongSelf == nil ||
            strongSelf.inventoryAttemptGeneration != generation) {
            return;
        }
        if (MFInventoryProcessStillLaunching()) {
            [strongSelf scheduleLaunchFallbackAttempt:round + 1];
            return;
        }
        [strongSelf scheduleInventoryAttempt:0
                                       delay:0.0
                                      reason:@"launch-fallback"];
    });
}

- (void)applicationDidBecomeActive:(__unused NSNotification *)notification {
    [self requestRefreshForReason:@"application-did-become-active"];
}

// The events skipped while the user was in WeChat are made up as it leaves
// the foreground, so SpringBoard holds the current list before any Dock opens.
- (void)applicationDidEnterBackground:(__unused NSNotification *)notification {
    if (self.refreshDeferredUntilDockDemand) {
        [self requestRefreshForReason:@"application-did-enter-background"];
    }
}

// A list or unread event from WeChat itself (2026-11-25 audit B39). Each
// refresh enumerates every conversation on the main thread and, when anything
// changed, publishes the whole list. While the user is in WeChat and
// SpringBoard hosts no WeChat Dock, that work would only stall the App the
// user is looking at, so the list is only marked stale; the refresh runs when
// a host attaches or WeChat leaves the foreground. Lifecycle refreshes
// (activation, a new transport connection) go through
// requestRefreshForReason: and always run.
- (void)requestRefreshForSessionEvent:(NSString *)reason {
    if (!NSThread.isMainThread) {
        NSString *reasonCopy = [reason copy];
        dispatch_async(dispatch_get_main_queue(), ^{
            [self requestRefreshForSessionEvent:reasonCopy];
        });
        return;
    }
    if (MFInventoryApplicationInForeground() &&
        !MFQuickReplyDockDemandIsActive(MFQuickReplyPlatformWeChat)) {
        self.refreshDeferredUntilDockDemand = YES;
        MFVerboseLog(@"[MeiFlow] quick-reply-session-inventory event=event-refresh-deferred reason=%@ cause=foreground-no-dock-host identityLogged=0 contentCaptured=0",
              reason.length > 0 ? reason : @"event");
        return;
    }
    [self requestRefreshForReason:reason];
}

- (void)requestRefreshForReason:(NSString *)reason {
    if (!NSThread.isMainThread) {
        NSString *reasonCopy = [reason copy];
        dispatch_async(dispatch_get_main_queue(), ^{
            [self requestRefreshForReason:reasonCopy];
        });
        return;
    }
    if (!self.started || !MFInventoryHostMatches()) {
        return;
    }
    // B24: WeChat's own unread/session events fire during launch as well;
    // the first round still belongs to did-become-active (or the launch
    // fallback), which enumerates everything, so nothing is lost here.
    if (MFInventoryProcessStillLaunching()) {
        MFVerboseLog(@"[MeiFlow] quick-reply-session-inventory event=event-refresh-deferred reason=%@ cause=process-launching identityLogged=0 contentCaptured=0",
              reason.length > 0 ? reason : @"event");
        return;
    }
    self.refreshDeferredUntilDockDemand = NO;
    self.pendingRefreshReason = reason.length > 0 ? reason : @"event";
    if (self.eventRefreshScheduled) {
        return;
    }
    self.eventRefreshScheduled = YES;
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
        (int64_t)(0.18 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        typeof(self) strongSelf = weakSelf;
        if (strongSelf == nil) {
            return;
        }
        strongSelf.eventRefreshScheduled = NO;
        // A fresh foreground/session event starts its own bounded attempt
        // sequence. Timers from an older sequence cannot finish this one.
        strongSelf.inventoryAttemptGeneration += 1;
        strongSelf.invocationFinished = NO;
        NSString *refreshReason = strongSelf.pendingRefreshReason ?: @"event";
        strongSelf.pendingRefreshReason = nil;
        MFVerboseLog(@"[MeiFlow] quick-reply-session-inventory event=event-refresh reason=%@ debounceMs=180 periodicTimer=0 identityLogged=0 contentCaptured=0",
              refreshReason);
        // 2026-11-25 audit B39, step 0: what one attempt (enumeration and, when the
        // list changed, the publication) costs the main thread. Verbose only.
        CFAbsoluteTime attemptStartedAt __attribute__((unused)) = CFAbsoluteTimeGetCurrent();
        [strongSelf runInventoryAttempt:0];
        MFVerboseLog(@"[MeiFlow] quick-reply-session-inventory event=attempt-cost attempt=%lu elapsedMs=%.1f identityLogged=0 nicknameLogged=0 avatarBytesLogged=0",
              (unsigned long)0, (CFAbsoluteTimeGetCurrent() - attemptStartedAt) * 1000.0);
    });
}

@end
