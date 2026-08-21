#import "MFWeChatExistingSurfaceConnector.h"
#import "MFWeChatQuickReplyPassiveNavigationProbe.h"

#import <UIKit/UIKit.h>
#import <dlfcn.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import <stdatomic.h>
#import <stdint.h>
#import <stdlib.h>
#import <string.h>

#if __has_feature(ptrauth_calls)
#import <ptrauth.h>
#endif

static NSString * const MFQRConnectorBundleIdentifier = @"com.tencent.xin";
static NSString * const MFQRConnectorVersion = @"8.0.75";
static NSString * const MFQRConnectorBuild = @"8.0.75.33";
static NSString * const MFQRConnectorManagerClassName = @"MMMsgLogicManager";
static NSString * const MFQRConnectorManagerProxyClassName =
    @"MMServiceWrapper";
static NSString * const MFQRConnectorContactClassName = @"CContact";
static NSString * const MFQRConnectorListControllerClassName =
    @"NewMainFrameViewController";
static NSString * const MFQRConnectorChatControllerClassName =
    @"BaseMsgContentViewController";
static NSString * const MFQRConnectorTopContactSelectorName = @"GetContact";
static NSString * const MFQRConnectorShortSelectorName =
    @"PushLogicControllerByContact:navigationController:animated:jumpToLocationNode:";
static NSString * const MFQRConnectorSixSelectorName =
    @"PushLogicControllerByContact:navigationController:animated:jumpToLocationNode:reuse:extraInfo:";
static NSString * const MFQRConnectorFullSelectorName =
    @"PushLogicControllerByContact:navigationController:animated:jumpToLocationNode:reuse:extraInfo:completion:";
static NSString * const MFQRConnectorOpenSelectorName =
    @"OpenMsgWindowByContact:jumpToLocationNode:reuse:extraInfo:completion:";
static NSString * const MFQRConnectorMethodSignatureSelectorName =
    @"methodSignatureForSelector:";
static const char * const MFQRConnectorShortTypes = "v44@0:8@16@24B32@36";
static const char * const MFQRConnectorSixTypes =
    "v56@0:8@16@24B32@36B44@48";
static const char * const MFQRConnectorMethodSignatureTypes = "@24@0:8:16";
static const char * const MFQRConnectorTopContactTypes = "@16@0:8";
static const char * const MFQRConnectorOpenTypes =
    "v52@0:8@16@24B32@36@?44";
static NSUInteger const MFQRConnectorShortArgumentCount = 6;
static NSUInteger const MFQRConnectorSixArgumentCount = 8;
static NSUInteger const MFQRConnectorMethodSignatureArgumentCount = 3;
static NSUInteger const MFQRConnectorTopContactArgumentCount = 2;
static NSUInteger const MFQRConnectorOpenArgumentCount = 7;
static uintptr_t const MFQRConnectorShortOffset = 0x3d68c58;
static uintptr_t const MFQRConnectorSixOffset = 0x3d69744;
static uintptr_t const MFQRConnectorMethodSignatureOffset = 0x15910728;
static uintptr_t const MFQRConnectorTopContactOffset = 0x30f4d8;
static uintptr_t const MFQRConnectorOpenOffset = 0x3d6a308;
static NSTimeInterval const MFQRConnectorSettledDelay = 0.45;
static NSInteger const MFQRConnectorListStackCount = 1;
static NSInteger const MFQRConnectorChatStackCount = 2;

typedef NS_ENUM(NSUInteger, MFQRConnectorSourceMode) {
    MFQRConnectorSourceModeInvalid = 0,
    MFQRConnectorSourceModeListPush,
    MFQRConnectorSourceModeChatPush
};

typedef NS_ENUM(NSUInteger, MFQRConnectorManagerRoute) {
    MFQRConnectorManagerRouteInvalid = 0,
    MFQRConnectorManagerRouteDirect,
    MFQRConnectorManagerRouteProxy
};

typedef void (*MFQRConnectorShortIMP)(id, SEL, id, id, BOOL, id);
typedef id _Nullable (*MFQRConnectorTopContactIMP)(id, SEL);
typedef NSMethodSignature * _Nullable
    (*MFQRConnectorMethodSignatureIMP)(id, SEL, SEL);

static _Atomic(BOOL) MFQRConnectorInvocationInProgress = NO;

@interface MFWeChatExistingSurfaceConnector ()

@property (nonatomic, assign) BOOL requestInFlight;
@property (nonatomic, assign) uint64_t requestGeneration;

@end


static BOOL MFQRConnectorHostMatches(void) {
    NSDictionary<NSString *, id> *info = NSBundle.mainBundle.infoDictionary;
    return [NSBundle.mainBundle.bundleIdentifier
                isEqualToString:MFQRConnectorBundleIdentifier] &&
        [info[@"CFBundleShortVersionString"] isEqual:MFQRConnectorVersion] &&
        [info[@"CFBundleVersion"] isEqual:MFQRConnectorBuild];
}

static Method MFQRConnectorUniqueDirectMethod(Class candidateClass,
                                               SEL selector) {
    if (candidateClass == Nil || selector == NULL) {
        return NULL;
    }
    unsigned int count = 0;
    Method *methods = class_copyMethodList(candidateClass, &count);
    Method found = NULL;
    for (unsigned int index = 0; index < count; index += 1) {
        if (method_getName(methods[index]) != selector) {
            continue;
        }
        if (found != NULL) {
            found = NULL;
            break;
        }
        found = methods[index];
    }
    free(methods);
    return found;
}

static Method MFQRConnectorFirstUniqueDirectMethodInHierarchy(
    Class candidateClass,
    SEL selector,
    Class *resultOwner
) {
    if (resultOwner != NULL) {
        *resultOwner = Nil;
    }
    for (Class current = candidateClass;
         current != Nil;
         current = class_getSuperclass(current)) {
        Method method = MFQRConnectorUniqueDirectMethod(current, selector);
        if (method == NULL) {
            continue;
        }
        if (resultOwner != NULL) {
            *resultOwner = current;
        }
        return method;
    }
    return NULL;
}

static const void *MFQRConnectorNormalizedImplementation(IMP implementation) {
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

static BOOL MFQRConnectorImplementationMatches(IMP implementation,
                                                uintptr_t expectedOffset) {
    const void *address =
        MFQRConnectorNormalizedImplementation(implementation);
    Dl_info info = {0};
    if (address == NULL || dladdr(address, &info) == 0 ||
        info.dli_fname == NULL || info.dli_fbase == NULL) {
        return NO;
    }
    NSString *path = [NSString stringWithUTF8String:info.dli_fname];
    uintptr_t resolved = (uintptr_t)address;
    uintptr_t base = (uintptr_t)info.dli_fbase;
    return [path.lastPathComponent isEqualToString:@"WeChat"] &&
        resolved >= base && resolved - base == expectedOffset;
}

static BOOL MFQRConnectorMethodMatches(Class managerClass,
                                       NSString *selectorName,
                                       const char *expectedTypes,
                                       NSUInteger expectedArgumentCount,
                                       uintptr_t expectedOffset,
                                       Method *resultMethod) {
    SEL selector = NSSelectorFromString(selectorName);
    Method method = MFQRConnectorUniqueDirectMethod(managerClass, selector);
    const char *types = method == NULL ? NULL : method_getTypeEncoding(method);
    IMP directImplementation = method == NULL ? NULL :
        method_getImplementation(method);
    IMP dispatchImplementation = managerClass == Nil ? NULL :
        class_getMethodImplementation(managerClass, selector);
    BOOL matches = managerClass != Nil && selector != NULL &&
        method != NULL && types != NULL &&
        strcmp(types, expectedTypes) == 0 &&
        method_getNumberOfArguments(method) == expectedArgumentCount &&
        directImplementation != NULL &&
        dispatchImplementation == directImplementation &&
        MFQRConnectorImplementationMatches(directImplementation,
                                            expectedOffset);
    if (resultMethod != NULL) {
        *resultMethod = matches ? method : NULL;
    }
    return matches;
}

static BOOL MFQRConnectorTopContactMethodMatches(
    id controller,
    Class expectedOwner,
    Method *resultMethod,
    Class *resultOwner
) {
    Class runtimeClass = controller == nil ? Nil : object_getClass(controller);
    SEL selector = NSSelectorFromString(MFQRConnectorTopContactSelectorName);
    Class owner = Nil;
    Method method = MFQRConnectorFirstUniqueDirectMethodInHierarchy(
        runtimeClass, selector, &owner);
    const char *types = method == NULL ? NULL : method_getTypeEncoding(method);
    IMP directImplementation = method == NULL ? NULL :
        method_getImplementation(method);
    IMP dispatchImplementation = runtimeClass == Nil ? NULL :
        class_getMethodImplementation(runtimeClass, selector);
    BOOL matches = runtimeClass != Nil && expectedOwner != Nil &&
        selector != NULL && method != NULL && owner == expectedOwner &&
        types != NULL && strcmp(types, MFQRConnectorTopContactTypes) == 0 &&
        method_getNumberOfArguments(method) ==
            MFQRConnectorTopContactArgumentCount &&
        directImplementation != NULL &&
        dispatchImplementation == directImplementation &&
        MFQRConnectorImplementationMatches(directImplementation,
                                            MFQRConnectorTopContactOffset);
    if (resultMethod != NULL) {
        *resultMethod = matches ? method : NULL;
    }
    if (resultOwner != NULL) {
        *resultOwner = owner;
    }
    return matches;
}

static BOOL MFQRConnectorMethodSignatureMatches(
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
        const char *actualType = [signature getArgumentTypeAtIndex:index];
        if (actualType == NULL || argumentTypes[index] == NULL ||
            strcmp(actualType, argumentTypes[index]) != 0) {
            return NO;
        }
    }
    return YES;
}

static UINavigationController *MFQRConnectorNavigation(id object) {
    return [object isKindOfClass:UINavigationController.class] ? object : nil;
}

static UIWindow *MFQRConnectorWindow(UINavigationController *navigation) {
    @try {
        return navigation.isViewLoaded ? navigation.viewIfLoaded.window : nil;
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

static NSString *MFQRConnectorSourceModeName(
    MFQRConnectorSourceMode sourceMode
) {
    switch (sourceMode) {
        case MFQRConnectorSourceModeListPush:
            return @"list-push";
        case MFQRConnectorSourceModeChatPush:
            return @"chat-push";
        case MFQRConnectorSourceModeInvalid:
            return @"invalid";
    }
    return @"invalid";
}

static NSString *MFQRConnectorManagerRouteName(
    MFQRConnectorManagerRoute route
) {
    switch (route) {
        case MFQRConnectorManagerRouteDirect:
            return @"direct-manager-imp";
        case MFQRConnectorManagerRouteProxy:
            return @"proxy-forwarding";
        case MFQRConnectorManagerRouteInvalid:
            return @"invalid";
    }
    return @"invalid";
}

@implementation MFWeChatExistingSurfaceConnector

+ (instancetype)sharedConnector {
    static MFWeChatExistingSurfaceConnector *connector;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        connector = [MFWeChatExistingSurfaceConnector new];
    });
    return connector;
}

+ (BOOL)isInvocationInProgress {
    return atomic_load_explicit(&MFQRConnectorInvocationInProgress,
                                memory_order_acquire);
}

- (NSDictionary<NSString *, NSNumber *> *)diagnosticContractSnapshotForManager:
            (id)manager
                                                      listManagerProxy:
            (id)listManagerProxy {
    Class managerClass = NSClassFromString(MFQRConnectorManagerClassName);
    Class proxyClass = NSClassFromString(
        MFQRConnectorManagerProxyClassName);
    BOOL shortContract = MFQRConnectorMethodMatches(
        managerClass, MFQRConnectorShortSelectorName,
        MFQRConnectorShortTypes, MFQRConnectorShortArgumentCount,
        MFQRConnectorShortOffset, NULL);
    BOOL sixContract = MFQRConnectorMethodMatches(
        managerClass, MFQRConnectorSixSelectorName,
        MFQRConnectorSixTypes, MFQRConnectorSixArgumentCount,
        MFQRConnectorSixOffset, NULL);
    BOOL openContract = MFQRConnectorMethodMatches(
        managerClass, MFQRConnectorOpenSelectorName,
        MFQRConnectorOpenTypes, MFQRConnectorOpenArgumentCount,
        MFQRConnectorOpenOffset, NULL);
    Method methodSignatureMethod = NULL;
    BOOL methodSignatureContract = MFQRConnectorMethodMatches(
        proxyClass, MFQRConnectorMethodSignatureSelectorName,
        MFQRConnectorMethodSignatureTypes,
        MFQRConnectorMethodSignatureArgumentCount,
        MFQRConnectorMethodSignatureOffset, &methodSignatureMethod);
    id proxy = proxyClass != Nil && manager != nil &&
        object_getClass(manager) == proxyClass ? manager :
        (proxyClass != Nil && listManagerProxy != nil &&
         object_getClass(listManagerProxy) == proxyClass ?
            listManagerProxy : nil);
    BOOL proxyShortSignature = NO;
    BOOL proxyFullSignature = NO;
    if (proxy != nil && methodSignatureContract) {
        @try {
            IMP implementation = method_getImplementation(
                methodSignatureMethod);
            SEL methodSignatureSelector = NSSelectorFromString(
                MFQRConnectorMethodSignatureSelectorName);
            NSMethodSignature *shortSignature =
                ((MFQRConnectorMethodSignatureIMP)(void *)implementation)(
                    proxy, methodSignatureSelector,
                    NSSelectorFromString(MFQRConnectorShortSelectorName));
            NSMethodSignature *fullSignature =
                ((MFQRConnectorMethodSignatureIMP)(void *)implementation)(
                    proxy, methodSignatureSelector,
                    NSSelectorFromString(MFQRConnectorFullSelectorName));
            const char *shortArguments[] = {"@", ":", "@", "@", "B", "@"};
            const char *fullArguments[] = {
                "@", ":", "@", "@", "B", "@", "B", "@", "@?"
            };
            proxyShortSignature = MFQRConnectorMethodSignatureMatches(
                shortSignature, "v", 6, shortArguments);
            proxyFullSignature = MFQRConnectorMethodSignatureMatches(
                fullSignature, "v", 9, fullArguments);
        } @catch (__unused NSException *exception) {
            proxyShortSignature = NO;
            proxyFullSignature = NO;
        }
    }
    BOOL fullHookAdmission = [[MFWeChatQuickReplyPassiveNavigationProbe
        sharedProbe] isD1FullNavigationHookCurrentlyAdmitted];
    return @{
        @"hostMatched": @(MFQRConnectorHostMatches()),
        @"managerPresent": @(manager != nil),
        @"listManagerPresent": @(listManagerProxy != nil),
        @"proxyPresent": @(proxy != nil),
        @"shortContract": @(shortContract),
        @"sixContract": @(sixContract),
        @"openContract": @(openContract),
        @"methodSignatureContract": @(methodSignatureContract),
        @"proxyShortSignature": @(proxyShortSignature),
        @"proxyFullSignature": @(proxyFullSignature),
        @"fullHookAdmission": @(fullHookAdmission),
        @"navigationInvoked": @NO
    };
}

- (void)finishCompletion:(MFWeChatExistingSurfaceActivationCompletion)completion
                 accepted:(BOOL)accepted
                   reason:(NSString *)reason {
    NSParameterAssert(NSThread.isMainThread);
    self.requestInFlight = NO;
    if (completion != nil) {
        completion(accepted, reason ?: @"unknown");
    }
}

- (void)activateTargetContact:(id)targetContact
               currentContact:(id)currentContact
                       manager:(id)manager
              listManagerProxy:(id)listManagerProxy
          navigationController:(id)navigationController
                identityMatcher:
        (MFWeChatExistingSurfaceContactIdentityMatcher)identityMatcher
                    completion:
        (MFWeChatExistingSurfaceActivationCompletion)completion {
    if (!NSThread.isMainThread) {
        __weak typeof(self) weakSelf = self;
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf activateTargetContact:targetContact
                             currentContact:currentContact
                                     manager:manager
                           listManagerProxy:listManagerProxy
                        navigationController:navigationController
                              identityMatcher:identityMatcher
                                  completion:completion];
        });
        return;
    }
    if (self.requestInFlight) {
        if (completion != nil) {
            completion(NO, @"request-in-flight");
        }
        return;
    }
    self.requestInFlight = YES;
    self.requestGeneration += 1;
    uint64_t generation = self.requestGeneration;

    Class managerClass = NSClassFromString(MFQRConnectorManagerClassName);
    Class managerProxyClass = NSClassFromString(
        MFQRConnectorManagerProxyClassName);
    Class contactClass = NSClassFromString(MFQRConnectorContactClassName);
    Class listClass = NSClassFromString(
        MFQRConnectorListControllerClassName);
    Class chatClass = NSClassFromString(
        MFQRConnectorChatControllerClassName);
    UINavigationController *navigation =
        MFQRConnectorNavigation(navigationController);
    UIViewController *root = navigation.viewControllers.firstObject;
    UIViewController *top = navigation.topViewController;
    UIWindow *window = MFQRConnectorWindow(navigation);
    UIWindowScene *scene = window.windowScene;
    NSInteger stackCount = navigation.viewControllers.count;
    BOOL rootIsList = listClass != Nil && [root isKindOfClass:listClass];
    BOOL topIsList = listClass != Nil && [top isKindOfClass:listClass];
    BOOL topIsChat = chatClass != Nil && [top isKindOfClass:chatClass];
    BOOL directManagerIdentity = managerClass != Nil && manager != nil &&
        object_getClass(manager) == managerClass;
    BOOL proxyManagerIdentity = managerProxyClass != Nil && manager != nil &&
        object_getClass(manager) == managerProxyClass;
    BOOL listManagerProxyIdentity = managerProxyClass != Nil &&
        listManagerProxy != nil &&
        object_getClass(listManagerProxy) == managerProxyClass;
    BOOL commonIdentityMatches = MFQRConnectorHostMatches() &&
        contactClass != Nil && object_getClass(targetContact) == contactClass &&
        navigation != nil && root != nil && rootIsList &&
        window != nil && scene != nil;
    BOOL listPushMatches = commonIdentityMatches &&
        (directManagerIdentity || proxyManagerIdentity) &&
        stackCount == MFQRConnectorListStackCount && root == top && topIsList;
    // Chat replacement reuses the device-verified root-reset + list proxy
    // route. Both contacts remain exact, distinct current-generation values;
    // the visible top is verified below by pointer or exact stable identity.
    BOOL chatPushMatches = commonIdentityMatches && directManagerIdentity &&
        stackCount == MFQRConnectorChatStackCount && root != top &&
        topIsChat && currentContact != nil &&
        object_getClass(currentContact) == contactClass &&
        currentContact != targetContact;
    MFQRConnectorSourceMode sourceMode = listPushMatches ?
        MFQRConnectorSourceModeListPush :
        (chatPushMatches ? MFQRConnectorSourceModeChatPush :
                           MFQRConnectorSourceModeInvalid);
    SEL topContactSelector = NSSelectorFromString(
        MFQRConnectorTopContactSelectorName);
    Class topRuntimeClass = object_getClass(top);
    Class topContactOwner = Nil;
    Method topContactMethod = NULL;
    BOOL topContactContract = NO;
    BOOL currentTopContactRead = NO;
    BOOL currentTopContactMatches = NO;
    BOOL currentTopContactIdentityContract = NO;
    BOOL currentTopContactIdentityMatches = NO;
    BOOL currentTopContactEquivalent = NO;
    BOOL currentTopContactException = NO;
    if (sourceMode == MFQRConnectorSourceModeChatPush) {
        topContactContract = MFQRConnectorTopContactMethodMatches(
            top, chatClass, &topContactMethod, &topContactOwner);
        const char *topContactTypes = topContactMethod == NULL ? NULL :
            method_getTypeEncoding(topContactMethod);
        IMP topContactImplementation = topContactMethod == NULL ? NULL :
            method_getImplementation(topContactMethod);
        IMP topContactDispatchImplementation = topRuntimeClass == Nil ? NULL :
            class_getMethodImplementation(topRuntimeClass, topContactSelector);
        const void *topContactAddress =
            MFQRConnectorNormalizedImplementation(topContactImplementation);
        Dl_info topContactInfo = {0};
        BOOL topContactLocationResolved = topContactAddress != NULL &&
            dladdr(topContactAddress, &topContactInfo) != 0 &&
            topContactInfo.dli_fname != NULL &&
            topContactInfo.dli_fbase != NULL &&
            (uintptr_t)topContactAddress >=
                (uintptr_t)topContactInfo.dli_fbase;
        NSString *topContactImage = @"";
        uintptr_t topContactOffset = 0;
        if (topContactLocationResolved) {
            NSString *path = [NSString
                stringWithUTF8String:topContactInfo.dli_fname];
            topContactImage = path.lastPathComponent ?: @"";
            topContactOffset = (uintptr_t)topContactAddress -
                (uintptr_t)topContactInfo.dli_fbase;
        }
        if (topContactContract) {
            @try {
                id actualCurrentContact =
                    ((MFQRConnectorTopContactIMP)(void *)
                        topContactImplementation)(top, topContactSelector);
                currentTopContactRead = YES;
                currentTopContactMatches =
                    actualCurrentContact == currentContact;
                if (identityMatcher != nil && actualCurrentContact != nil &&
                    currentContact != nil) {
                    currentTopContactIdentityMatches = identityMatcher(
                        actualCurrentContact,
                        currentContact,
                        &currentTopContactIdentityContract
                    );
                }
                currentTopContactEquivalent = currentTopContactMatches ||
                    (currentTopContactIdentityContract &&
                     currentTopContactIdentityMatches);
            } @catch (__unused NSException *exception) {
                currentTopContactException = YES;
            }
        }
        @try {
            NSLog(@"[MeiFlow] quick-reply-existing-surface event=top-contact-contract sourceMode=chat-push selector=%@ topClass=%@ methodAvailable=%d owner=%@ ownerIsBaseChat=%d types=%s argumentCount=%u directDispatch=%d implementationImage=%@ implementationOffset=0x%llx locationResolved=%d contract=%d getterRead=%d currentContactMatches=%d currentContactIdentityContract=%d currentContactIdentityMatches=%d currentContactEquivalent=%d identityAffectsAdmission=1 getterException=%d privateInvocation=%d fieldRead=0 contentCaptured=0 identityLogged=0",
                  MFQRConnectorTopContactSelectorName,
                  NSStringFromClass(topRuntimeClass) ?: @"",
                  topContactMethod != NULL,
                  NSStringFromClass(topContactOwner) ?: @"",
                  topContactOwner == chatClass,
                  topContactTypes ?: "",
                  topContactMethod == NULL ? 0 :
                      method_getNumberOfArguments(topContactMethod),
                  topContactImplementation != NULL &&
                      topContactDispatchImplementation ==
                          topContactImplementation,
                  topContactImage,
                  (unsigned long long)topContactOffset,
                  topContactLocationResolved,
                  topContactContract,
                  currentTopContactRead,
                  currentTopContactMatches,
                  currentTopContactIdentityContract,
                  currentTopContactIdentityMatches,
                  currentTopContactEquivalent,
                  currentTopContactException,
                  currentTopContactRead);
        } @catch (__unused NSException *exception) {
        }
    }
    SEL shortSelector = NSSelectorFromString(MFQRConnectorShortSelectorName);
    Method shortMethod = NULL;
    BOOL shortMatches = MFQRConnectorMethodMatches(
        managerClass,
        MFQRConnectorShortSelectorName,
        MFQRConnectorShortTypes,
        MFQRConnectorShortArgumentCount,
        MFQRConnectorShortOffset,
        &shortMethod
    );
    BOOL sixMatches = MFQRConnectorMethodMatches(
        managerClass,
        MFQRConnectorSixSelectorName,
        MFQRConnectorSixTypes,
        MFQRConnectorSixArgumentCount,
        MFQRConnectorSixOffset,
        NULL
    );
    BOOL openMatches = MFQRConnectorMethodMatches(
        managerClass,
        MFQRConnectorOpenSelectorName,
        MFQRConnectorOpenTypes,
        MFQRConnectorOpenArgumentCount,
        MFQRConnectorOpenOffset,
        NULL
    );
    Method methodSignatureMethod = NULL;
    BOOL methodSignatureContract = MFQRConnectorMethodMatches(
        managerProxyClass,
        MFQRConnectorMethodSignatureSelectorName,
        MFQRConnectorMethodSignatureTypes,
        MFQRConnectorMethodSignatureArgumentCount,
        MFQRConnectorMethodSignatureOffset,
        &methodSignatureMethod
    );
    BOOL proxyShortSignatureMatches = NO;
    BOOL proxyFullSignatureMatches = NO;
    id proxyInvocationManager = sourceMode ==
        MFQRConnectorSourceModeChatPush ? listManagerProxy : manager;
    BOOL proxyInvocationManagerIdentity = managerProxyClass != Nil &&
        proxyInvocationManager != nil &&
        object_getClass(proxyInvocationManager) == managerProxyClass;
    if (proxyInvocationManagerIdentity && methodSignatureContract) {
        SEL methodSignatureSelector = NSSelectorFromString(
            MFQRConnectorMethodSignatureSelectorName);
        SEL fullSelector = NSSelectorFromString(
            MFQRConnectorFullSelectorName);
        IMP methodSignatureImplementation =
            method_getImplementation(methodSignatureMethod);
        @try {
            NSMethodSignature *shortSignature =
                ((MFQRConnectorMethodSignatureIMP)(void *)
                    methodSignatureImplementation)(proxyInvocationManager,
                        methodSignatureSelector, shortSelector);
            NSMethodSignature *fullSignature =
                ((MFQRConnectorMethodSignatureIMP)(void *)
                    methodSignatureImplementation)(proxyInvocationManager,
                        methodSignatureSelector, fullSelector);
            const char *shortArgumentTypes[] =
                {"@", ":", "@", "@", "B", "@"};
            const char *fullArgumentTypes[] =
                {"@", ":", "@", "@", "B", "@", "B", "@", "@?"};
            proxyShortSignatureMatches = MFQRConnectorMethodSignatureMatches(
                shortSignature, "v", 6, shortArgumentTypes);
            proxyFullSignatureMatches = MFQRConnectorMethodSignatureMatches(
                fullSignature, "v", 9, fullArgumentTypes);
        } @catch (__unused NSException *exception) {
            proxyShortSignatureMatches = NO;
            proxyFullSignatureMatches = NO;
        }
    }
    MFQRConnectorManagerRoute managerRoute = directManagerIdentity ?
        MFQRConnectorManagerRouteDirect :
        (proxyManagerIdentity ? MFQRConnectorManagerRouteProxy :
                                MFQRConnectorManagerRouteInvalid);
    MFWeChatQuickReplyPassiveNavigationProbe *passiveProbe =
        [MFWeChatQuickReplyPassiveNavigationProbe sharedProbe];
    uint64_t beforeSequence = passiveProbe.latestFullNavigationSequence;
    BOOL currentContactObserved = currentContact == nil ||
        [passiveProbe isContact:currentContact
            observedForFullNavigationSequence:beforeSequence];
    BOOL fullHookMatches =
        [passiveProbe isD1FullNavigationHookCurrentlyAdmitted];
    BOOL directListRouteContract = sourceMode ==
        MFQRConnectorSourceModeListPush && managerRoute ==
        MFQRConnectorManagerRouteDirect && shortMatches && sixMatches;
    BOOL directChatRouteContract = sourceMode ==
        MFQRConnectorSourceModeChatPush && managerRoute ==
        MFQRConnectorManagerRouteDirect && shortMatches && sixMatches &&
        listManagerProxyIdentity &&
        methodSignatureContract && proxyShortSignatureMatches &&
        proxyFullSignatureMatches && topContactContract &&
        currentTopContactRead && currentTopContactEquivalent &&
        !currentTopContactException;
    BOOL proxyListRouteContract = sourceMode ==
        MFQRConnectorSourceModeListPush && managerRoute ==
        MFQRConnectorManagerRouteProxy && methodSignatureContract &&
        proxyShortSignatureMatches && proxyFullSignatureMatches;
    BOOL preflightAccepted = sourceMode != MFQRConnectorSourceModeInvalid &&
        (directListRouteContract || directChatRouteContract ||
         proxyListRouteContract) && fullHookMatches;
    @try {
        NSLog(@"[MeiFlow] quick-reply-existing-surface event=preflight sourceMode=%@ managerRoute=%@ accepted=%d stack=%ld rootIsList=%d topIsList=%d topIsChat=%d commonIdentity=%d directManager=%d proxyManager=%d listProxyManager=%d currentContactObserved=%d currentObservationAffectsAdmission=0 currentTopContactMatches=%d currentTopContactEquivalent=%d shortContract=%d sixContract=%d openContract=%d topContactContract=%d proxyMethodSignatureContract=%d proxyShortSignature=%d proxyFullSignature=%d fullHookAdmission=%d contentCaptured=0 identityLogged=0",
              MFQRConnectorSourceModeName(sourceMode),
              MFQRConnectorManagerRouteName(managerRoute),
              preflightAccepted,
              (long)stackCount,
              rootIsList,
              topIsList,
              topIsChat,
              commonIdentityMatches,
              directManagerIdentity,
              proxyManagerIdentity,
              listManagerProxyIdentity,
              currentContactObserved,
              currentTopContactMatches,
              currentTopContactEquivalent,
              shortMatches,
              sixMatches,
              openMatches,
              topContactContract,
              methodSignatureContract,
              proxyShortSignatureMatches,
              proxyFullSignatureMatches,
              fullHookMatches);
    } @catch (__unused NSException *exception) {
    }
    if (!preflightAccepted) {
        [self finishCompletion:completion
                      accepted:NO
                        reason:@"pre-invocation-contract"];
        return;
    }

    IMP shortImplementation = shortMethod == NULL ? NULL :
        method_getImplementation(shortMethod);
    BOOL rootResetAttempted = NO;
    __block BOOL rootResetMatched = NO;
    __block BOOL chatProxyCallAttempted = NO;
    NSUInteger poppedControllerCount = 0;
    __block BOOL returned = NO;
    BOOL threwException = NO;
    atomic_store_explicit(&MFQRConnectorInvocationInProgress,
                          YES,
                          memory_order_release);
    @try {
        if (sourceMode == MFQRConnectorSourceModeChatPush) {
            rootResetAttempted = YES;
            __block NSArray<UIViewController *> *poppedControllers = nil;
            [UIView performWithoutAnimation:^{
                poppedControllers =
                    [navigation popToRootViewControllerAnimated:NO];
                UIWindow *resetWindow = MFQRConnectorWindow(navigation);
                rootResetMatched = poppedControllers.count == 1 &&
                    poppedControllers.firstObject == top &&
                    navigation.viewControllers.count ==
                        MFQRConnectorListStackCount &&
                    navigation.viewControllers.firstObject == root &&
                    navigation.topViewController == root && rootIsList &&
                    resetWindow == window && resetWindow.windowScene == scene;
                if (rootResetMatched) {
                    chatProxyCallAttempted = YES;
                    ((MFQRConnectorShortIMP)(void *)objc_msgSend)(
                        listManagerProxy, shortSelector, targetContact,
                        navigation, NO, nil);
                    returned = YES;
                }
            }];
            poppedControllerCount = poppedControllers.count;
        } else if (managerRoute == MFQRConnectorManagerRouteProxy) {
            ((MFQRConnectorShortIMP)(void *)objc_msgSend)(
                manager, shortSelector, targetContact, navigation, YES, nil);
        } else {
            ((MFQRConnectorShortIMP)(void *)shortImplementation)(
                manager, shortSelector, targetContact, navigation, YES, nil);
        }
        if (sourceMode != MFQRConnectorSourceModeChatPush) {
            returned = YES;
        }
    } @catch (__unused NSException *exception) {
        threwException = YES;
    } @finally {
        atomic_store_explicit(&MFQRConnectorInvocationInProgress,
                              NO,
                              memory_order_release);
    }
    uint64_t expectedSequence = beforeSequence + 1;
    uint64_t returnedSequence = passiveProbe.latestFullNavigationSequence;
    BOOL returnedTargetObserved =
        [passiveProbe isContact:targetContact
            observedForFullNavigationSequence:expectedSequence];
    BOOL returnedSequenceMatched = returnedSequence == expectedSequence;
    if (sourceMode == MFQRConnectorSourceModeChatPush) {
        @try {
            NSLog(@"[MeiFlow] quick-reply-existing-surface event=root-reset sourceMode=chat-push attempted=%d matched=%d poppedCount=%lu chatProxyCallAttempted=%d stackAfterInvocation=%ld sameRoot=%d sameWindow=%d sameScene=%d topIsChat=%d animationsSuppressed=1 rollbackAttempted=0 contentCaptured=0 identityLogged=0",
                  rootResetAttempted,
                  rootResetMatched,
                  (unsigned long)poppedControllerCount,
                  chatProxyCallAttempted,
                  (long)navigation.viewControllers.count,
                  navigation.viewControllers.firstObject == root,
                  MFQRConnectorWindow(navigation) == window,
                  MFQRConnectorWindow(navigation).windowScene == scene,
                  chatClass != Nil &&
                      [navigation.topViewController isKindOfClass:chatClass]);
        } @catch (__unused NSException *exception) {
        }
    }
    if (!returned || threwException || returnedSequence != expectedSequence ||
        !returnedTargetObserved) {
        @try {
            NSLog(@"[MeiFlow] quick-reply-existing-surface event=invoke-failed sourceMode=%@ rootResetAttempted=%d rootResetMatched=%d chatProxyCallAttempted=%d returned=%d threwException=%d beforeSequence=%llu expectedSequence=%llu returnedSequence=%llu sequenceMatched=%d targetObserved=%d restored=0 exceptionDetailsLogged=0 contentCaptured=0 identityLogged=0",
                  MFQRConnectorSourceModeName(sourceMode),
                  rootResetAttempted,
                  rootResetMatched,
                  chatProxyCallAttempted,
                  returned,
                  threwException,
                  (unsigned long long)beforeSequence,
                  (unsigned long long)expectedSequence,
                  (unsigned long long)returnedSequence,
                  returnedSequenceMatched,
                  returnedTargetObserved);
        } @catch (__unused NSException *exception) {
        }
        [self finishCompletion:completion
                      accepted:NO
                        reason:@"native-call-not-observed"];
        return;
    }
    __weak typeof(self) weakSelf = self;
    __weak id weakManager = manager;
    __weak id weakListManagerProxy = listManagerProxy;
    __weak id weakTarget = targetContact;
    __weak UINavigationController *weakNavigation = navigation;
    __weak UIWindow *weakWindow = window;
    __weak UIWindowScene *weakScene = scene;
    __weak UIViewController *weakRoot = root;
    __weak UIViewController *weakTop = top;
    dispatch_after(dispatch_time(
        DISPATCH_TIME_NOW,
        (int64_t)(MFQRConnectorSettledDelay * NSEC_PER_SEC)),
        dispatch_get_main_queue(), ^{
        typeof(self) strongSelf = weakSelf;
        if (strongSelf == nil || !strongSelf.requestInFlight ||
            strongSelf.requestGeneration != generation) {
            return;
        }
        UINavigationController *settledNavigation = weakNavigation;
        UIViewController *settledRoot =
            settledNavigation.viewControllers.firstObject;
        UIViewController *settledTop =
            settledNavigation.topViewController;
        UIWindow *settledWindow = MFQRConnectorWindow(settledNavigation);
        UIWindowScene *settledScene = settledWindow.windowScene;
        NSInteger settledStackCount =
            settledNavigation.viewControllers.count;
        BOOL settledRootIsList =
            listClass != Nil && [settledRoot isKindOfClass:listClass];
        BOOL settledTopIsChat =
            chatClass != Nil && [settledTop isKindOfClass:chatClass];
        Method settledTopContactMethod = NULL;
        BOOL settledTopContactContract = sourceMode ==
            MFQRConnectorSourceModeChatPush &&
            MFQRConnectorTopContactMethodMatches(
                settledTop, chatClass, &settledTopContactMethod, NULL);
        BOOL settledTopContactRead = NO;
        BOOL settledTopContactMatches = NO;
        BOOL settledTopContactIdentityContract = NO;
        BOOL settledTopContactIdentityMatches = NO;
        BOOL settledTopContactEquivalent = NO;
        BOOL settledTopContactException = NO;
        if (settledTopContactContract) {
            @try {
                IMP settledTopContactImplementation =
                    method_getImplementation(settledTopContactMethod);
                id settledContact =
                    ((MFQRConnectorTopContactIMP)(void *)
                        settledTopContactImplementation)(
                            settledTop, topContactSelector);
                settledTopContactRead = YES;
                settledTopContactMatches = settledContact == weakTarget;
                if (identityMatcher != nil && settledContact != nil &&
                    weakTarget != nil) {
                    settledTopContactIdentityMatches = identityMatcher(
                        settledContact,
                        weakTarget,
                        &settledTopContactIdentityContract
                    );
                }
                settledTopContactEquivalent = settledTopContactMatches ||
                    (settledTopContactIdentityContract &&
                     settledTopContactIdentityMatches);
            } @catch (__unused NSException *exception) {
                settledTopContactException = YES;
            }
        }
        BOOL topChanged = settledTop != nil && settledTop != weakTop;
        BOOL modePostcondition = sourceMode ==
            MFQRConnectorSourceModeListPush ? topChanged :
            (topChanged && settledTopContactContract && settledTopContactRead &&
             settledTopContactEquivalent && !settledTopContactException);
        BOOL managerPostcondition = weakManager != nil &&
            (sourceMode != MFQRConnectorSourceModeChatPush ||
             weakListManagerProxy != nil);
        BOOL accepted = managerPostcondition && weakTarget != nil &&
            settledNavigation != nil && settledWindow == weakWindow &&
            settledScene == weakScene && settledRoot == weakRoot &&
            settledStackCount == MFQRConnectorChatStackCount &&
            settledRootIsList && settledTopIsChat &&
            settledTop != nil && modePostcondition &&
            passiveProbe.latestFullNavigationSequence == expectedSequence &&
            [passiveProbe isContact:weakTarget
                observedForFullNavigationSequence:expectedSequence];
        BOOL sequenceMatched =
            passiveProbe.latestFullNavigationSequence == expectedSequence;
        BOOL targetObserved = [passiveProbe isContact:weakTarget
            observedForFullNavigationSequence:expectedSequence];
        @try {
            NSLog(@"[MeiFlow] quick-reply-existing-surface event=settled sourceMode=%@ accepted=%d stack=%ld sameRoot=%d sameWindow=%d sameScene=%d topChanged=%d rootIsList=%d topIsChat=%d topContactContract=%d topContactRead=%d topContactMatches=%d topContactIdentityContract=%d topContactIdentityMatches=%d topContactEquivalent=%d identityAffectsAcceptance=1 topContactException=%d sequenceMatched=%d targetObserved=%d rollbackAttempted=%d restored=%d contentCaptured=0 identityLogged=0",
                  MFQRConnectorSourceModeName(sourceMode),
                  accepted,
                  (long)settledStackCount,
                  settledRoot == weakRoot,
                  settledWindow == weakWindow,
                  settledScene == weakScene,
                  topChanged,
                  settledRootIsList,
                  settledTopIsChat,
                  settledTopContactContract,
                  settledTopContactRead,
                  settledTopContactMatches,
                  settledTopContactIdentityContract,
                  settledTopContactIdentityMatches,
                  settledTopContactEquivalent,
                  settledTopContactException,
                  sequenceMatched,
                  targetObserved,
                  0,
                  0);
        } @catch (__unused NSException *exception) {
        }
        [strongSelf finishCompletion:completion
                             accepted:accepted
                               reason:accepted ? @"settled" :
                                   @"settled-contract"];
    });
}

@end
