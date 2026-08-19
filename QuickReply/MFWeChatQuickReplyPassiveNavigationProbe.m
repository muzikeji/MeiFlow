#import "MFWeChatQuickReplyPassiveNavigationProbe.h"
#import "MFWeChatConversationAdapter.h"
#import "MFWeChatExistingSurfaceConnector.h"
#import "MFWeChatOneShotActivationProbe.h"

#import <UIKit/UIKit.h>
#import <dlfcn.h>
#import <objc/runtime.h>
#import <os/lock.h>
#import <stdatomic.h>
#import <stdint.h>
#import <stdlib.h>
#import <string.h>

#if __has_feature(ptrauth_calls)
#import <ptrauth.h>
#endif

#if __has_include(<substrate.h>)
#import <substrate.h>
#else
extern void MSHookMessageEx(Class _class,
                            SEL message,
                            IMP hook,
                            IMP *old);
#endif

static NSString * const MFQRWeChatBundleIdentifier = @"com.tencent.xin";
static NSString * const MFQRWeChatVersion = @"8.0.75";
static NSString * const MFQRWeChatBuild = @"8.0.75.33";
static NSString * const MFQRLogicManagerClassName = @"MMMsgLogicManager";
static NSString * const MFQRPushSelectorName =
    @"PushLogicControllerByContact:navigationController:animated:jumpToLocationNode:reuse:extraInfo:completion:";
static const char * const MFQRPushExpectedTypes =
    "v64@0:8@16@24B32@36B44@48@?56";
static NSUInteger const MFQRPushExpectedArgumentCount = 9;
static uintptr_t const MFQRPushExpectedImageOffset = 0x3d6976c;
static NSUInteger const MFQRHookInstallationMaximumAttempts = 12;
static NSTimeInterval const MFQRHookInstallationRetryDelay = 0.2;
static NSUInteger const MFQRMaximumNavigationEventCount = 32;
static NSUInteger const MFQRMaximumCallerEvidenceCount = 3;
static NSUInteger const MFQRMaximumActivationPreflightEventCount = 8;
static NSUInteger const MFQRMaximumObjectTokenCount = 256;
static NSTimeInterval const MFQRSettledObservationDelay = 0.45;

typedef void (*MFQRPushLogicControllerIMP)(id,
                                           SEL,
                                           id,
                                           id,
                                           BOOL,
                                           id,
                                           BOOL,
                                           id,
                                           id);

static _Atomic(MFQRPushLogicControllerIMP)
    MFQROriginalPushLogicController = NULL;
static _Atomic(uint64_t) MFQRNavigationSequence = 0;
static _Atomic(BOOL) MFQRNavigationSuppressionLogged = NO;
static _Atomic(BOOL) MFQRActivationPreflightSuppressionLogged = NO;
static _Thread_local NSUInteger MFQRNavigationDepth = 0;
static os_unfair_lock MFQRObjectTokenLock = OS_UNFAIR_LOCK_INIT;
static NSMapTable<id, NSString *> *MFQRObjectTokens;
static NSString *MFQRObjectTokenPrefix;
static NSUInteger MFQRNextObjectToken = 1;

@interface MFWeChatQuickReplyPassiveNavigationProbe ()

@property (nonatomic, assign) BOOL started;
@property (nonatomic, assign) BOOL hookInstalled;
@property (nonatomic, assign) BOOL hookInstallAttempted;
// Main-thread-only weak identity evidence for the most recent outer native
// navigation. It is never serialized or field-inspected.
@property (nonatomic, weak) id latestFullNavigationContact;
@property (nonatomic, assign) uint64_t latestFullNavigationContactSequence;

- (void)installHookIfContractMatchesAttempt:(NSUInteger)attempt;

@end


static NSString *MFQRClassName(id object) {
    Class runtimeClass = object == nil ? Nil : object_getClass(object);
    const char *name = runtimeClass == Nil ? NULL : class_getName(runtimeClass);
    return name == NULL ? @"" : [NSString stringWithUTF8String:name];
}

static NSString *MFQROpaqueObjectToken(id object) {
    if (object == nil) {
        return @"";
    }
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NSPointerFunctionsOptions keyOptions =
            NSPointerFunctionsWeakMemory |
            NSPointerFunctionsObjectPointerPersonality;
        MFQRObjectTokens = [[NSMapTable alloc]
            initWithKeyOptions:keyOptions
                  valueOptions:NSPointerFunctionsStrongMemory
                      capacity:32];
        MFQRObjectTokenPrefix = [NSString stringWithFormat:@"%08x",
            arc4random()];
    });
    os_unfair_lock_lock(&MFQRObjectTokenLock);
    NSString *token = nil;
    @try {
        token = [MFQRObjectTokens objectForKey:object];
        if (token == nil &&
            MFQRNextObjectToken <= MFQRMaximumObjectTokenCount) {
            token = [NSString stringWithFormat:@"o%@-%03lu",
                MFQRObjectTokenPrefix,
                (unsigned long)MFQRNextObjectToken];
            MFQRNextObjectToken += 1;
            [MFQRObjectTokens setObject:token forKey:object];
        }
    } @finally {
        os_unfair_lock_unlock(&MFQRObjectTokenLock);
    }
    return token ?: @"overflow";
}

static Class MFQRDirectMethodOwner(Class candidateClass, SEL selector) {
    for (Class current = candidateClass;
         current != Nil;
         current = class_getSuperclass(current)) {
        unsigned int methodCount = 0;
        Method *methods = class_copyMethodList(current, &methodCount);
        BOOL found = NO;
        for (unsigned int index = 0; index < methodCount; index += 1) {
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

static NSString *MFQRImplementationImage(IMP implementation) {
    const void *address = NULL;
#if __has_feature(ptrauth_calls)
    address = ptrauth_strip((const void *)implementation,
                            ptrauth_key_function_pointer);
#else
    address = (const void *)implementation;
#endif
    Dl_info imageInfo = {0};
    if (address == NULL ||
        dladdr(address, &imageInfo) == 0 ||
        imageInfo.dli_fname == NULL) {
        return @"";
    }
    NSString *path = [NSString stringWithUTF8String:imageInfo.dli_fname];
    return path.lastPathComponent ?: @"";
}

static uintptr_t MFQRImplementationImageOffset(IMP implementation) {
    const void *address = NULL;
#if __has_feature(ptrauth_calls)
    address = ptrauth_strip((const void *)implementation,
                            ptrauth_key_function_pointer);
#else
    address = (const void *)implementation;
#endif
    Dl_info imageInfo = {0};
    if (address == NULL ||
        dladdr(address, &imageInfo) == 0 ||
        imageInfo.dli_fbase == NULL ||
        (uintptr_t)address < (uintptr_t)imageInfo.dli_fbase) {
        return 0;
    }
    return (uintptr_t)address - (uintptr_t)imageInfo.dli_fbase;
}

static NSInteger MFQRNavigationStackCount(id navigationController) {
    if (!NSThread.isMainThread ||
        ![navigationController isKindOfClass:UINavigationController.class]) {
        return -1;
    }
    @try {
        return (NSInteger)((UINavigationController *)navigationController)
            .viewControllers.count;
    } @catch (__unused NSException *exception) {
        return -1;
    }
}

static NSDictionary<NSString *, id> *MFQRNavigationUISnapshot(
    id navigationController
) {
    if (!NSThread.isMainThread ||
        ![navigationController isKindOfClass:UINavigationController.class]) {
        return @{};
    }
    @try {
        UINavigationController *navigation = navigationController;
        UIViewController *top = navigation.topViewController;
        UIWindow *window = navigation.isViewLoaded ?
            navigation.viewIfLoaded.window : nil;
        UIWindowScene *scene = window.windowScene;
        return @{
            @"topClass": MFQRClassName(top),
            @"topToken": MFQROpaqueObjectToken(top),
            @"windowClass": MFQRClassName(window),
            @"windowToken": MFQROpaqueObjectToken(window),
            @"sceneClass": MFQRClassName(scene),
            @"sceneToken": MFQROpaqueObjectToken(scene)
        };
    } @catch (__unused NSException *exception) {
        return @{};
    }
}

static UIWindow *MFQRNavigationWindow(id navigationController) {
    if (!NSThread.isMainThread ||
        ![navigationController isKindOfClass:UINavigationController.class]) {
        return nil;
    }
    @try {
        UINavigationController *navigation = navigationController;
        return navigation.isViewLoaded ? navigation.viewIfLoaded.window : nil;
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

static NSDictionary<NSString *, id> *MFQRCallerSnapshot(
    void *callerReturnAddress
) {
    Dl_info callerInfo = {0};
    uintptr_t returnAddress = (uintptr_t)callerReturnAddress;
    if (callerReturnAddress == NULL ||
        dladdr(callerReturnAddress, &callerInfo) == 0 ||
        callerInfo.dli_fbase == NULL ||
        callerInfo.dli_fname == NULL ||
        returnAddress < (uintptr_t)callerInfo.dli_fbase) {
        return @{
            @"resolved": @NO,
            @"image": @"",
            @"imageMatchesHost": @NO,
            @"returnOffset": @0,
            @"candidateCallOffset": @0,
            @"candidateOffsetValid": @NO
        };
    }
    uint64_t returnOffset = (uint64_t)(
        returnAddress - (uintptr_t)callerInfo.dli_fbase);
    NSString *imagePath = [NSString stringWithUTF8String:
        callerInfo.dli_fname];
    NSString *imageName = imagePath.lastPathComponent ?: @"";
    BOOL candidateOffsetValid = returnOffset >= 4;
    return @{
        @"resolved": @YES,
        @"image": imageName,
        @"imageMatchesHost": @([imageName isEqualToString:@"WeChat"]),
        @"returnOffset": @(returnOffset),
        @"candidateCallOffset": @(candidateOffsetValid ?
            returnOffset - 4 : 0),
        @"candidateOffsetValid": @(candidateOffsetValid)
    };
}

static void MFQRLogNavigationObservation(uint64_t sequence,
                                         NSString *phase,
                                         BOOL mainThread,
                                         id manager,
                                         id contact,
                                         id navigationController,
                                         BOOL animated,
                                         id jumpNode,
                                         BOOL reuse,
                                         id extraInfo,
                                         id completion,
                                         NSInteger stackCount,
                                         BOOL originalReturned,
                                         BOOL diagnosticActivation,
                                         BOOL includeCallerEvidence,
                                         void *callerReturnAddress) {
    NSDictionary<NSString *, id> *uiSnapshot = mainThread ?
        MFQRNavigationUISnapshot(navigationController) : @{};
    NSDictionary<NSString *, id> *callerSnapshot = includeCallerEvidence ?
        MFQRCallerSnapshot(callerReturnAddress) : @{};
    NSLog(@"[MeiFlow] quick-reply-navigation-probe event=native-navigation phase=%@ sequence=%llu main=%d managerClass=%@ managerToken=%@ contactClass=%@ contactToken=%@ navigationClass=%@ navigationToken=%@ animated=%d jumpPresent=%d jumpClass=%@ reuse=%d extraInfoPresent=%d extraInfoClass=%@ completionPresent=%d completionClass=%@ stackCount=%ld topClass=%@ topToken=%@ windowClass=%@ windowToken=%@ sceneClass=%@ sceneToken=%@ originalReturned=%d diagnosticActivation=%d callerEvidenceIncluded=%d callerResolved=%d callerImage=%@ callerImageMatchesHost=%d callerReturnOffset=0x%llx callerCandidateCallOffset=0x%llx callerCandidateOffsetValid=%d observerOnly=1 fieldRead=0 contentCaptured=0",
          phase,
          (unsigned long long)sequence,
          mainThread,
          MFQRClassName(manager),
          MFQROpaqueObjectToken(manager),
          MFQRClassName(contact),
          MFQROpaqueObjectToken(contact),
          MFQRClassName(navigationController),
          MFQROpaqueObjectToken(navigationController),
          animated,
          jumpNode != nil,
          MFQRClassName(jumpNode),
          reuse,
          extraInfo != nil,
          MFQRClassName(extraInfo),
          completion != nil,
          MFQRClassName(completion),
          (long)stackCount,
          uiSnapshot[@"topClass"] ?: @"",
          uiSnapshot[@"topToken"] ?: @"",
          uiSnapshot[@"windowClass"] ?: @"",
          uiSnapshot[@"windowToken"] ?: @"",
          uiSnapshot[@"sceneClass"] ?: @"",
          uiSnapshot[@"sceneToken"] ?: @"",
          originalReturned,
          diagnosticActivation,
          includeCallerEvidence,
          [callerSnapshot[@"resolved"] boolValue],
          callerSnapshot[@"image"] ?: @"",
          [callerSnapshot[@"imageMatchesHost"] boolValue],
          [callerSnapshot[@"returnOffset"] unsignedLongLongValue],
          [callerSnapshot[@"candidateCallOffset"] unsignedLongLongValue],
          [callerSnapshot[@"candidateOffsetValid"] boolValue]);
}

static void MFQRLogSettledNavigationObservation(uint64_t sequence,
                                                 id navigationController) {
    NSDictionary<NSString *, id> *snapshot =
        MFQRNavigationUISnapshot(navigationController);
    NSLog(@"[MeiFlow] quick-reply-navigation-probe event=native-navigation phase=settled sequence=%llu main=1 navigationClass=%@ navigationToken=%@ stackCount=%ld topClass=%@ topToken=%@ windowClass=%@ windowToken=%@ sceneClass=%@ sceneToken=%@ observerOnly=1 fieldRead=0 contentCaptured=0",
          (unsigned long long)sequence,
          MFQRClassName(navigationController),
          MFQROpaqueObjectToken(navigationController),
          (long)MFQRNavigationStackCount(navigationController),
          snapshot[@"topClass"] ?: @"",
          snapshot[@"topToken"] ?: @"",
          snapshot[@"windowClass"] ?: @"",
          snapshot[@"windowToken"] ?: @"",
          snapshot[@"sceneClass"] ?: @"",
          snapshot[@"sceneToken"] ?: @"");
}

static void MFQRScheduleActivationPreflightObservation(
    uint64_t sequence,
    id manager,
    id contact,
    id navigationController,
    id jumpNode,
    id extraInfo,
    id completion
) {
    if (!NSThread.isMainThread) {
        return;
    }
    if (sequence > MFQRMaximumActivationPreflightEventCount) {
        if (!atomic_exchange_explicit(
                &MFQRActivationPreflightSuppressionLogged,
                YES,
                memory_order_relaxed)) {
            @try {
                NSLog(@"[MeiFlow] quick-reply-activation-preflight event=observation-suppressed maximum=%lu bounded=1 observerOnly=1 privateInvocation=0 fieldRead=0 contentCaptured=0 parameterReuseAuthorized=0 navigationMutated=0",
                      (unsigned long)
                          MFQRMaximumActivationPreflightEventCount);
            } @catch (__unused NSException *exception) {
            }
        }
        return;
    }

    BOOL managerPresent = manager != nil;
    BOOL contactPresent = contact != nil;
    BOOL navigationPresent = navigationController != nil;
    BOOL jumpPresent = jumpNode != nil;
    BOOL extraInfoPresent = extraInfo != nil;
    BOOL completionPresent = completion != nil;
    NSString *completionClass = MFQRClassName(completion);
    __weak id weakManager = manager;
    __weak id weakContact = contact;
    __weak id weakNavigationController = navigationController;
    __weak id weakJumpNode = jumpNode;
    __weak id weakExtraInfo = extraInfo;

    dispatch_after(dispatch_time(
        DISPATCH_TIME_NOW,
        (int64_t)(MFQRSettledObservationDelay * NSEC_PER_SEC)),
        dispatch_get_main_queue(), ^{
        @try {
            NSLog(@"[MeiFlow] quick-reply-activation-preflight event=parameter-lifetime phase=settled sequence=%llu delayMilliseconds=450 managerPresent=%d managerAlive=%d contactPresent=%d contactAlive=%d navigationPresent=%d navigationAlive=%d jumpPresent=%d jumpAlive=%d extraInfoPresent=%d extraInfoAlive=%d completionPresent=%d completionClass=%@ completionLifetimeObserved=0 completionCopied=0 completionInvoked=0 bounded=1 observerOnly=1 privateInvocation=0 fieldRead=0 parameterContentsRead=0 contentCaptured=0 parameterReuseAuthorized=0 navigationMutated=0",
                  (unsigned long long)sequence,
                  managerPresent,
                  weakManager != nil,
                  contactPresent,
                  weakContact != nil,
                  navigationPresent,
                  weakNavigationController != nil,
                  jumpPresent,
                  weakJumpNode != nil,
                  extraInfoPresent,
                  weakExtraInfo != nil,
                  completionPresent,
                  completionClass);
        } @catch (__unused NSException *exception) {
        }
    });
}

static __attribute__((noinline)) void MFQRHookPushLogicController(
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
    BOOL outermost = (MFQRNavigationDepth == 0);
    BOOL diagnosticActivation = outermost &&
        [[MFWeChatOneShotActivationProbe sharedProbe]
            isActivationInvocationInProgress];
    BOOL existingSurfaceActivation = outermost &&
        [MFWeChatExistingSurfaceConnector isInvocationInProgress];
    MFQRNavigationDepth += 1;
    uint64_t sequence = outermost ?
        atomic_fetch_add_explicit(&MFQRNavigationSequence,
                                  1,
                                  memory_order_relaxed) + 1 : 0;
    if (outermost) {
        MFWeChatQuickReplyPassiveNavigationProbe *probe =
            [MFWeChatQuickReplyPassiveNavigationProbe sharedProbe];
        [probe
            noteFullNavigationContact:contact
            sequence:sequence];
        [[MFWeChatOneShotActivationProbe sharedProbe]
            noteFullNavigationSequence:sequence
            diagnosticActivation:diagnosticActivation];
    }
    BOOL mainThread = NSThread.isMainThread;
    NSInteger beforeStackCount = mainThread ?
        MFQRNavigationStackCount(navigationController) : -1;
    UIWindow *beforeWindow = mainThread ?
        MFQRNavigationWindow(navigationController) : nil;
    UIWindowScene *beforeScene = beforeWindow.windowScene;
    BOOL shouldObserve =
        outermost && sequence <= MFQRMaximumNavigationEventCount;
    BOOL shouldCaptureCaller =
        outermost && sequence <= MFQRMaximumCallerEvidenceCount;
    void *callerReturnAddress = NULL;
    if (shouldCaptureCaller) {
        callerReturnAddress = __builtin_extract_return_addr(
            __builtin_return_address(0));
    }
    if (outermost && !shouldObserve &&
        !atomic_exchange_explicit(&MFQRNavigationSuppressionLogged,
                                  YES,
                                  memory_order_relaxed)) {
        @try {
            NSLog(@"[MeiFlow] quick-reply-navigation-probe event=observation-suppressed maximum=%lu bounded=1 observerOnly=1",
                  (unsigned long)MFQRMaximumNavigationEventCount);
        } @catch (__unused NSException *exception) {
        }
    }
    if (shouldObserve) {
        @try {
            MFQRLogNavigationObservation(sequence,
                                         @"before-original",
                                         mainThread,
                                         manager,
                                         contact,
                                         navigationController,
                                         animated,
                                         jumpNode,
                                         reuse,
                                         extraInfo,
                                         completion,
                                         MFQRNavigationStackCount(
                                             navigationController),
                                         NO,
                                         diagnosticActivation,
                                         shouldCaptureCaller,
                                         callerReturnAddress);
        } @catch (__unused NSException *exception) {
        }
    }

    BOOL originalReturned = NO;
    @try {
        MFQRPushLogicControllerIMP original = atomic_load_explicit(
            &MFQROriginalPushLogicController,
            memory_order_acquire);
        original(manager,
                 selector,
                 contact,
                 navigationController,
                 animated,
                 jumpNode,
                 reuse,
                 extraInfo,
                 completion);
        originalReturned = YES;
    } @finally {
        MFQRNavigationDepth -= 1;
        if (outermost && originalReturned) {
            @try {
                [[MFWeChatConversationAdapter sharedAdapter]
                    observeNativeConversationObject:contact
                    navigationContextObject:navigationController
                    managerObject:manager
                    deferSnapshotPublication:existingSurfaceActivation
                    atDate:[NSDate date]];
            } @catch (__unused NSException *exception) {
            }
        }
        if (outermost && originalReturned && mainThread) {
            @try {
                MFQRScheduleActivationPreflightObservation(
                    sequence,
                    manager,
                    contact,
                    navigationController,
                    jumpNode,
                    extraInfo,
                    completion);
            } @catch (__unused NSException *exception) {
            }
        }
        if (shouldObserve) {
            @try {
                MFQRLogNavigationObservation(sequence,
                                             @"after-original",
                                             mainThread,
                                             manager,
                                             contact,
                                             navigationController,
                                             animated,
                                             jumpNode,
                                             reuse,
                                             extraInfo,
                                             completion,
                                             MFQRNavigationStackCount(
                                                 navigationController),
                                             originalReturned,
                                             diagnosticActivation,
                                             NO,
                                             NULL);
                if (originalReturned && mainThread) {
                    __weak id weakManager = manager;
                    __weak id weakContact = contact;
                    __weak id weakNavigationController =
                        navigationController;
                    __weak UIWindow *weakBeforeWindow = beforeWindow;
                    __weak UIWindowScene *weakBeforeScene = beforeScene;
                    BOOL settledAnimated = animated;
                    BOOL settledJumpWasPresent = jumpNode != nil;
                    NSInteger settledBeforeStackCount = beforeStackCount;
                    BOOL settledDiagnosticActivation = diagnosticActivation;
                    BOOL settledExistingSurfaceActivation =
                        existingSurfaceActivation;
                    dispatch_after(dispatch_time(
                        DISPATCH_TIME_NOW,
                        (int64_t)(MFQRSettledObservationDelay *
                            NSEC_PER_SEC)),
                        dispatch_get_main_queue(), ^{
                        id strongNavigationController =
                            weakNavigationController;
                        @try {
                            MFQRLogSettledNavigationObservation(
                                sequence,
                                strongNavigationController);
                            if (!settledDiagnosticActivation &&
                                !settledExistingSurfaceActivation) {
                                id strongManager = weakManager;
                                id strongContact = weakContact;
                                UIWindow *strongBeforeWindow =
                                    weakBeforeWindow;
                                UIWindowScene *strongBeforeScene =
                                    weakBeforeScene;
                                BOOL noLaterPushObserved =
                                    atomic_load_explicit(
                                        &MFQRNavigationSequence,
                                        memory_order_relaxed) == sequence;
                                if (strongManager != nil &&
                                    strongContact != nil &&
                                    strongNavigationController != nil &&
                                    strongBeforeWindow != nil &&
                                    strongBeforeScene != nil) {
                                    [[MFWeChatOneShotActivationProbe
                                        sharedProbe]
                                        observeSettledUserNavigationWithSequence:
                                            sequence
                                        manager:strongManager
                                        contact:strongContact
                                        navigationController:
                                            strongNavigationController
                                        animated:settledAnimated
                                        jumpWasPresent:
                                            settledJumpWasPresent
                                        beforeStackCount:
                                            settledBeforeStackCount
                                        beforeWindow:strongBeforeWindow
                                        beforeScene:strongBeforeScene
                                        noLaterPushObserved:
                                            noLaterPushObserved];
                                }
                            }
                        } @catch (__unused NSException *exception) {
                        }
                    });
                }
            } @catch (__unused NSException *exception) {
            }
        }
    }
}

@implementation MFWeChatQuickReplyPassiveNavigationProbe

+ (instancetype)sharedProbe {
    static MFWeChatQuickReplyPassiveNavigationProbe *probe;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        probe = [MFWeChatQuickReplyPassiveNavigationProbe new];
    });
    return probe;
}

- (BOOL)isD1FullNavigationHookCurrentlyAdmitted {
    if (!NSThread.isMainThread || !self.hookInstalled) {
        return NO;
    }
    Class targetClass = NSClassFromString(MFQRLogicManagerClassName);
    SEL selector = NSSelectorFromString(MFQRPushSelectorName);
    Method method = targetClass == Nil ? NULL :
        class_getInstanceMethod(targetClass, selector);
    const char *types = method == NULL ? NULL : method_getTypeEncoding(method);
    Class owner = targetClass == Nil ? Nil :
        MFQRDirectMethodOwner(targetClass, selector);
    IMP currentImplementation = method == NULL ? NULL :
        method_getImplementation(method);
    MFQRPushLogicControllerIMP forwardingImplementation =
        atomic_load_explicit(&MFQROriginalPushLogicController,
                             memory_order_acquire);
    return targetClass != Nil &&
        method != NULL &&
        types != NULL &&
        strcmp(types, MFQRPushExpectedTypes) == 0 &&
        method_getNumberOfArguments(method) ==
            MFQRPushExpectedArgumentCount &&
        owner == targetClass &&
        currentImplementation == (IMP)MFQRHookPushLogicController &&
        forwardingImplementation != NULL &&
        [MFQRImplementationImage((IMP)(void *)forwardingImplementation)
            isEqualToString:@"WeChat"] &&
        MFQRImplementationImageOffset(
            (IMP)(void *)forwardingImplementation) ==
                MFQRPushExpectedImageOffset;
}

- (uint64_t)latestFullNavigationSequence {
    return atomic_load_explicit(&MFQRNavigationSequence,
                                memory_order_acquire);
}

- (void)noteFullNavigationContact:(id)contact
                          sequence:(uint64_t)sequence {
    if (!NSThread.isMainThread) {
        // The connector is main-thread-only. Dropping off-main identity
        // evidence avoids queue reordering that could associate a later
        // sequence with the wrong contact; the resulting activation fails
        // closed until a main-thread observation arrives.
        return;
    }
    self.latestFullNavigationContact = contact;
    self.latestFullNavigationContactSequence = sequence;
}

- (BOOL)isContact:(id)contact
    observedForFullNavigationSequence:(uint64_t)sequence {
    if (!NSThread.isMainThread) {
        return NO;
    }
    if (contact == nil || sequence == 0) {
        return NO;
    }
    return self.latestFullNavigationContactSequence == sequence &&
        self.latestFullNavigationContact == contact;
}

- (void)start {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self start];
        });
        return;
    }
    NSDictionary<NSString *, id> *info = NSBundle.mainBundle.infoDictionary;
    if (![NSBundle.mainBundle.bundleIdentifier isEqualToString:
            MFQRWeChatBundleIdentifier] ||
        ![info[@"CFBundleShortVersionString"] isEqual:MFQRWeChatVersion] ||
        ![info[@"CFBundleVersion"] isEqual:MFQRWeChatBuild]) {
        NSLog(@"[MeiFlow] quick-reply-navigation-probe event=install-rejected reason=host-version-mismatch observerOnly=1");
        return;
    }
    @synchronized (self) {
        if (self.started) {
            return;
        }
        self.started = YES;
    }

    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        [weakSelf installHookIfContractMatchesAttempt:0];
    });
}

- (void)installHookIfContractMatchesAttempt:(NSUInteger)attempt {
    if (self.hookInstallAttempted || self.hookInstalled) {
        return;
    }
    Class targetClass = NSClassFromString(MFQRLogicManagerClassName);
    SEL selector = NSSelectorFromString(MFQRPushSelectorName);
    Method method = targetClass == Nil ? NULL :
        class_getInstanceMethod(targetClass, selector);
    const char *types = method == NULL ? NULL : method_getTypeEncoding(method);
    Class owner = targetClass == Nil ? Nil :
        MFQRDirectMethodOwner(targetClass, selector);
    IMP implementation = method == NULL ? NULL :
        method_getImplementation(method);
    if ((targetClass == Nil || method == NULL) &&
        attempt < MFQRHookInstallationMaximumAttempts) {
        NSLog(@"[MeiFlow] quick-reply-navigation-probe event=install-waiting attempt=%lu classAvailable=%d methodAvailable=%d bounded=1 observerOnly=1",
              (unsigned long)attempt,
              targetClass != Nil,
              method != NULL);
        __weak typeof(self) weakSelf = self;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
            (int64_t)(MFQRHookInstallationRetryDelay * NSEC_PER_SEC)),
            dispatch_get_main_queue(), ^{
            [weakSelf installHookIfContractMatchesAttempt:attempt + 1];
        });
        return;
    }
    self.hookInstallAttempted = YES;
    NSString *implementationImage =
        MFQRImplementationImage(implementation);
    uintptr_t implementationOffset =
        MFQRImplementationImageOffset(implementation);
    BOOL contractMatches =
        targetClass != Nil &&
        method != NULL &&
        types != NULL &&
        strcmp(types, MFQRPushExpectedTypes) == 0 &&
        method_getNumberOfArguments(method) ==
            MFQRPushExpectedArgumentCount &&
        owner == targetClass &&
        implementation != NULL &&
        [implementationImage isEqualToString:@"WeChat"] &&
        implementationOffset == MFQRPushExpectedImageOffset;
    if (!contractMatches) {
        NSLog(@"[MeiFlow] quick-reply-navigation-probe event=install-rejected reason=runtime-contract-mismatch classAvailable=%d methodAvailable=%d types=%s args=%u owner=%@ implementationImage=%@ implementationOffset=0x%llx expectedOffset=0x%llx observerOnly=1",
              targetClass != Nil,
              method != NULL,
              types == NULL ? "" : types,
              method == NULL ? 0 : method_getNumberOfArguments(method),
              owner == Nil ? @"" : NSStringFromClass(owner),
              implementationImage,
              (unsigned long long)implementationOffset,
              (unsigned long long)MFQRPushExpectedImageOffset);
        return;
    }

    // Pre-seed the verified original before publishing the replacement so an
    // unexpected concurrent caller can never observe a nil forwarding target.
    atomic_store_explicit(
        &MFQROriginalPushLogicController,
        (MFQRPushLogicControllerIMP)(void *)implementation,
        memory_order_release);
    IMP originalImplementation = NULL;
    MSHookMessageEx(targetClass,
                    selector,
                    (IMP)MFQRHookPushLogicController,
                    &originalImplementation);
    if (originalImplementation != NULL) {
        atomic_store_explicit(
            &MFQROriginalPushLogicController,
            (MFQRPushLogicControllerIMP)(void *)originalImplementation,
            memory_order_release);
    }
    Method installedMethod = class_getInstanceMethod(targetClass, selector);
    IMP installedImplementation = installedMethod == NULL ? NULL :
        method_getImplementation(installedMethod);
    BOOL hookPublished =
        installedImplementation == (IMP)MFQRHookPushLogicController;
    BOOL returnedOriginalMatchesPre =
        originalImplementation != NULL &&
        originalImplementation == implementation;
    BOOL forwardingTargetAvailable =
        atomic_load_explicit(&MFQROriginalPushLogicController,
                             memory_order_acquire) != NULL;
    // MSHookMessageEx cannot be rolled back safely after publication. A
    // mismatched returned predecessor therefore remains a forwarding-only,
    // quarantined observer hook and never admits D1.
    BOOL verifiedInstalled = hookPublished &&
        forwardingTargetAvailable && returnedOriginalMatchesPre;
    self.hookInstalled = verifiedInstalled;
    [[MFWeChatOneShotActivationProbe sharedProbe]
        setFullNavigationHookAdmission:verifiedInstalled];
    NSLog(@"[MeiFlow] quick-reply-navigation-probe event=install-finished installed=%d hookPublished=%d forwardingTargetAvailable=%d quarantined=%d d1Admission=%d types=%s args=%u owner=%@ originalImage=%@ originalOffset=0x%llx returnedOriginalAvailable=%d returnedOriginalMatchesPre=%d postInstallVerified=%d observerOnly=1 fieldRead=0 contentCaptured=0",
          verifiedInstalled,
          hookPublished,
          forwardingTargetAvailable,
          hookPublished && !verifiedInstalled,
          verifiedInstalled,
          types,
          method_getNumberOfArguments(method),
          NSStringFromClass(owner),
          implementationImage,
          (unsigned long long)implementationOffset,
          originalImplementation != NULL,
          returnedOriginalMatchesPre,
          verifiedInstalled);
}

@end
