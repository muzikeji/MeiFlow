#import "../Shared/MFQuickReplyVisibleSurface.h"
#import "../../Runtime/MFVerboseLogging.h"
#import "../Shared/MFQuickReplyLimits.h"
#import "MFWeChatSourceRelativeRouter.h"
#import "MFWeChatIdentityReader.h"

#import "../Shared/MFQuickReplyPlatform.h"
#import "MFWeChatSourceRelativeRoutePolicy.h"

#import <UIKit/UIKit.h>
#import <dlfcn.h>
#import <objc/message.h>
#import <objc/runtime.h>
#include <stdlib.h>
#include <string.h>
#if __has_feature(ptrauth_calls)
#import <ptrauth.h>
#endif

static NSString * const MFWeChatSourceRouteSelectorName =
    @"PushOtherBaseMsgControllerByContact:navigationController:animated:";
static NSTimeInterval const MFWeChatSourceRouteTimeout =
    MFQuickReplyActivationSettleSeconds;
// A Scene that is still becoming foreground is waited for, not refused.
static NSTimeInterval const MFWeChatSourceRouteReadyRetryInterval = 0.1;
static NSUInteger const MFWeChatSourceRouteReadyMaximumRetries = 15;

typedef void (*MFWeChatSourcePushIMP)(id, SEL, id, id, BOOL);
static const void *MFWeChatSourceNormalizedIMP(IMP implementation) {
#if __has_feature(ptrauth_calls)
    return ptrauth_strip((const void *)implementation,
                         ptrauth_key_function_pointer);
#else
    return (const void *)implementation;
#endif
}

@interface MFWeChatSourceRouteTransaction : NSObject
@property (nonatomic, copy) NSString *processGeneration;
@property (nonatomic, copy) NSString *targetOpaqueHandle;
@property (nonatomic, strong) id targetContact;
@property (nonatomic, copy, nullable) NSString *targetUsername;
@property (nonatomic, weak) UIViewController *sourceController;
@property (nonatomic, strong, nullable) UIViewController *targetController;
@property (nonatomic, weak) UINavigationController *navigation;
@property (nonatomic, weak) UIWindow *window;
@property (nonatomic, weak) UIWindowScene *scene;
@property (nonatomic, assign) NSUInteger sourceStackCount;
@property (nonatomic, copy)
    NSArray<UIViewController *> *sourceStackSnapshot;
@property (nonatomic, assign) BOOL nativeInvocationReturned;
@property (nonatomic, assign) BOOL nestedRoute;
@property (nonatomic, assign) BOOL compactionScheduled;
@property (nonatomic, strong, nullable)
    MFWeChatSourceRouteTransaction *parentReturnTransaction;
@property (nonatomic, copy, nullable)
    MFWeChatSourceRelativeRouteCompletion completion;
@end

@implementation MFWeChatSourceRouteTransaction
@end

@interface MFWeChatSourceRelativeRouter ()
@property (nonatomic, assign) BOOL controllerObserverReady;
@property (nonatomic, copy, nullable) NSString *currentProcessGeneration;
@property (nonatomic, strong, nullable)
    MFWeChatSourceRouteTransaction *pendingTransaction;
@property (nonatomic, strong, nullable)
    MFWeChatSourceRouteTransaction *returnTransaction;
- (void)scheduleNestedCompactionForTransaction:
        (MFWeChatSourceRouteTransaction *)transaction
                             appearingController:
        (UIViewController *)appearingController;
@end

static BOOL MFWeChatSignatureMatches(
    id receiver,
    NSString *selectorName,
    const char *returnType,
    const char * const *argumentTypes,
    NSUInteger argumentCount
) {
    if (receiver == nil || selectorName.length == 0) {
        return NO;
    }
    NSMethodSignature *signature = nil;
    @try {
        signature = [receiver methodSignatureForSelector:
            NSSelectorFromString(selectorName)];
    } @catch (__unused NSException *exception) {
        return NO;
    }
    if (signature == nil || signature.numberOfArguments != argumentCount ||
        strcmp(signature.methodReturnType, returnType) != 0) {
        return NO;
    }
    for (NSUInteger index = 0; index < argumentCount; index += 1) {
        const char *actual = [signature getArgumentTypeAtIndex:index];
        if (actual == NULL || strcmp(actual, argumentTypes[index]) != 0) {
            return NO;
        }
    }
    return YES;
}

static BOOL MFWeChatPushOtherSignatureMatches(id managerProxy) {
    const char *arguments[] = {"@", ":", "@", "@", "B"};
    return MFWeChatSignatureMatches(
        managerProxy, MFWeChatSourceRouteSelectorName,
        "v", arguments, 5);
}

static const NSUInteger MFWeChatSourceCapabilityMaximumAttempts = 4;
static NSUInteger MFWeChatSourceCapabilityRetryCount;
static BOOL MFWeChatSourceCapabilityAdmitted;

static BOOL MFWeChatDirectPushOtherCapability(void) {
    if (MFWeChatSourceCapabilityAdmitted) {
        return YES;
    }
    if (MFWeChatSourceCapabilityRetryCount >=
            MFWeChatSourceCapabilityMaximumAttempts) {
        return NO;
    }
    MFWeChatSourceCapabilityRetryCount += 1;
    Class managerClass = NSClassFromString(@"MMMsgLogicManager");
    SEL selector = NSSelectorFromString(MFWeChatSourceRouteSelectorName);
    unsigned int methodCount = 0;
    Method *methods = managerClass == Nil ? NULL :
        class_copyMethodList(managerClass, &methodCount);
    Method directMethod = NULL;
    for (unsigned int index = 0; index < methodCount; index += 1) {
        if (method_getName(methods[index]) == selector) {
            directMethod = methods[index];
            break;
        }
    }
    free(methods);
    const char *types = directMethod == NULL ? NULL :
        method_getTypeEncoding(directMethod);
    IMP implementation = directMethod == NULL ? NULL :
        method_getImplementation(directMethod);
    Dl_info info = {0};
    NSString *imageName = @"";
    if (implementation != NULL &&
        dladdr(MFWeChatSourceNormalizedIMP(implementation), &info) != 0 &&
        info.dli_fname != NULL) {
        imageName = [[NSString stringWithUTF8String:info.dli_fname]
            lastPathComponent];
    }
    MFWeChatSourceCapabilityAdmitted = directMethod != NULL &&
        method_getNumberOfArguments(directMethod) == 5 &&
        types != NULL && strcmp(types, "v36@0:8@16@24B32") == 0 &&
        [imageName isEqualToString:@"WeChat"];
    NSLog(@"[MeiFlow] wechat-source-route event=capability attempt=%lu admitted=%d classAvailable=%d directMethod=%d argumentCount=%u typesMatch=%d imageMatch=%d capabilityRetry=%d capabilityAttempts=%lu maxAttempts=%lu versionRead=0 offsetGated=0 selectorInvoked=0 identityLogged=0 contentCaptured=0",
          (unsigned long)MFWeChatSourceCapabilityRetryCount,
          MFWeChatSourceCapabilityAdmitted, managerClass != Nil,
          directMethod != NULL, directMethod == NULL ? 0 :
            method_getNumberOfArguments(directMethod),
          types != NULL && strcmp(types, "v36@0:8@16@24B32") == 0,
          [imageName isEqualToString:@"WeChat"],
          !MFWeChatSourceCapabilityAdmitted,
          (unsigned long)MFWeChatSourceCapabilityRetryCount,
          (unsigned long)MFWeChatSourceCapabilityMaximumAttempts);
    return MFWeChatSourceCapabilityAdmitted;
}

static UIViewController *MFWeChatCurrentVisibleController(void) {
    return MFQuickReplyCurrentVisibleController();
}

static BOOL MFWeChatContactMatchesTarget(id contact,
                                         id targetContact,
                                         NSString *targetUsername) {
    if (contact == targetContact && contact != nil) {
        return YES;
    }
    NSString *visibleUsername = MFWeChatIdentityUsernameForContact(contact);
    return visibleUsername.length > 0 && targetUsername.length > 0 &&
        [visibleUsername isEqualToString:targetUsername];
}

static BOOL MFWeChatStackHasIdentityPrefix(
    NSArray<UIViewController *> *stack,
    NSArray<UIViewController *> *prefix
) {
    if (![stack isKindOfClass:NSArray.class] ||
        ![prefix isKindOfClass:NSArray.class] ||
        stack.count < prefix.count) {
        return NO;
    }
    for (NSUInteger index = 0; index < prefix.count; index += 1) {
        if (stack[index] != prefix[index]) {
            return NO;
        }
    }
    return YES;
}

@implementation MFWeChatSourceRelativeRouter

+ (instancetype)sharedRouter {
    static MFWeChatSourceRelativeRouter *router;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        router = [MFWeChatSourceRelativeRouter new];
    });
    return router;
}

- (void)setControllerObserverReady:(BOOL)ready {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self setControllerObserverReady:ready];
        });
        return;
    }
    _controllerObserverReady = ready;
}

- (BOOL)isRouteReadyForManagerProxy:(id)managerProxy {
    if (!NSThread.isMainThread || !self.controllerObserverReady ||
        !MFQuickReplyCurrentProcessMatchesPlatform(
            MFQuickReplyPlatformWeChat) ||
        !MFWeChatDirectPushOtherCapability()) {
        return NO;
    }
    Class wrapperClass = NSClassFromString(@"MMServiceWrapper");
    return wrapperClass != Nil && managerProxy != nil &&
        object_getClass(managerProxy) == wrapperClass &&
        MFWeChatPushOtherSignatureMatches(managerProxy);
}

- (void)activateOpaqueHandle:(NSString *)opaqueHandle
           processGeneration:(NSString *)processGeneration
                     contact:(id)targetContact
                managerProxy:(id)managerProxy
                  completion:
        (MFWeChatSourceRelativeRouteCompletion)completion {
    [self activateOpaqueHandle:opaqueHandle
             processGeneration:processGeneration
                       contact:targetContact
                  managerProxy:managerProxy
                       attempt:0
                    completion:completion];
}

- (void)activateOpaqueHandle:(NSString *)opaqueHandle
           processGeneration:(NSString *)processGeneration
                     contact:(id)targetContact
                managerProxy:(id)managerProxy
                     attempt:(NSUInteger)attempt
                  completion:
        (MFWeChatSourceRelativeRouteCompletion)completion {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self activateOpaqueHandle:opaqueHandle
                     processGeneration:processGeneration
                               contact:targetContact
                          managerProxy:managerProxy
                               attempt:attempt
                            completion:completion];
        });
        return;
    }
    if (completion == nil) {
        return;
    }
    BOOL handleValid = [[NSUUID alloc]
        initWithUUIDString:opaqueHandle] != nil;
    BOOL generationValid = [[NSUUID alloc]
        initWithUUIDString:processGeneration] != nil;
    if (!handleValid || !generationValid) {
        completion(NO, @"invalid-route-context");
        return;
    }

    UIViewController *visible = MFWeChatCurrentVisibleController();
    UINavigationController *navigation =
        [visible isKindOfClass:UINavigationController.class] ?
            (UINavigationController *)visible : visible.navigationController;
    UIViewController *source = navigation.topViewController;
    UIWindow *window = navigation.isViewLoaded ?
        navigation.viewIfLoaded.window : nil;
    UIWindowScene *scene = window.windowScene;
    Class contactClass = NSClassFromString(@"CContact");
    Class wrapperClass = NSClassFromString(@"MMServiceWrapper");
    NSArray<UIViewController *> *sourceStack =
        navigation.viewControllers ?: @[];
    // The target chat already on screen is the destination; pushing it again
    // would show nothing new and wait for an appearance that never comes.
    BOOL sourceContactExact = NO;
    id sourceContact = source == nil ? nil :
        MFWeChatIdentityContactForChatController(source, &sourceContactExact);
    if (self.pendingTransaction == nil && sourceContactExact &&
        MFWeChatContactMatchesTarget(sourceContact, targetContact,
            MFWeChatIdentityUsernameForContact(targetContact)) &&
        MFQuickReplyControllerIsSettledOnScreen(source)) {
        MFVerboseLog(@"[MeiFlow] wechat-source-route event=already-current pushOtherInvoked=0 identityLogged=0 contentCaptured=0");
        completion(YES, @"completed");
        return;
    }
    MFWeChatSourceRouteTransaction *activeReturn = self.returnTransaction;
    NSArray<UIViewController *> *originalPrefix =
        activeReturn.sourceStackSnapshot ?: @[];
    BOOL originalPrefixUnchanged =
        MFWeChatStackHasIdentityPrefix(sourceStack, originalPrefix);
    MFWeChatNestedRoutePreflightInput nestedPreflight = {
        .return_transaction_active = activeReturn != nil,
        .process_generation_matches = activeReturn != nil &&
            [activeReturn.processGeneration
                isEqualToString:processGeneration] &&
            [self.currentProcessGeneration
                isEqualToString:processGeneration],
        .visible_source_is_current_target = activeReturn != nil &&
            source == activeReturn.targetController && source == visible,
        .same_navigation = activeReturn != nil &&
            navigation == activeReturn.navigation,
        .same_window = activeReturn != nil &&
            window == activeReturn.window,
        .same_scene = activeReturn != nil && scene == activeReturn.scene,
        .source_stack_is_original_plus_one = activeReturn != nil &&
            sourceStack.count == activeReturn.sourceStackCount + 1,
        .original_prefix_unchanged = originalPrefixUnchanged,
        .current_target_is_navigation_top = activeReturn != nil &&
            navigation.topViewController == activeReturn.targetController,
        .target_is_different = activeReturn != nil &&
            ![activeReturn.targetOpaqueHandle isEqualToString:opaqueHandle],
    };
    BOOL nestedRouteEligible =
        MFWeChatNestedRoutePreflightAccepts(nestedPreflight);
    if (activeReturn != nil && !nestedRouteEligible &&
        self.pendingTransaction == nil) {
        // A return context that no longer describes the screen (the user moved
        // on, or WeChat rebuilt its stack) is dropped instead of refusing the
        // new conversation; the route then runs as a plain single push.
        self.returnTransaction = nil;
        activeReturn = nil;
        MFVerboseLog(@"[MeiFlow] wechat-source-route event=return-context-dropped reason=not-nested-eligible identityLogged=0 contentCaptured=0");
    }
    MFWeChatSourceRoutePreflightInput preflight = {
        .main_thread = NSThread.isMainThread,
        .host_matched = MFQuickReplyCurrentProcessMatchesPlatform(
            MFQuickReplyPlatformWeChat),
        .target_contact_exact = contactClass != Nil &&
            targetContact != nil && object_getClass(targetContact) == contactClass,
        .manager_proxy_exact = wrapperClass != Nil && managerProxy != nil &&
            object_getClass(managerProxy) == wrapperClass,
        .push_other_signature_exact =
            MFWeChatDirectPushOtherCapability() &&
            MFWeChatPushOtherSignatureMatches(managerProxy),
        .visible_navigation_present = navigation != nil && source == visible,
        .visible_window_present = window != nil,
        .foreground_scene = scene != nil &&
            scene.activationState == UISceneActivationStateForegroundActive,
        .controller_observer_ready = self.controllerObserverReady,
        .request_in_flight = self.pendingTransaction != nil,
        .return_transaction_active = self.returnTransaction != nil,
        .nested_route_eligible = nestedRouteEligible,
    };
    BOOL ready = MFWeChatSourceRoutePreflightAccepts(preflight);
    MFVerboseLog(@"[MeiFlow] wechat-source-route event=preflight ready=%d requestInFlight=%d returnTransactionActive=%d nestedRouteEligible=%d nestedSourceCurrentTarget=%d nestedPrefixUnchanged=%d managerExact=%d selectorExact=%d sourceVisible=%d navigationPresent=%d windowPresent=%d foregroundScene=%d observerReady=%d sourceClass=%@ sourceStack=%lu versionRead=0 rootResetInvoked=0 listSelectionInvoked=0 shortInvoked=0 fullInvoked=0 logicCacheMutated=0 identityLogged=0 contentCaptured=0",
          ready, preflight.request_in_flight,
          preflight.return_transaction_active,
          nestedRouteEligible,
          nestedPreflight.visible_source_is_current_target,
          originalPrefixUnchanged,
          preflight.manager_proxy_exact,
          preflight.push_other_signature_exact,
          source == visible, navigation != nil, window != nil,
          preflight.foreground_scene, self.controllerObserverReady,
          source == nil ? @"" : NSStringFromClass(source.class),
          (unsigned long)navigation.viewControllers.count);
    if (!ready) {
        NSString *reason = self.pendingTransaction != nil ?
            @"request-in-flight" :
            (self.returnTransaction != nil ? @"return-context-active" :
                @"not-ready");
        if ([reason isEqualToString:@"not-ready"] &&
            attempt < MFWeChatSourceRouteReadyMaximumRetries) {
            __weak typeof(self) weakSelf = self;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                (int64_t)(MFWeChatSourceRouteReadyRetryInterval * NSEC_PER_SEC)),
                dispatch_get_main_queue(), ^{
                [weakSelf activateOpaqueHandle:opaqueHandle
                             processGeneration:processGeneration
                                       contact:targetContact
                                  managerProxy:managerProxy
                                       attempt:attempt + 1
                                    completion:completion];
            });
            return;
        }
        completion(NO, reason);
        return;
    }

    MFWeChatSourceRouteTransaction *transaction =
        [MFWeChatSourceRouteTransaction new];
    transaction.processGeneration = processGeneration;
    transaction.targetOpaqueHandle = opaqueHandle;
    transaction.targetContact = targetContact;
    transaction.targetUsername = MFWeChatIdentityUsernameForContact(targetContact);
    transaction.sourceController = source;
    transaction.navigation = navigation;
    transaction.window = window;
    transaction.scene = scene;
    transaction.sourceStackCount = sourceStack.count;
    transaction.sourceStackSnapshot = sourceStack;
    transaction.nestedRoute = nestedRouteEligible;
    transaction.parentReturnTransaction = nestedRouteEligible ?
        activeReturn : nil;
    transaction.completion = completion;
    self.currentProcessGeneration = processGeneration;
    self.pendingTransaction = transaction;

    @try {
        MFWeChatSourcePushIMP push =
            (MFWeChatSourcePushIMP)(void *)objc_msgSend;
        push(managerProxy,
             NSSelectorFromString(MFWeChatSourceRouteSelectorName),
             targetContact, navigation, YES);
        transaction.nativeInvocationReturned = YES;
        MFVerboseLog(@"[MeiFlow] wechat-source-route event=invoked nativeReturned=1 pushOtherInvoked=1 sourceStack=%lu nestedRoute=%d originalSourceStack=%lu rootResetInvoked=0 listSelectionInvoked=0 shortInvoked=0 fullInvoked=0 logicCacheMutated=0 identityLogged=0 contentCaptured=0",
              (unsigned long)transaction.sourceStackCount,
              transaction.nestedRoute,
              (unsigned long)(transaction.parentReturnTransaction == nil ?
                  transaction.sourceStackCount :
                  transaction.parentReturnTransaction.sourceStackCount));
    } @catch (__unused NSException *exception) {
        self.pendingTransaction = nil;
        transaction.completion = nil;
        completion(NO, @"native-failed");
        NSLog(@"[MeiFlow] wechat-source-route event=invoke-failed exceptionCaught=1 pushOtherInvoked=1 rootResetInvoked=0 listSelectionInvoked=0 shortInvoked=0 fullInvoked=0 logicCacheMutated=0 identityLogged=0 contentCaptured=0");
        return;
    }

    __weak typeof(self) weakSelf = self;
    __weak MFWeChatSourceRouteTransaction *weakTransaction = transaction;
    dispatch_after(dispatch_time(
        DISPATCH_TIME_NOW,
        (int64_t)(MFWeChatSourceRouteTimeout * NSEC_PER_SEC)),
        dispatch_get_main_queue(), ^{
        typeof(self) strongSelf = weakSelf;
        MFWeChatSourceRouteTransaction *pending = weakTransaction;
        if (strongSelf == nil || pending == nil ||
            strongSelf.pendingTransaction != pending) {
            return;
        }
        MFWeChatSourceRelativeRouteCompletion timedOut = pending.completion;
        pending.completion = nil;
        strongSelf.pendingTransaction = nil;
        if (timedOut != nil) {
            timedOut(NO, @"settle-timeout");
        }
        NSLog(@"[MeiFlow] wechat-source-route event=settle-timeout transactionCommitted=0 nestedRoute=%d parentReturnPreserved=%d navigationMutatedByRouter=0 identityLogged=0 contentCaptured=0",
              pending.nestedRoute,
              pending.parentReturnTransaction != nil &&
                  strongSelf.returnTransaction ==
                      pending.parentReturnTransaction);
    });
}

- (void)scheduleNestedCompactionForTransaction:
        (MFWeChatSourceRouteTransaction *)transaction
                             appearingController:
        (UIViewController *)appearingController {
    if (transaction == nil || !transaction.nestedRoute ||
        transaction.compactionScheduled ||
        self.pendingTransaction != transaction ||
        transaction.targetController != appearingController) {
        return;
    }
    transaction.compactionScheduled = YES;
    id<UIViewControllerTransitionCoordinator> transitionCoordinator =
        appearingController.transitionCoordinator;
    BOOL transitionAnimated = transitionCoordinator != nil &&
        transitionCoordinator.isAnimated;
    __weak typeof(self) weakSelf = self;
    __weak MFWeChatSourceRouteTransaction *weakTransaction = transaction;
    void (^performCompaction)(void) = ^{
        dispatch_async(dispatch_get_main_queue(), ^{
            typeof(self) strongSelf = weakSelf;
            MFWeChatSourceRouteTransaction *pending = weakTransaction;
            MFWeChatSourceRouteTransaction *parent =
                pending.parentReturnTransaction;
            if (strongSelf == nil || pending == nil || parent == nil ||
                strongSelf.pendingTransaction != pending ||
                strongSelf.returnTransaction != parent) {
                return;
            }
            UINavigationController *navigation = pending.navigation;
            UIWindow *currentWindow = navigation.isViewLoaded ?
                navigation.viewIfLoaded.window : nil;
            NSArray<UIViewController *> *originalStack =
                navigation.viewControllers ?: @[];
            NSArray<UIViewController *> *originalPrefix =
                parent.sourceStackSnapshot ?: @[];
            UIViewController *origin = parent.sourceController;
            UIViewController *previousTarget = parent.targetController;
            UIViewController *newTarget = pending.targetController;
            NSUInteger originIndex = origin == nil ? NSNotFound :
                [originalStack indexOfObjectIdenticalTo:origin];
            NSUInteger previousTargetIndex = previousTarget == nil ?
                NSNotFound :
                [originalStack indexOfObjectIdenticalTo:previousTarget];
            NSUInteger newTargetIndex = newTarget == nil ? NSNotFound :
                [originalStack indexOfObjectIdenticalTo:newTarget];
            MFWeChatNestedRouteCompactionInput input = {
                .nested_route = pending.nestedRoute,
                .process_generation_matches =
                    [pending.processGeneration
                        isEqualToString:parent.processGeneration] &&
                    [pending.processGeneration isEqualToString:
                        strongSelf.currentProcessGeneration],
                .same_navigation = navigation != nil &&
                    navigation == parent.navigation,
                .same_window = currentWindow != nil &&
                    currentWindow == pending.window &&
                    currentWindow == parent.window,
                .same_scene = currentWindow.windowScene != nil &&
                    currentWindow.windowScene == pending.scene &&
                    currentWindow.windowScene == parent.scene,
                .original_prefix_unchanged =
                    MFWeChatStackHasIdentityPrefix(
                        originalStack, originalPrefix),
                .controllers_distinct = origin != nil &&
                    previousTarget != nil && newTarget != nil &&
                    origin != previousTarget && origin != newTarget &&
                    previousTarget != newTarget,
                .original_prefix_count = originalPrefix.count,
                .current_stack_count = originalStack.count,
                .origin_index = originIndex,
                .previous_target_index = previousTargetIndex,
                .new_target_index = newTargetIndex,
            };
            MFWeChatNestedRouteCompactionDecision decision =
                MFWeChatNestedRouteCompactionDecisionMake(input);
            BOOL attempted = NO;
            BOOL accepted = NO;
            BOOL rollbackAttempted = NO;
            BOOL exceptionCaught = NO;
            if (decision.admitted) {
                NSMutableArray<UIViewController *> *compacted =
                    [originalStack mutableCopy];
                [compacted removeObjectAtIndex:decision.remove_index];
                attempted = YES;
                @try {
                    [UIView performWithoutAnimation:^{
                        [navigation setViewControllers:compacted animated:NO];
                        [navigation.view layoutIfNeeded];
                    }];
                    NSArray<UIViewController *> *settledStack =
                        navigation.viewControllers ?: @[];
                    accepted = settledStack.count ==
                            decision.expected_final_count &&
                        MFWeChatStackHasIdentityPrefix(
                            settledStack, originalPrefix) &&
                        navigation.topViewController == newTarget &&
                        [settledStack indexOfObjectIdenticalTo:
                            previousTarget] == NSNotFound &&
                        [settledStack indexOfObjectIdenticalTo:newTarget] ==
                            originalPrefix.count;
                    if (!accepted) {
                        rollbackAttempted = YES;
                        [navigation setViewControllers:originalStack
                                              animated:NO];
                    }
                } @catch (__unused NSException *exception) {
                    exceptionCaught = YES;
                    rollbackAttempted = YES;
                    @try {
                        [navigation setViewControllers:originalStack
                                              animated:NO];
                    } @catch (__unused NSException *rollbackException) {
                    }
                }
            }
            MFWeChatSourceRelativeRouteCompletion completion =
                pending.completion;
            pending.completion = nil;
            strongSelf.pendingTransaction = nil;
            if (accepted) {
                parent.targetOpaqueHandle = pending.targetOpaqueHandle;
                parent.targetContact = pending.targetContact;
                parent.targetUsername = pending.targetUsername;
                parent.targetController = newTarget;
            }
            MFVerboseLog(@"[MeiFlow] wechat-source-route event=nested-compaction admitted=%d attempted=%d accepted=%d rollbackAttempted=%d exceptionCaught=%d transitionCoordinatorPresent=%d transitionAnimated=%d originalStack=%lu finalStack=%lu originalPrefix=%lu previousDirectlyBelow=%d newTargetTop=%d parentReturnPreserved=%d navigationMutated=%d rootResetInvoked=0 listSelectionInvoked=0 identityLogged=0 contentCaptured=0",
                  decision.admitted, attempted, accepted,
                  rollbackAttempted, exceptionCaught,
                  transitionCoordinator != nil, transitionAnimated,
                  (unsigned long)originalStack.count,
                  (unsigned long)navigation.viewControllers.count,
                  (unsigned long)originalPrefix.count,
                  previousTargetIndex != NSNotFound &&
                      newTargetIndex != NSNotFound &&
                      previousTargetIndex + 1 == newTargetIndex,
                  navigation.topViewController == newTarget,
                  strongSelf.returnTransaction == parent,
                  accepted);
            if (completion != nil) {
                completion(accepted,
                    accepted ? @"completed" : @"compaction-failed");
            }
        });
    };
    if (transitionAnimated) {
        BOOL registered = [transitionCoordinator
            animateAlongsideTransition:nil
            completion:^(__unused
                id<UIViewControllerTransitionCoordinatorContext> context) {
                performCompaction();
            }];
        if (!registered) {
            performCompaction();
        }
    } else {
        performCompaction();
    }
}

- (void)observeViewControllerDidAppear:(id)controller {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self observeViewControllerDidAppear:controller];
        });
        return;
    }
    if (![controller isKindOfClass:UIViewController.class]) {
        return;
    }
    UIViewController *appearing = controller;
    MFWeChatSourceRouteTransaction *pending = self.pendingTransaction;
    if (pending != nil) {
        if (!pending.nativeInvocationReturned) {
            __weak typeof(self) weakSelf = self;
            dispatch_async(dispatch_get_main_queue(), ^{
                [weakSelf observeViewControllerDidAppear:appearing];
            });
            return;
        }
        BOOL contactContractExact = NO;
        id visibleContact = MFWeChatIdentityContactForChatController(
            appearing, &contactContractExact);
        UINavigationController *navigation = pending.navigation;
        UIWindow *currentWindow = navigation.isViewLoaded ?
            navigation.viewIfLoaded.window : nil;
        MFWeChatSourceRouteSettleInput settle = {
            .native_invocation_returned = pending.nativeInvocationReturned,
            .appearing_controller_is_pending_target =
                appearing != pending.sourceController,
            .target_contact_matches = contactContractExact &&
                MFWeChatContactMatchesTarget(
                    visibleContact, pending.targetContact,
                    pending.targetUsername),
            .same_navigation = navigation != nil &&
                appearing.navigationController == navigation,
            .same_window = currentWindow == pending.window,
            .same_scene = currentWindow.windowScene == pending.scene,
            .stack_incremented_by_one = navigation.viewControllers.count ==
                pending.sourceStackCount + 1,
            .target_is_navigation_top =
                navigation.topViewController == appearing,
            .target_in_window = appearing.isViewLoaded &&
                appearing.viewIfLoaded.window == pending.window,
        };
        BOOL exactSettle = MFWeChatSourceRouteSettleAccepts(settle);
        // The business goal is the target chat on screen. The exact stack shape
        // only decides whether the return / nested bookkeeping can be kept.
        BOOL onScreenSettle = !exactSettle &&
            settle.native_invocation_returned &&
            settle.appearing_controller_is_pending_target &&
            settle.target_contact_matches &&
            MFQuickReplyControllerIsSettledOnScreen(appearing);
        BOOL accepted = exactSettle || onScreenSettle;
        if (contactContractExact || appearing == pending.sourceController) {
            MFVerboseLog(@"[MeiFlow] wechat-source-route event=settle-observed accepted=%d targetController=%d targetContact=%d sameNavigation=%d sameWindow=%d sameScene=%d stackPlusOne=%d targetTop=%d targetInWindow=%d identityLogged=0 contentCaptured=0",
                  accepted,
                  settle.appearing_controller_is_pending_target,
                  settle.target_contact_matches, settle.same_navigation,
                  settle.same_window, settle.same_scene,
                  settle.stack_incremented_by_one,
                  settle.target_is_navigation_top,
                  settle.target_in_window);
        }
        if (onScreenSettle) {
            MFWeChatSourceRelativeRouteCompletion completion =
                pending.completion;
            pending.completion = nil;
            self.pendingTransaction = nil;
            self.returnTransaction = nil;
            if (completion != nil) {
                completion(YES, @"completed");
            }
            NSLog(@"[MeiFlow] wechat-source-route event=transaction-committed-on-screen stackShapeExact=0 returnContextKept=0 identityLogged=0 contentCaptured=0");
            return;
        }
        if (accepted) {
            pending.targetController = appearing;
            if (pending.nestedRoute) {
                [self scheduleNestedCompactionForTransaction:pending
                                         appearingController:appearing];
                MFVerboseLog(@"[MeiFlow] wechat-source-route event=nested-settled compactionScheduled=%d sourceStack=%lu targetStack=%lu parentReturnPreserved=%d identityLogged=0 contentCaptured=0",
                      pending.compactionScheduled,
                      (unsigned long)pending.sourceStackCount,
                      (unsigned long)navigation.viewControllers.count,
                      self.returnTransaction ==
                          pending.parentReturnTransaction);
                return;
            }
            MFWeChatSourceRelativeRouteCompletion completion =
                pending.completion;
            pending.completion = nil;
            self.pendingTransaction = nil;
            self.returnTransaction = pending;
            if (completion != nil) {
                completion(YES, @"completed");
            }
            NSLog(@"[MeiFlow] wechat-source-route event=transaction-committed sourceStack=%lu targetStack=%lu singleLayer=1 nestedActivationReady=1 identityLogged=0 contentCaptured=0",
                  (unsigned long)pending.sourceStackCount,
                  (unsigned long)navigation.viewControllers.count);
            return;
        }
    }

    MFWeChatSourceRouteTransaction *transaction = self.returnTransaction;
    if (transaction == nil) {
        return;
    }
    UINavigationController *navigation = transaction.navigation;
    UIWindow *currentWindow = navigation.isViewLoaded ?
        navigation.viewIfLoaded.window : nil;
    MFWeChatSourceRouteReturnInput returned = {
        .return_transaction_active = true,
        .process_generation_matches =
            [transaction.processGeneration
                isEqualToString:self.currentProcessGeneration],
        .appearing_controller_is_source =
            appearing == transaction.sourceController,
        .same_navigation = navigation != nil &&
            appearing.navigationController == navigation,
        .same_window = currentWindow == transaction.window,
        .same_scene = currentWindow.windowScene == transaction.scene,
        .source_stack_restored = navigation.viewControllers.count ==
            transaction.sourceStackCount,
        .source_is_navigation_top = navigation.topViewController ==
            transaction.sourceController,
        .target_absent_from_stack = transaction.targetController != nil &&
            ![navigation.viewControllers
                containsObject:transaction.targetController],
        .request_in_flight = self.pendingTransaction != nil,
    };
    BOOL consume = MFWeChatSourceRouteReturnConsumesTransaction(returned);
    if (appearing == transaction.sourceController ||
        appearing == transaction.targetController) {
        MFVerboseLog(@"[MeiFlow] wechat-source-route event=return-observed consume=%d sourceAppeared=%d sameNavigation=%d sameWindow=%d sameScene=%d sourceStackRestored=%d sourceTop=%d targetAbsent=%d requestInFlight=%d identityLogged=0 contentCaptured=0",
              consume, returned.appearing_controller_is_source,
              returned.same_navigation, returned.same_window,
              returned.same_scene, returned.source_stack_restored,
              returned.source_is_navigation_top,
              returned.target_absent_from_stack,
              returned.request_in_flight);
    }
    if (consume) {
        self.returnTransaction = nil;
        MFVerboseLog(@"[MeiFlow] wechat-source-route event=transaction-consumed nativeBackOwned=1 sourceRestored=1 nestedActivationUnblocked=1 managerMutation=0 identityLogged=0 contentCaptured=0");
    }
}

@end
