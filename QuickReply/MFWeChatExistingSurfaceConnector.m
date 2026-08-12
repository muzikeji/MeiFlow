#import "MFWeChatExistingSurfaceConnector.h"
#import "MFWeChatQuickReplyPassiveNavigationProbe.h"

#import <UIKit/UIKit.h>
#import <dlfcn.h>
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
static NSString * const MFQRConnectorContactClassName = @"CContact";
static NSString * const MFQRConnectorListControllerClassName =
    @"NewMainFrameViewController";
static NSString * const MFQRConnectorChatControllerClassName =
    @"BaseMsgContentViewController";
static NSString * const MFQRConnectorShortSelectorName =
    @"PushLogicControllerByContact:navigationController:animated:jumpToLocationNode:";
static NSString * const MFQRConnectorSixSelectorName =
    @"PushLogicControllerByContact:navigationController:animated:jumpToLocationNode:reuse:extraInfo:";
static const char * const MFQRConnectorShortTypes = "v44@0:8@16@24B32@36";
static const char * const MFQRConnectorSixTypes =
    "v56@0:8@16@24B32@36B44@48";
static NSUInteger const MFQRConnectorShortArgumentCount = 6;
static NSUInteger const MFQRConnectorSixArgumentCount = 8;
static uintptr_t const MFQRConnectorShortOffset = 0x3d68c58;
static uintptr_t const MFQRConnectorSixOffset = 0x3d69744;
static NSTimeInterval const MFQRConnectorSettledDelay = 0.45;
static NSInteger const MFQRConnectorListStackCount = 1;
static NSInteger const MFQRConnectorChatStackCount = 2;

typedef NS_ENUM(NSUInteger, MFQRConnectorSourceMode) {
    MFQRConnectorSourceModeInvalid = 0,
    MFQRConnectorSourceModeListPush
};

typedef void (*MFQRConnectorShortIMP)(id, SEL, id, id, BOOL, id);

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
        case MFQRConnectorSourceModeInvalid:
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
          navigationController:(id)navigationController
                    completion:
        (MFWeChatExistingSurfaceActivationCompletion)completion {
    if (!NSThread.isMainThread) {
        __weak typeof(self) weakSelf = self;
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf activateTargetContact:targetContact
                             currentContact:currentContact
                                     manager:manager
                        navigationController:navigationController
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
    BOOL commonIdentityMatches = MFQRConnectorHostMatches() &&
        managerClass != Nil && object_getClass(manager) == managerClass &&
        contactClass != Nil && object_getClass(targetContact) == contactClass &&
        navigation != nil && root != nil && rootIsList &&
        window != nil && scene != nil;
    BOOL listPushMatches = commonIdentityMatches &&
        stackCount == MFQRConnectorListStackCount && root == top && topIsList;
    // Chat-to-chat requires a private pop followed by a private push. UIKit
    // stack restoration cannot prove WeChat's internal active-session state,
    // so this mode is intentionally fail-closed until device evidence exists.
    MFQRConnectorSourceMode sourceMode = listPushMatches ?
        MFQRConnectorSourceModeListPush : MFQRConnectorSourceModeInvalid;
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
    MFWeChatQuickReplyPassiveNavigationProbe *passiveProbe =
        [MFWeChatQuickReplyPassiveNavigationProbe sharedProbe];
    BOOL fullHookMatches =
        [passiveProbe isD1FullNavigationHookCurrentlyAdmitted];
    BOOL preflightAccepted = sourceMode != MFQRConnectorSourceModeInvalid &&
        shortMatches && sixMatches && fullHookMatches;
    @try {
        NSLog(@"[MeiFlow] quick-reply-existing-surface event=preflight sourceMode=%@ accepted=%d stack=%ld rootIsList=%d topIsList=%d topIsChat=%d commonIdentity=%d shortContract=%d sixContract=%d fullHookAdmission=%d contentCaptured=0 identityLogged=0",
              MFQRConnectorSourceModeName(sourceMode),
              preflightAccepted,
              (long)stackCount,
              rootIsList,
              topIsList,
              topIsChat,
              commonIdentityMatches,
              shortMatches,
              sixMatches,
              fullHookMatches);
    } @catch (__unused NSException *exception) {
    }
    if (!preflightAccepted) {
        [self finishCompletion:completion
                      accepted:NO
                        reason:@"pre-invocation-contract"];
        return;
    }

    uint64_t beforeSequence = passiveProbe.latestFullNavigationSequence;
    IMP shortImplementation = method_getImplementation(shortMethod);
    SEL shortSelector = NSSelectorFromString(MFQRConnectorShortSelectorName);
    BOOL returned = NO;
    BOOL threwException = NO;
    atomic_store_explicit(&MFQRConnectorInvocationInProgress,
                          YES,
                          memory_order_release);
    @try {
        ((MFQRConnectorShortIMP)(void *)shortImplementation)(
            manager,
            shortSelector,
            targetContact,
            navigation,
            YES,
            nil
        );
        returned = YES;
    } @catch (__unused NSException *exception) {
        threwException = YES;
    } @finally {
        atomic_store_explicit(&MFQRConnectorInvocationInProgress,
                              NO,
                              memory_order_release);
    }
    uint64_t expectedSequence = beforeSequence + 1;
    uint64_t returnedSequence = passiveProbe.latestFullNavigationSequence;
    if (!returned || threwException || returnedSequence != expectedSequence) {
        @try {
            NSLog(@"[MeiFlow] quick-reply-existing-surface event=invoke-failed restored=0 contentCaptured=0 identityLogged=0");
        } @catch (__unused NSException *exception) {
        }
        [self finishCompletion:completion
                      accepted:NO
                        reason:@"native-call-not-observed"];
        return;
    }
    __weak typeof(self) weakSelf = self;
    __weak id weakManager = manager;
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
        BOOL accepted = weakManager != nil && weakTarget != nil &&
            settledNavigation != nil && settledWindow == weakWindow &&
            settledScene == weakScene && settledRoot == weakRoot &&
            settledStackCount == MFQRConnectorChatStackCount &&
            settledRootIsList && settledTopIsChat &&
            settledTop != nil && settledTop != weakTop &&
            passiveProbe.latestFullNavigationSequence == expectedSequence;
        BOOL sequenceMatched =
            passiveProbe.latestFullNavigationSequence == expectedSequence;
        @try {
            NSLog(@"[MeiFlow] quick-reply-existing-surface event=settled sourceMode=%@ accepted=%d stack=%ld sameRoot=%d sameWindow=%d sameScene=%d topChanged=%d rootIsList=%d topIsChat=%d sequenceMatched=%d rollbackAttempted=%d restored=%d contentCaptured=0 identityLogged=0",
                  MFQRConnectorSourceModeName(sourceMode),
                  accepted,
                  (long)settledStackCount,
                  settledRoot == weakRoot,
                  settledWindow == weakWindow,
                  settledScene == weakScene,
                  settledTop != nil && settledTop != weakTop,
                  settledRootIsList,
                  settledTopIsChat,
                  sequenceMatched,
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
