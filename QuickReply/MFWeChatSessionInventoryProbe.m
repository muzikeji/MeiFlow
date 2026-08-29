#import "MFWeChatSessionInventoryProbe.h"
#import "MFABICapabilityResolver.h"
#import "MFABIContractMetadata.h"
#import "MFWeChatConversationAdapter.h"
#import "MFQuickReplyLimits.h"
#import "MFQuickReplyPlatform.h"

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

@interface MFWeChatSessionInventoryProbe ()
@property (nonatomic, assign) BOOL started;
@property (nonatomic, assign) BOOL invocationFinished;
@property (nonatomic, assign) BOOL abiMetadataEmitted;
@property (nonatomic, assign) BOOL capability190MetadataEmitted;
- (void)runInventoryAttempt:(NSUInteger)attempt;
- (void)scheduleInventoryAttempt:(NSUInteger)attempt
                            delay:(NSTimeInterval)delay
                           reason:(NSString *)reason;
@end

@implementation MFWeChatSessionInventoryProbe

+ (instancetype)sharedProbe {
    static MFWeChatSessionInventoryProbe *probe;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        probe = [MFWeChatSessionInventoryProbe new];
    });
    return probe;
}

static BOOL MFInventoryHostMatches(void) {
    return MFQuickReplyCurrentProcessMatchesPlatform(
        MFQuickReplyPlatformWeChat);
}

static const void *MFInventoryNormalizedIMP(IMP implementation) {
#if __has_feature(ptrauth_calls)
    return ptrauth_strip((const void *)implementation,
                         ptrauth_key_function_pointer);
#else
    return (const void *)implementation;
#endif
}

static Class MFInventoryDirectMethodOwner(Class lookupClass, SEL selector) {
    for (Class current = lookupClass; current != Nil;
         current = class_getSuperclass(current)) {
        unsigned int count = 0;
        Method *methods = class_copyMethodList(current, &count);
        BOOL found = NO;
        for (unsigned int index = 0; index < count; index += 1) {
            if (method_getName(methods[index]) == selector) {
                found = YES;
                break;
            }
        }
        free(methods);
        if (found) {
            return current;
        }
    }
    return Nil;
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
        NSLog(@"[MeiFlow] quick-reply-activation-context event=container-controller windowIndex=%lu nodeIndex=%lu depth=%lu route=%@ controllerClass=%@ controllerViewInWindow=%d navigation=%d tab=%d presentedClass=%@ selectedClass=%@ visibleClass=%@ childCount=%lu stackCount=%lu firstClass=%@ topClass=%@ firstEqualsTop=%d firstIsList=%d topIsList=%d listRootCandidate=%d maximumControllers=32 maximumDepth=8 main=1 observerOnly=1 publicUIKitContainmentOnly=1 privateInvocation=0 objectAddressLogged=0 identityLogged=0 contentCaptured=0 navigationMutated=0 managerMessageInvoked=0 dockInteractionMutated=0 rebindCompleteMutated=0",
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
    NSLog(@"[MeiFlow] quick-reply-activation-context event=container-completed windowIndex=%lu inspectedControllerCount=%lu listRootCandidateCount=%lu maximumControllers=32 maximumDepth=8 truncated=%d main=1 observerOnly=1 publicUIKitContainmentOnly=1 privateInvocation=0 objectAddressLogged=0 identityLogged=0 contentCaptured=0 navigationMutated=0 managerMessageInvoked=0 dockInteractionMutated=0 rebindCompleteMutated=0",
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
            NSLog(@"[MeiFlow] quick-reply-activation-context event=surface-window index=%lu sceneActivationState=%ld windowKey=%d windowHidden=%d windowAlphaPositive=%d rootClass=%@ navigationPresent=%d navigationClass=%@ rootEqualsNavigation=%d stackCount=%lu firstClass=%@ topClass=%@ firstEqualsTop=%d firstIsList=%d topIsList=%d listRootCandidate=%d main=1 observerOnly=1 privateInvocation=0 objectAddressLogged=0 identityLogged=0 contentCaptured=0 navigationMutated=0 managerMessageInvoked=0 dockInteractionMutated=0 rebindCompleteMutated=0",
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
    NSLog(@"[MeiFlow] quick-reply-activation-context event=surface-completed applicationState=%ld connectedSceneCount=%lu windowSceneCount=%lu reportedWindowCount=%lu inspectedWindowCount=%lu visibleWindowCount=%lu inspectedControllerCount=%lu listRootCandidateCount=%lu maximumWindows=16 maximumControllersPerWindow=32 maximumDepth=8 windowTraversalTruncated=%d controllerTraversalTruncated=%d main=1 observerOnly=1 publicUIKitContainmentOnly=1 privateInvocation=0 objectAddressLogged=0 identityLogged=0 contentCaptured=0 navigationMutated=0 managerMessageInvoked=0 dockInteractionMutated=0 rebindCompleteMutated=0",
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
        const void *normalized = implementation == NULL ? NULL :
            MFInventoryNormalizedIMP(implementation);
        Dl_info imageInfo = {0};
        BOOL locationKnown = normalized != NULL &&
            dladdr(normalized, &imageInfo) != 0 &&
            imageInfo.dli_fname != NULL && imageInfo.dli_fbase != NULL &&
            (uintptr_t)normalized >= (uintptr_t)imageInfo.dli_fbase;
        NSString *image = locationKnown ?
            ([NSString stringWithUTF8String:imageInfo.dli_fname]
                .lastPathComponent ?: @"unknown") : @"unknown";
        uintptr_t offset = locationKnown ?
            (uintptr_t)normalized - (uintptr_t)imageInfo.dli_fbase : 0;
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
        NSLog(@"[MeiFlow] quick-reply-session-info-abi event=method index=%lu selector=%@ types=%@ argumentCount=%@ owner=MMSessionInfo image=%@ offsetKnown=%@ offset=%@ metadataOnly=1 newSelectorInvocation=0 identityRead=0 contentCaptured=0",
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
        NSLog(@"[MeiFlow] quick-reply-session-info-abi event=property index=%lu name=%@ attributes=%@ owner=MMSessionInfo metadataOnly=1 getterInvoked=0 identityRead=0 contentCaptured=0",
              (unsigned long)index, row[@"name"], row[@"attributes"]);
    }
    NSLog(@"[MeiFlow] quick-reply-session-info-abi event=completed class=MMSessionInfo directMethodCount=%u emittedMethodCount=%lu methodTruncated=%d directPropertyCount=%u emittedPropertyCount=%lu propertyTruncated=%d maximumMethods=64 maximumProperties=64 metadataOnly=1 newSelectorInvocation=0 ivarValueRead=0 identityRead=0 contentCaptured=0 snapshotPublished=0 navigationMutated=0",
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
            const void *normalized = implementation == NULL ? NULL :
                MFInventoryNormalizedIMP(implementation);
            Dl_info imageInfo = {0};
            BOOL locationKnown = normalized != NULL &&
                dladdr(normalized, &imageInfo) != 0 &&
                imageInfo.dli_fname != NULL && imageInfo.dli_fbase != NULL &&
                (uintptr_t)normalized >= (uintptr_t)imageInfo.dli_fbase;
            NSString *image = locationKnown ?
                ([NSString stringWithUTF8String:imageInfo.dli_fname]
                    .lastPathComponent ?: @"unknown") : @"unknown";
            uintptr_t offset = locationKnown ?
                (uintptr_t)normalized - (uintptr_t)imageInfo.dli_fbase : 0;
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
            NSLog(@"[MeiFlow] quick-reply-contact-nickname-abi event=method index=%lu selector=%@ types=%@ argumentCount=%@ owner=%@ image=%@ offsetKnown=%@ offset=%@ candidateBasis=runtime-name-contains-nick metadataOnly=1 getterInvoked=0 valueRead=0 valueLogged=0 aliasTargeted=0 contentCaptured=0",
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
            NSLog(@"[MeiFlow] quick-reply-contact-nickname-abi event=property index=%lu name=%@ attributes=%@ owner=%@ candidateBasis=runtime-name-contains-nick metadataOnly=1 getterInvoked=0 valueRead=0 valueLogged=0 aliasTargeted=0 contentCaptured=0",
                  (unsigned long)emittedCandidateCount, row[@"name"],
                  row[@"attributes"], ownerName);
            emittedCandidateCount += 1;
        }
        NSLog(@"[MeiFlow] quick-reply-contact-nickname-abi event=class-completed owner=%@ directMethodCount=%u inspectedMethodCount=%lu methodScanTruncated=%d directPropertyCount=%u inspectedPropertyCount=%lu propertyScanTruncated=%d candidateCount=%lu maximumMethodScan=1024 maximumPropertyScan=256 maximumCandidates=32 metadataOnly=1 getterInvoked=0 valueRead=0 valueLogged=0 aliasTargeted=0 contentCaptured=0",
              ownerName, methodCount, (unsigned long)inspectedMethodCount,
              (NSUInteger)methodCount > inspectedMethodCount,
              propertyCount, (unsigned long)inspectedPropertyCount,
              (NSUInteger)propertyCount > inspectedPropertyCount,
              (unsigned long)emittedCandidateCount);
    }
    NSLog(@"[MeiFlow] quick-reply-contact-nickname-abi event=completed exactContactClass=1 baseContactInChain=1 inspectedClassCount=%lu candidateCount=%lu maximumClasses=2 maximumCandidates=32 metadataOnly=1 newSelectorInvocation=0 ivarValueRead=0 nicknameValueRead=0 usernameValueRead=0 aliasTargeted=0 contentCaptured=0 snapshotPublished=0 navigationMutated=0",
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

static BOOL MFInventoryMethodContract(
    Class candidateClass,
    SEL selector,
    BOOL classMethod,
    const char *expectedTypes,
    unsigned int expectedArgumentCount,
    Class expectedOwner,
    NSString *expectedImage,
    uintptr_t expectedOffset,
    Method *methodOut,
    IMP *implementationOut
) {
    if (candidateClass == Nil || selector == NULL || expectedTypes == NULL ||
        expectedOwner == Nil || expectedImage.length == 0) {
        return NO;
    }
    Method method = classMethod ?
        class_getClassMethod(candidateClass, selector) :
        class_getInstanceMethod(candidateClass, selector);
    Class lookupClass = classMethod ? object_getClass(candidateClass) :
        candidateClass;
    Class owner = method == NULL ? Nil :
        MFInventoryDirectMethodOwner(lookupClass, selector);
    const char *types = method == NULL ? NULL : method_getTypeEncoding(method);
    IMP implementation = method == NULL ? NULL :
        method_getImplementation(method);
    const void *normalized = implementation == NULL ? NULL :
        MFInventoryNormalizedIMP(implementation);
    Dl_info imageInfo = {0};
    BOOL locationKnown = normalized != NULL &&
        dladdr(normalized, &imageInfo) != 0 &&
        imageInfo.dli_fname != NULL && imageInfo.dli_fbase != NULL &&
        (uintptr_t)normalized >= (uintptr_t)imageInfo.dli_fbase;
    NSString *image = locationKnown ?
        [NSString stringWithUTF8String:imageInfo.dli_fname].lastPathComponent :
        @"";
    uintptr_t offset = locationKnown ?
        (uintptr_t)normalized - (uintptr_t)imageInfo.dli_fbase : 0;
    BOOL accepted = method != NULL && owner == expectedOwner &&
        types != NULL && strcmp(types, expectedTypes) == 0 &&
        method_getNumberOfArguments(method) == expectedArgumentCount &&
        implementation != NULL && locationKnown &&
        [image isEqualToString:expectedImage] && offset == expectedOffset;
    if (methodOut != NULL) {
        *methodOut = accepted ? method : NULL;
    }
    if (implementationOut != NULL) {
        *implementationOut = accepted ? implementation : NULL;
    }
    return accepted;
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

    UINavigationController *activationNavigationController =
        MFInventoryEmitActivationSurfaceSnapshot();

    Class serviceCenterClass = NSClassFromString(@"MMServiceCenter");
    Class contextClass = NSClassFromString(@"MMContext");
    Class serviceWrapperClass = NSClassFromString(@"MMServiceWrapper");
    Class sessionManagerClass = NSClassFromString(@"MMNewSessionMgr");
    Class logicManagerClass = NSClassFromString(@"MMMsgLogicManager");
    Class sessionInfoClass = NSClassFromString(@"MMSessionInfo");
    SEL defaultCenterSelector = NSSelectorFromString(@"defaultCenter");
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
    SEL methodSignatureSelector =
        NSSelectorFromString(@"methodSignatureForSelector:");
    SEL shortPushSelector = NSSelectorFromString(
        @"PushLogicControllerByContact:navigationController:animated:jumpToLocationNode:");
    SEL fullPushSelector = NSSelectorFromString(
        @"PushLogicControllerByContact:navigationController:animated:jumpToLocationNode:reuse:extraInfo:completion:");
    IMP defaultCenterImplementation = NULL;
    IMP getServiceImplementation = NULL;
    IMP methodSignatureImplementation = NULL;
    IMP countImplementation = NULL;
    IMP indexImplementation = NULL;
    IMP sessionInfoContactImplementation = NULL;
    IMP sessionInfoUsernameImplementation = NULL;
    IMP sessionInfoIsChatSessionImplementation = NULL;
    IMP sessionInfoIsHiddenImplementation = NULL;
    IMP sessionInfoIsInChatBoxImplementation = NULL;
    Class serviceCenterMetaclass = object_getClass(serviceCenterClass);
    BOOL defaultCenterContract = MFInventoryMethodContract(
        serviceCenterClass, defaultCenterSelector, YES, "@@:", 2,
        serviceCenterMetaclass,
        @"GMLite-90786a3f84f28c65-MiYou.dylib",
        MFInventoryDefaultCenterOffset, NULL, &defaultCenterImplementation);
    BOOL getServiceContract = MFInventoryMethodContract(
        contextClass, getServiceSelector, NO, "@24@0:8#16", 3,
        contextClass, @"WeChat", MFInventoryContextGetServiceOffset,
        NULL, &getServiceImplementation);
    BOOL methodSignatureContract = MFInventoryMethodContract(
        serviceWrapperClass, methodSignatureSelector, NO, "@24@0:8:16", 3,
        serviceWrapperClass, @"WeChat",
        MFInventoryWrapperMethodSignatureOffset,
        NULL, &methodSignatureImplementation);
    BOOL countContract = MFInventoryMethodContract(
        sessionManagerClass, countSelector, NO, "I16@0:8", 2,
        sessionManagerClass, @"WeChat", MFInventoryGetSessionCountOffset,
        NULL, &countImplementation);
    BOOL indexContract = MFInventoryMethodContract(
        sessionManagerClass, indexSelector, NO, "@20@0:8I16", 3,
        sessionManagerClass, @"WeChat", MFInventoryGetSessionAtIndexOffset,
        NULL, &indexImplementation);
    BOOL lookupContract = MFInventoryMethodContract(
        sessionManagerClass, lookupSelector, NO, "@24@0:8@16", 3,
        sessionManagerClass, @"WeChat", MFInventoryGetSessionByUsernameOffset,
        NULL, NULL);
    BOOL sessionInfoContactContract = MFInventoryMethodContract(
        sessionInfoClass, sessionInfoContactSelector, NO, "@16@0:8", 2,
        sessionInfoClass, @"WeChat", MFInventorySessionInfoContactOffset,
        NULL, &sessionInfoContactImplementation);
    BOOL sessionInfoUsernameContract = MFInventoryMethodContract(
        sessionInfoClass, sessionInfoUsernameSelector, NO, "@16@0:8", 2,
        sessionInfoClass, @"WeChat", MFInventorySessionInfoUsernameOffset,
        NULL, &sessionInfoUsernameImplementation);
    BOOL sessionInfoIsChatSessionContract = MFInventoryMethodContract(
        sessionInfoClass, sessionInfoIsChatSessionSelector, NO, "B16@0:8", 2,
        sessionInfoClass, @"WeChat",
        MFInventorySessionInfoIsChatSessionOffset,
        NULL, &sessionInfoIsChatSessionImplementation);
    BOOL sessionInfoIsHiddenContract = MFInventoryMethodContract(
        sessionInfoClass, sessionInfoIsHiddenSelector, NO, "B16@0:8", 2,
        sessionInfoClass, @"WeChat", MFInventorySessionInfoIsHiddenOffset,
        NULL, &sessionInfoIsHiddenImplementation);
    BOOL sessionInfoIsInChatBoxContract = MFInventoryMethodContract(
        sessionInfoClass, sessionInfoIsInChatBoxSelector, NO, "B16@0:8", 2,
        sessionInfoClass, @"WeChat", MFInventorySessionInfoIsInChatBoxOffset,
        NULL, &sessionInfoIsInChatBoxImplementation);
    BOOL allContracts = defaultCenterContract && getServiceContract &&
        methodSignatureContract && countContract && indexContract &&
        sessionInfoContactContract && sessionInfoUsernameContract &&
        sessionInfoIsChatSessionContract && sessionInfoIsHiddenContract &&
        sessionInfoIsInChatBoxContract;
    if (!self.abiMetadataEmitted) {
        self.abiMetadataEmitted = YES;
        MFInventoryEmitABI189Metadata();
    }
    if (!self.capability190MetadataEmitted) {
        self.capability190MetadataEmitted = YES;
        MFInventoryEmitCapability190Metadata();
    }
    if (!allContracts) {
        NSLog(@"[MeiFlow] quick-reply-session-inventory event=contract-rejected defaultCenter=%d getService=%d methodSignature=%d count=%d index=%d lookup=%d contact=%d username=%d isChatSession=%d isHidden=%d isInChatBox=%d sessionCountSafetyLimit=%u main=1 privateInvocation=0 objectClassRead=0 identityRead=0 contentCaptured=0",
              defaultCenterContract, getServiceContract,
              methodSignatureContract, countContract, indexContract,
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
    BOOL defaultCenterReturned = NO;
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
    BOOL logicShortSignatureReturned = NO;
    BOOL logicShortSignatureMatches = NO;
    BOOL logicFullSignatureReturned = NO;
    BOOL logicFullSignatureMatches = NO;
    NSUInteger logicManagerExceptionCount = 0;
    BOOL countReturned = NO;
    uint32_t reportedCount = 0;
    NSUInteger enumeratedCount = 0;
    NSUInteger visiblePrimarySessionCount = 0;
    NSUInteger chatSessionCount = 0;
    NSUInteger hiddenSessionCount = 0;
    NSUInteger nonChatSessionCount = 0;
    NSUInteger inChatBoxCount = 0;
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

    @try {
        context = ((MFInventoryObjectIMP)(void *)
            defaultCenterImplementation)(serviceCenterClass,
                                          defaultCenterSelector);
        defaultCenterReturned = context != nil;
        contextExactClass = context != nil &&
            object_getClass(context) == contextClass;
    } @catch (__unused NSException *exception) {
        exceptionCount += 1;
    }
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
    BOOL contactResolutionContextContract = serviceWrapperExactClass &&
        lookupContract && lookupSignatureMatches && exceptionCount == 0;
    NSLog(@"[MeiFlow] quick-reply-contact-resolution-context event=session-manager-service serviceReturned=%d serviceWrapperExactClass=%d sessionManagerClassFamily=%d lookupContract=%d lookupSignatureReturned=%d lookupSignatureMatches=%d lookupSignature=%@ resultApplied=0 anchorMutated=0 navigationMutated=0 managerMessageInvoked=0 usernameLogged=0 nicknameLogged=0 contentCaptured=0",
          getServiceReturned, serviceWrapperExactClass,
          sessionManagerClassFamily, lookupContract,
          lookupSignatureReturned, lookupSignatureMatches,
          lookupSignatureSummary);
    NSLog(@"[MeiFlow] quick-reply-unread-probe event=forward-signature serviceReturned=%d serviceWrapperExactClass=%d signatureReturned=%d signatureMatches=%d signature=%@ expectedReturn=q expectedArguments=3 signatureOnly=1 unreadMethodInvoked=0 sessionObjectPassed=0 unreadValueRead=0 identityLogged=0 contentCaptured=0",
          getServiceReturned,
          serviceWrapperExactClass,
          unreadCountSignatureReturned,
          unreadCountSignatureMatches,
          unreadCountSignatureSummary);
    NSString *logicManagerClassChain =
        MFInventoryClassChainSummary(logicManagerService);
    NSString *logicShortSignatureSummary = @"none";
    NSString *logicFullSignatureSummary = @"none";
    if (logicManagerServiceWrapperExactClass) {
        @try {
            NSMethodSignature *shortSignature =
                ((MFInventorySignatureIMP)(void *)
                    methodSignatureImplementation)(logicManagerService,
                        methodSignatureSelector, shortPushSelector);
            NSMethodSignature *fullSignature =
                ((MFInventorySignatureIMP)(void *)
                    methodSignatureImplementation)(logicManagerService,
                        methodSignatureSelector, fullPushSelector);
            logicShortSignatureReturned = shortSignature != nil;
            logicFullSignatureReturned = fullSignature != nil;
            const char *shortArgumentTypes[] =
                {"@", ":", "@", "@", "B", "@"};
            const char *fullArgumentTypes[] =
                {"@", ":", "@", "@", "B", "@", "B", "@", "@?"};
            logicShortSignatureMatches = MFInventoryMethodSignatureMatches(
                shortSignature, "v", 6, shortArgumentTypes);
            logicFullSignatureMatches = MFInventoryMethodSignatureMatches(
                fullSignature, "v", 9, fullArgumentTypes);
            logicShortSignatureSummary =
                MFInventoryMethodSignatureSummary(shortSignature);
            logicFullSignatureSummary =
                MFInventoryMethodSignatureSummary(fullSignature);
        } @catch (__unused NSException *exception) {
            logicManagerExceptionCount += 1;
        }
    }
    NSLog(@"[MeiFlow] quick-reply-activation-context event=manager-service contextExactClass=%d getServiceContract=%d logicManagerClassAvailable=%d serviceReturned=%d serviceClassChain=%@ serviceWrapperExactClass=%d exactManagerClass=%d managerClassFamily=%d sameObjectAsSessionManager=%d shortSignatureReturned=%d shortSignatureMatches=%d shortSignature=%@ fullSignatureReturned=%d fullSignatureMatches=%d fullSignature=%@ exceptionCount=%lu main=1 observerOnly=1 privateInvocation=1 serviceLookupOnly=1 signatureRead=1 managerMessageInvoked=0 objectAddressLogged=0 identityLogged=0 contentCaptured=0 navigationMutated=0 dockInteractionMutated=0 rebindCompleteMutated=0",
          contextExactClass, getServiceContract, logicManagerClassAvailable,
          logicManagerServiceReturned, logicManagerClassChain,
          logicManagerServiceWrapperExactClass, logicManagerExactClass,
          logicManagerClassFamily, logicManagerSameObjectAsSessionManager,
          logicShortSignatureReturned, logicShortSignatureMatches,
          logicShortSignatureSummary, logicFullSignatureReturned,
          logicFullSignatureMatches, logicFullSignatureSummary,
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
    MFInventoryEmitSessionInfoABIMetadata(observedSessionInfoClass);
    MFInventoryEmitContactNicknameABIMetadata(observedExactContactClass);
    BOOL enumerationComplete = countWithinBound &&
        enumeratedCount == (NSUInteger)reportedCount && nilCount == 0 &&
        exactSessionInfoCount == (NSUInteger)reportedCount &&
        visibilityContractFailureCount == 0;
    // Never interpret an unexpectedly empty projection as an authoritative
    // request to erase SpringBoard's last complete inventory. A genuinely
    // empty account remains fail-closed until a separately evidenced clear
    // contract exists.
    BOOL nonemptyVisibleInventory = reportedCount > 0 &&
        visiblePrimarySessionCount > 0 && rebindCandidates.count > 0;
    BOOL identityMappingComplete = enumerationComplete &&
        nonemptyVisibleInventory &&
        rebindCandidates.count == visiblePrimarySessionCount;
    BOOL activationContextContract =
        activationNavigationController != nil && contextExactClass &&
        getServiceContract && logicManagerServiceWrapperExactClass &&
        logicShortSignatureMatches && logicFullSignatureMatches &&
        logicManagerExceptionCount == 0;
    if (identityMappingComplete) {
        [[MFWeChatConversationAdapter sharedAdapter]
            rebindEnumeratedConversationCandidates:rebindCandidates
            navigationController:activationContextContract ?
                activationNavigationController : nil
            managerProxy:activationContextContract ?
                logicManagerService : nil
            contactResolutionManagerProxy:
                contactResolutionContextContract ? sessionManager : nil];
    }
    NSLog(@"[MeiFlow] quick-reply-session-inventory event=completed defaultCenterReturned=%d contextExactClass=%d contextClassChain=%@ getServiceReturned=%d serviceWrapperExactClass=%d sessionManagerExactClass=%d sessionManagerClassFamily=%d sessionManagerClassChain=%@ countSignatureReturned=%d countSignatureMatches=%d countSignature=%@ indexSignatureReturned=%d indexSignatureMatches=%d indexSignature=%@ forwardingSignaturesMatch=%d invocationRoute=%@ countReturned=%d countWithinBound=%d reportedCount=%u enumeratedCount=%lu visiblePrimarySessionCount=%lu chatSessionCount=%lu nonChatSessionCount=%lu hiddenSessionCount=%lu inChatBoxCount=%lu visibilityContractFailureCount=%lu nilCount=%lu exactContactCount=%lu otherClassCount=%lu returnedClasses=%@ sessionInfoContactContract=%d sessionInfoContactReturnedCount=%lu sessionInfoContactNilCount=%lu sessionInfoContactExactClassCount=%lu sessionInfoContactOtherClassCount=%lu sessionInfoContactClasses=%@ sessionInfoUsernameContract=%d sessionInfoUsernameAttemptedCount=%lu sessionInfoUsernameNilCount=%lu sessionInfoUsernameStringCount=%lu sessionInfoUsernameNonStringCount=%lu sessionInfoUsernameEmptyCount=%lu sessionInfoUsernameLength1To16Count=%lu sessionInfoUsernameLength17To32Count=%lu sessionInfoUsernameLength33To64Count=%lu sessionInfoUsernameLength65To128Count=%lu sessionInfoUsernameLength129OrMoreCount=%lu usernameValueLogged=0 usernameDisplayed=0 usernamePersisted=0 usernameTransmitted=0 exceptionCount=%lu sessionCountSafetyLimit=%u enumeratedReportedCount=1 primaryListStructuralFilter=1 isChatSessionDiagnosticOnly=1 nonemptyVisibleInventory=%d maximumClassChainDepth=8 main=1 privateInvocation=1 objectClassRead=1 signatureRead=1 visibilityValueRead=1 contactObjectRead=1 usernameValueRead=1 contentCaptured=0 snapshotPublished=0 navigationMutated=0",
          defaultCenterReturned, contextExactClass, contextClassChain,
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
    NSLog(@"[MeiFlow] quick-reply-unread-probe event=inventory-completed signatureMatches=%d visibleSessions=%lu invocationAttempts=%lu valuesRead=%lu positiveSessions=%lu negativeValues=%lu exceptions=%lu stateTransmitted=%d unreadCountsLogged=0 identityLogged=0 contentCaptured=0",
          unreadCountSignatureMatches,
          (unsigned long)visiblePrimarySessionCount,
          (unsigned long)unreadInvocationAttemptCount,
          (unsigned long)unreadValueReadCount,
          (unsigned long)unreadPositiveCount,
          (unsigned long)unreadNegativeValueCount,
          (unsigned long)unreadExceptionCount,
          identityMappingComplete);
    NSLog(@"[MeiFlow] quick-reply-session-inventory event=rebind-handoff candidates=%lu enumerationComplete=%d nonemptyVisibleInventory=%d identityMappingComplete=%d activationContextContract=%d navigationAnchor=%d managerProxyAnchor=%d shortSignature=%d fullSignature=%d identityLogged=0 nicknameLogged=0 avatarBytesLogged=0 contentCaptured=0",
          (unsigned long)rebindCandidates.count, enumerationComplete,
          nonemptyVisibleInventory, identityMappingComplete,
          activationContextContract,
          activationNavigationController != nil,
          logicManagerService != nil,
          logicShortSignatureMatches,
          logicFullSignatureMatches);
    if (identityMappingComplete && activationContextContract) {
        self.invocationFinished = YES;
    } else {
        [self scheduleInventoryAttempt:attempt + 1
                                 delay:MFInventoryRetryDelay
                                reason:identityMappingComplete ?
            @"activation-context-not-ready" :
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
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(
        DISPATCH_TIME_NOW,
        (int64_t)(MAX(0.0, delay) * NSEC_PER_SEC)),
        dispatch_get_main_queue(), ^{
        [weakSelf runInventoryAttempt:attempt];
    });
    NSLog(@"[MeiFlow] quick-reply-session-inventory event=attempt-scheduled attempt=%lu delayMs=%lu reason=%@ maximumAttempts=%lu enumerateReportedCount=1 primaryListStructuralFilter=1 isChatSessionDiagnosticOnly=1 sessionCountSafetyLimit=%u main=1 privateInvocation=0 objectClassRead=0 identityRead=0 contentCaptured=0",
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
    [self scheduleInventoryAttempt:0
                             delay:MFInventoryInitialDelay
                            reason:@"wechat-process-started"];
}

@end
