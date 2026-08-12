#import "MFWeChatOneShotActivationProbe.h"
#import "MFWeChatConversationAdapter.h"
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

static NSString * const MFQRD1WeChatBundleIdentifier = @"com.tencent.xin";
static NSString * const MFQRD1WeChatVersion = @"8.0.75";
static NSString * const MFQRD1WeChatBuild = @"8.0.75.33";
static CFStringRef const MFQRD1ArmDarwinNotification =
    CFSTR("com.xcode.meiflow.quickreply.d1.arm");
static NSString * const MFQRD1ManagerClassName = @"MMMsgLogicManager";
static NSString * const MFQRD1ContactClassName = @"CContact";
static NSString * const MFQRD1ListControllerClassName =
    @"NewMainFrameViewController";
static NSString * const MFQRD1ChatControllerClassName =
    @"BaseMsgContentViewController";
static NSString * const MFQRD1ShortPushSelectorName =
    @"PushLogicControllerByContact:navigationController:animated:jumpToLocationNode:";
static NSString * const MFQRD1SixArgumentPushSelectorName =
    @"PushLogicControllerByContact:navigationController:animated:jumpToLocationNode:reuse:extraInfo:";
static const char * const MFQRD1ShortPushExpectedTypes =
    "v44@0:8@16@24B32@36";
static const char * const MFQRD1SixArgumentPushExpectedTypes =
    "v56@0:8@16@24B32@36B44@48";
static NSUInteger const MFQRD1ShortPushExpectedArgumentCount = 6;
static NSUInteger const MFQRD1SixArgumentPushExpectedArgumentCount = 8;
static uintptr_t const MFQRD1ShortPushExpectedImageOffset = 0x3d68c58;
static uintptr_t const MFQRD1SixArgumentPushExpectedImageOffset = 0x3d69744;
static NSInteger const MFQRD1ExpectedListStackCount = 1;
static NSInteger const MFQRD1ExpectedChatStackCount = 2;
static NSTimeInterval const MFQRD1SettledDelay = 0.45;
static NSTimeInterval const MFQRD1ActivationArmDelay = 0.10;
static NSTimeInterval const MFQRD1ArmTimeToLive = 120.0;
static NSUInteger const MFQRD1MaximumObjectTokenCount = 64;

typedef void (*MFQRD1ShortPushLogicControllerIMP)(id,
                                                   SEL,
                                                   id,
                                                   id,
                                                   BOOL,
                                                   id);

typedef NS_ENUM(NSUInteger, MFQRD1PatternStage) {
    MFQRD1PatternStageWaitingForFirstA = 0,
    MFQRD1PatternStageWaitingForB,
    MFQRD1PatternStageWaitingForSecondA
};

@interface MFWeChatOneShotActivationProbe ()

@property (nonatomic, assign) BOOL fullNavigationHookAdmitted;
@property (nonatomic, assign) BOOL activationInvocationInProgress;
@property (nonatomic, assign) BOOL diagnosticArmed;
@property (nonatomic, assign) BOOL oneShotConsumed;
@property (nonatomic, assign) BOOL ignoredCandidateLogged;
@property (nonatomic, assign) MFQRD1PatternStage patternStage;
@property (nonatomic, weak) id managerAnchor;
@property (nonatomic, weak) id firstContactAnchor;
@property (nonatomic, weak) id targetContactAnchor;
@property (nonatomic, weak) id navigationAnchor;
@property (nonatomic, weak) UIWindow *windowAnchor;
@property (nonatomic, weak) UIWindowScene *sceneAnchor;
@property (nonatomic, assign) Class navigationRuntimeClass;
@property (nonatomic, assign) uint64_t lastPatternSequence;
@property (nonatomic, assign) uint64_t armBaselineSequence;
@property (nonatomic, assign) NSUInteger armGeneration;
@property (nonatomic, assign) BOOL armListenerRegistered;

- (void)handleArmNotificationOnMainThread;
- (BOOL)hostVersionMatches;

@end

static NSMapTable<id, NSString *> *MFQRD1ObjectTokens;
static NSString *MFQRD1ObjectTokenPrefix;
static NSUInteger MFQRD1NextObjectToken = 1;
static _Atomic(uint64_t) MFQRD1LatestFullNavigationSequence = 0;

static void MFQRD1ArmNotificationCallback(
    CFNotificationCenterRef center,
    void *observer,
    CFNotificationName name,
    const void *object,
    CFDictionaryRef userInfo
) {
    (void)center;
    (void)name;
    (void)object;
    (void)userInfo;
    MFWeChatOneShotActivationProbe *probe =
        (__bridge MFWeChatOneShotActivationProbe *)observer;
    dispatch_async(dispatch_get_main_queue(), ^{
        [probe handleArmNotificationOnMainThread];
    });
}

static NSString *MFQRD1ClassName(id object) {
    Class runtimeClass = object == nil ? Nil : object_getClass(object);
    const char *name = runtimeClass == Nil ? NULL : class_getName(runtimeClass);
    return name == NULL ? @"" : [NSString stringWithUTF8String:name];
}

static NSString *MFQRD1OpaqueObjectToken(id object) {
    if (object == nil) {
        return @"";
    }
    NSCAssert(NSThread.isMainThread, @"D1 tokens require the main thread");
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NSPointerFunctionsOptions keyOptions =
            NSPointerFunctionsWeakMemory |
            NSPointerFunctionsObjectPointerPersonality;
        MFQRD1ObjectTokens = [[NSMapTable alloc]
            initWithKeyOptions:keyOptions
                  valueOptions:NSPointerFunctionsStrongMemory
                      capacity:16];
        MFQRD1ObjectTokenPrefix = [NSString stringWithFormat:@"d1%08x",
            arc4random()];
    });
    NSString *token = [MFQRD1ObjectTokens objectForKey:object];
    if (token == nil &&
        MFQRD1NextObjectToken <= MFQRD1MaximumObjectTokenCount) {
        token = [NSString stringWithFormat:@"o%@-%03lu",
            MFQRD1ObjectTokenPrefix,
            (unsigned long)MFQRD1NextObjectToken];
        MFQRD1NextObjectToken += 1;
        [MFQRD1ObjectTokens setObject:token forKey:object];
    }
    return token ?: @"overflow";
}

static Class MFQRD1DirectMethodOwner(Class candidateClass, SEL selector) {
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

static const void *MFQRD1StrippedImplementationAddress(IMP implementation) {
#if __has_feature(ptrauth_calls)
    return ptrauth_strip((const void *)implementation,
                         ptrauth_key_function_pointer);
#else
    return (const void *)implementation;
#endif
}

static BOOL MFQRD1ImplementationEvidence(IMP implementation,
                                         NSString **imageName,
                                         uintptr_t *imageOffset) {
    const void *address = MFQRD1StrippedImplementationAddress(implementation);
    Dl_info info = {0};
    if (address == NULL ||
        dladdr(address, &info) == 0 ||
        info.dli_fname == NULL ||
        info.dli_fbase == NULL ||
        (uintptr_t)address < (uintptr_t)info.dli_fbase) {
        if (imageName != NULL) {
            *imageName = @"";
        }
        if (imageOffset != NULL) {
            *imageOffset = 0;
        }
        return NO;
    }
    NSString *path = [NSString stringWithUTF8String:info.dli_fname];
    if (imageName != NULL) {
        *imageName = path.lastPathComponent ?: @"";
    }
    if (imageOffset != NULL) {
        *imageOffset = (uintptr_t)address - (uintptr_t)info.dli_fbase;
    }
    return YES;
}

static NSInteger MFQRD1NavigationStackCount(id navigationController) {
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

static UIViewController *MFQRD1NavigationTop(id navigationController) {
    if (!NSThread.isMainThread ||
        ![navigationController isKindOfClass:UINavigationController.class]) {
        return nil;
    }
    @try {
        return ((UINavigationController *)navigationController)
            .topViewController;
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

static UIViewController *MFQRD1NavigationRoot(id navigationController) {
    if (!NSThread.isMainThread ||
        ![navigationController isKindOfClass:UINavigationController.class]) {
        return nil;
    }
    @try {
        return ((UINavigationController *)navigationController)
            .viewControllers.firstObject;
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

static UIWindow *MFQRD1NavigationWindow(id navigationController) {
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

@implementation MFWeChatOneShotActivationProbe

+ (instancetype)sharedProbe {
    static MFWeChatOneShotActivationProbe *probe;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        probe = [MFWeChatOneShotActivationProbe new];
    });
    return probe;
}

- (instancetype)init {
    self = [super init];
    if (self != nil) {
        _patternStage = MFQRD1PatternStageWaitingForFirstA;
        CFNotificationCenterAddObserver(
            CFNotificationCenterGetDarwinNotifyCenter(),
            (__bridge const void *)self,
            MFQRD1ArmNotificationCallback,
            MFQRD1ArmDarwinNotification,
            NULL,
            CFNotificationSuspensionBehaviorDeliverImmediately);
        _armListenerRegistered = YES;
        NSLog(@"[MeiFlow] quick-reply-d1 event=arm-listener notification=com.xcode.meiflow.quickreply.d1.arm timeoutSeconds=120 defaultArmed=0 persistence=0 privateInvocation=0 contentCaptured=0 fieldRead=0");
    }
    return self;
}

- (void)removeArmListener {
    if (!self.armListenerRegistered) {
        return;
    }
    CFNotificationCenterRemoveObserver(
        CFNotificationCenterGetDarwinNotifyCenter(),
        (__bridge const void *)self,
        MFQRD1ArmDarwinNotification,
        NULL);
    self.armListenerRegistered = NO;
}

- (void)resetPatternAnchors {
    self.patternStage = MFQRD1PatternStageWaitingForFirstA;
    self.managerAnchor = nil;
    self.firstContactAnchor = nil;
    self.targetContactAnchor = nil;
    self.navigationAnchor = nil;
    self.windowAnchor = nil;
    self.sceneAnchor = nil;
    self.navigationRuntimeClass = Nil;
    self.lastPatternSequence = 0;
    self.ignoredCandidateLogged = NO;
}

- (void)handleArmNotificationOnMainThread {
    NSParameterAssert(NSThread.isMainThread);
    BOOL hostMatches = [self hostVersionMatches];
    BOOL liveHookAdmission = self.fullNavigationHookAdmitted &&
        [[MFWeChatQuickReplyPassiveNavigationProbe sharedProbe]
            isD1FullNavigationHookCurrentlyAdmitted];
    if (!hostMatches || !liveHookAdmission || self.oneShotConsumed ||
        self.diagnosticArmed || self.activationInvocationInProgress) {
        NSString *reason = !hostMatches ? @"host-version" :
            (!liveHookAdmission ? @"full-hook-admission" :
             (self.oneShotConsumed ? @"one-shot-consumed" :
              (self.diagnosticArmed ? @"already-armed" :
               @"activation-in-progress")));
        NSLog(@"[MeiFlow] quick-reply-d1 event=arm-rejected reason=%@ main=1 hostMatches=%d fullHookAdmitted=%d oneShotConsumed=%d alreadyArmed=%d privateInvocation=0 contentCaptured=0 fieldRead=0",
              reason,
              hostMatches,
              liveHookAdmission,
              self.oneShotConsumed,
              self.diagnosticArmed);
        return;
    }

    [self resetPatternAnchors];
    self.armGeneration += 1;
    NSUInteger generation = self.armGeneration;
    self.armBaselineSequence = atomic_load_explicit(
        &MFQRD1LatestFullNavigationSequence,
        memory_order_acquire);
    self.diagnosticArmed = YES;
    [self removeArmListener];
    NSLog(@"[MeiFlow] quick-reply-d1 event=arm-accepted generation=%lu main=1 timeoutSeconds=120 observedLatestSequence=%llu oneShotConsumed=0 listenerRemoved=1 retryAllowed=0 persistence=0 privateInvocation=0 contentCaptured=0 fieldRead=0",
          (unsigned long)generation,
          (unsigned long long)self.armBaselineSequence);
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(
        DISPATCH_TIME_NOW,
        (int64_t)(MFQRD1ArmTimeToLive * NSEC_PER_SEC)),
        dispatch_get_main_queue(), ^{
        typeof(self) strongSelf = weakSelf;
        if (strongSelf == nil ||
            !strongSelf.diagnosticArmed ||
            strongSelf.oneShotConsumed ||
            strongSelf.armGeneration != generation) {
            return;
        }
        strongSelf.diagnosticArmed = NO;
        strongSelf.oneShotConsumed = YES;
        [strongSelf resetPatternAnchors];
        NSLog(@"[MeiFlow] quick-reply-d1 event=arm-expired generation=%lu main=1 timeoutSeconds=120 oneShotConsumed=1 retryAllowed=0 persistence=0 privateInvocation=0 contentCaptured=0 fieldRead=0",
              (unsigned long)generation);
    });
}

- (void)setFullNavigationHookAdmission:(BOOL)admitted {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self setFullNavigationHookAdmission:admitted];
        });
        return;
    }
    if (self.fullNavigationHookAdmitted == admitted) {
        return;
    }
    self.fullNavigationHookAdmitted = admitted;
    if (!admitted && self.diagnosticArmed) {
        self.diagnosticArmed = NO;
        [self resetPatternAnchors];
    }
    NSLog(@"[MeiFlow] quick-reply-d1 event=admission fullHookAdmitted=%d oneShotConsumed=%d privateInvocation=0 contentCaptured=0 fieldRead=0",
          admitted,
          self.oneShotConsumed);
}

- (BOOL)isActivationInvocationInProgress {
    return NSThread.isMainThread && self.activationInvocationInProgress;
}

- (void)noteFullNavigationSequence:(uint64_t)sequence
              diagnosticActivation:(BOOL)diagnosticActivation {
    (void)diagnosticActivation;
    atomic_store_explicit(&MFQRD1LatestFullNavigationSequence,
                          sequence,
                          memory_order_release);
}

- (BOOL)hostVersionMatches {
    NSDictionary<NSString *, id> *info = NSBundle.mainBundle.infoDictionary;
    return [NSBundle.mainBundle.bundleIdentifier
                isEqualToString:MFQRD1WeChatBundleIdentifier] &&
        [info[@"CFBundleShortVersionString"] isEqual:MFQRD1WeChatVersion] &&
        [info[@"CFBundleVersion"] isEqual:MFQRD1WeChatBuild];
}

- (void)consumeWithReason:(NSString *)reason
                 sequence:(uint64_t)sequence {
    self.diagnosticArmed = NO;
    self.oneShotConsumed = YES;
    NSLog(@"[MeiFlow] quick-reply-d1 event=activation-rejected sequence=%llu reason=%@ stage=%lu oneShotConsumed=1 retryAllowed=0 fallbackAttempted=0 privateInvocation=0 contentCaptured=0 fieldRead=0",
          (unsigned long long)sequence,
          reason,
          (unsigned long)self.patternStage);
}

- (BOOL)baseCandidateMatchesWithManager:(id)manager
                                 contact:(id)contact
                    navigationController:(id)navigationController
                        beforeStackCount:(NSInteger)beforeStackCount
                             beforeWindow:(UIWindow *)beforeWindow
                              beforeScene:(UIWindowScene *)beforeScene
                      noLaterPushObserved:(BOOL)noLaterPushObserved
                            currentWindow:(UIWindow * __autoreleasing *)currentWindow
                             currentScene:(UIWindowScene * __autoreleasing *)currentScene
                               currentTop:(UIViewController * __autoreleasing *)currentTop {
    Class managerClass = NSClassFromString(MFQRD1ManagerClassName);
    Class contactClass = NSClassFromString(MFQRD1ContactClassName);
    Class listControllerClass = NSClassFromString(
        MFQRD1ListControllerClassName);
    Class chatControllerClass = NSClassFromString(
        MFQRD1ChatControllerClassName);
    UIViewController *root = MFQRD1NavigationRoot(navigationController);
    UIViewController *top = MFQRD1NavigationTop(navigationController);
    UIWindow *window = MFQRD1NavigationWindow(navigationController);
    UIWindowScene *scene = window.windowScene;
    if (currentWindow != NULL) {
        *currentWindow = window;
    }
    if (currentScene != NULL) {
        *currentScene = scene;
    }
    if (currentTop != NULL) {
        *currentTop = top;
    }
    return NSThread.isMainThread &&
        [self hostVersionMatches] &&
        self.fullNavigationHookAdmitted &&
        managerClass != Nil && object_getClass(manager) == managerClass &&
        contactClass != Nil && object_getClass(contact) == contactClass &&
        [navigationController isKindOfClass:UINavigationController.class] &&
        beforeStackCount == MFQRD1ExpectedListStackCount &&
        listControllerClass != Nil &&
        [root isKindOfClass:listControllerClass] &&
        MFQRD1NavigationStackCount(navigationController) ==
            MFQRD1ExpectedChatStackCount &&
        chatControllerClass != Nil &&
        [top isKindOfClass:chatControllerClass] &&
        beforeWindow != nil && window != nil && beforeWindow == window &&
        beforeScene != nil && scene != nil && beforeScene == scene &&
        noLaterPushObserved &&
        [[MFWeChatConversationAdapter sharedAdapter]
            isVerifiedDockEligibleNativeConversationObject:contact];
}

- (void)logPatternProgress:(NSString *)stage
                  sequence:(uint64_t)sequence
                   manager:(id)manager
                   contact:(id)contact
      navigationController:(id)navigationController
                    window:(UIWindow *)window
                     scene:(UIWindowScene *)scene {
    NSLog(@"[MeiFlow] quick-reply-d1 event=pattern-progress stage=%@ sequence=%llu managerClass=%@ managerToken=%@ contactClass=%@ contactToken=%@ navigationClass=%@ navigationToken=%@ windowClass=%@ windowToken=%@ sceneClass=%@ sceneToken=%@ stackCount=%ld weakAnchors=1 privateInvocation=0 contentCaptured=0 fieldRead=0",
          stage,
          (unsigned long long)sequence,
          MFQRD1ClassName(manager),
          MFQRD1OpaqueObjectToken(manager),
          MFQRD1ClassName(contact),
          MFQRD1OpaqueObjectToken(contact),
          MFQRD1ClassName(navigationController),
          MFQRD1OpaqueObjectToken(navigationController),
          MFQRD1ClassName(window),
          MFQRD1OpaqueObjectToken(window),
          MFQRD1ClassName(scene),
          MFQRD1OpaqueObjectToken(scene),
          (long)MFQRD1NavigationStackCount(navigationController));
}

- (void)attemptActivationForSequence:(uint64_t)sequence
                      currentContact:(id)currentContact
                          currentTop:(UIViewController *)observedCurrentTop {
    self.oneShotConsumed = YES;

    id manager = self.managerAnchor;
    id targetContact = self.targetContactAnchor;
    id navigationController = self.navigationAnchor;
    UIWindow *window = self.windowAnchor;
    UIWindowScene *scene = self.sceneAnchor;
    UIViewController *currentTop = MFQRD1NavigationTop(navigationController);
    UIViewController *currentRoot = MFQRD1NavigationRoot(
        navigationController);
    UIWindow *currentWindow = MFQRD1NavigationWindow(navigationController);
    UIWindowScene *currentScene = currentWindow.windowScene;
    Class managerClass = NSClassFromString(MFQRD1ManagerClassName);
    Class contactClass = NSClassFromString(MFQRD1ContactClassName);
    Class listControllerClass = NSClassFromString(
        MFQRD1ListControllerClassName);
    Class chatControllerClass = NSClassFromString(
        MFQRD1ChatControllerClassName);
    BOOL preconditionsMatch =
        NSThread.isMainThread &&
        self.fullNavigationHookAdmitted &&
        manager != nil && object_getClass(manager) == managerClass &&
        targetContact != nil && object_getClass(targetContact) == contactClass &&
        currentContact != nil &&
            object_getClass(currentContact) == contactClass &&
        currentContact == self.firstContactAnchor &&
        targetContact != currentContact &&
        [[MFWeChatConversationAdapter sharedAdapter]
            isVerifiedDockEligibleNativeConversationObject:currentContact] &&
        [[MFWeChatConversationAdapter sharedAdapter]
            isVerifiedDockEligibleNativeConversationObject:targetContact] &&
        navigationController != nil &&
        object_getClass(navigationController) == self.navigationRuntimeClass &&
        [navigationController isKindOfClass:UINavigationController.class] &&
        currentWindow != nil && currentWindow == window &&
        currentScene != nil && currentScene == scene &&
        listControllerClass != Nil &&
        [currentRoot isKindOfClass:listControllerClass] &&
        currentTop != nil && currentTop == observedCurrentTop &&
        chatControllerClass != Nil &&
        [currentTop isKindOfClass:chatControllerClass] &&
        MFQRD1NavigationStackCount(navigationController) ==
            MFQRD1ExpectedChatStackCount &&
        atomic_load_explicit(&MFQRD1LatestFullNavigationSequence,
                             memory_order_acquire) == sequence;
    if (!preconditionsMatch) {
        [self consumeWithReason:@"pre-invocation-identity-gate"
                       sequence:sequence];
        return;
    }

    Class targetClass = NSClassFromString(MFQRD1ManagerClassName);
    SEL selector = NSSelectorFromString(MFQRD1ShortPushSelectorName);
    Method method = targetClass == Nil ? NULL :
        class_getInstanceMethod(targetClass, selector);
    const char *types = method == NULL ? NULL : method_getTypeEncoding(method);
    Class owner = targetClass == Nil ? Nil :
        MFQRD1DirectMethodOwner(targetClass, selector);
    IMP shortImplementation = method == NULL ? NULL :
        method_getImplementation(method);
    NSString *implementationImage = @"";
    uintptr_t implementationOffset = 0;
    BOOL implementationResolved = MFQRD1ImplementationEvidence(
        shortImplementation,
        &implementationImage,
        &implementationOffset);
    BOOL shortContractMatches =
        targetClass != Nil &&
        method != NULL &&
        types != NULL &&
        strcmp(types, MFQRD1ShortPushExpectedTypes) == 0 &&
        method_getNumberOfArguments(method) ==
            MFQRD1ShortPushExpectedArgumentCount &&
        owner == targetClass &&
        shortImplementation != NULL &&
        implementationResolved &&
        [implementationImage isEqualToString:@"WeChat"] &&
        implementationOffset == MFQRD1ShortPushExpectedImageOffset;

    SEL sixArgumentSelector = NSSelectorFromString(
        MFQRD1SixArgumentPushSelectorName);
    Method sixArgumentMethod = targetClass == Nil ? NULL :
        class_getInstanceMethod(targetClass, sixArgumentSelector);
    const char *sixArgumentTypes = sixArgumentMethod == NULL ? NULL :
        method_getTypeEncoding(sixArgumentMethod);
    Class sixArgumentOwner = targetClass == Nil ? Nil :
        MFQRD1DirectMethodOwner(targetClass, sixArgumentSelector);
    IMP sixArgumentImplementation = sixArgumentMethod == NULL ? NULL :
        method_getImplementation(sixArgumentMethod);
    NSString *sixArgumentImplementationImage = @"";
    uintptr_t sixArgumentImplementationOffset = 0;
    BOOL sixArgumentImplementationResolved = MFQRD1ImplementationEvidence(
        sixArgumentImplementation,
        &sixArgumentImplementationImage,
        &sixArgumentImplementationOffset);
    BOOL sixArgumentContractMatches =
        targetClass != Nil &&
        sixArgumentMethod != NULL &&
        sixArgumentTypes != NULL &&
        strcmp(sixArgumentTypes,
               MFQRD1SixArgumentPushExpectedTypes) == 0 &&
        method_getNumberOfArguments(sixArgumentMethod) ==
            MFQRD1SixArgumentPushExpectedArgumentCount &&
        sixArgumentOwner == targetClass &&
        sixArgumentImplementation != NULL &&
        sixArgumentImplementationResolved &&
        [sixArgumentImplementationImage isEqualToString:@"WeChat"] &&
        sixArgumentImplementationOffset ==
            MFQRD1SixArgumentPushExpectedImageOffset;
    BOOL fullHookStillAdmitted =
        [[MFWeChatQuickReplyPassiveNavigationProbe sharedProbe]
            isD1FullNavigationHookCurrentlyAdmitted];
    if (!shortContractMatches || !sixArgumentContractMatches ||
        !fullHookStillAdmitted) {
        NSLog(@"[MeiFlow] quick-reply-d1 event=activation-rejected sequence=%llu reason=activation-chain-runtime-contract stage=%lu oneShotConsumed=1 retryAllowed=0 fallbackAttempted=0 classAvailable=%d shortMethodAvailable=%d shortTypes=%s shortArgs=%u shortOwner=%@ shortImage=%@ shortOffset=0x%llx expectedShortOffset=0x%llx sixMethodAvailable=%d sixTypes=%s sixArgs=%u sixOwner=%@ sixImage=%@ sixOffset=0x%llx expectedSixOffset=0x%llx fullHookStillAdmitted=%d privateInvocation=0 contentCaptured=0 fieldRead=0",
              (unsigned long long)sequence,
              (unsigned long)self.patternStage,
              targetClass != Nil,
              method != NULL,
              types == NULL ? "" : types,
              method == NULL ? 0 : method_getNumberOfArguments(method),
              owner == Nil ? @"" : NSStringFromClass(owner),
              implementationImage,
              (unsigned long long)implementationOffset,
              (unsigned long long)MFQRD1ShortPushExpectedImageOffset,
              sixArgumentMethod != NULL,
              sixArgumentTypes == NULL ? "" : sixArgumentTypes,
              sixArgumentMethod == NULL ? 0 :
                  method_getNumberOfArguments(sixArgumentMethod),
              sixArgumentOwner == Nil ? @"" :
                  NSStringFromClass(sixArgumentOwner),
              sixArgumentImplementationImage,
              (unsigned long long)sixArgumentImplementationOffset,
              (unsigned long long)
                  MFQRD1SixArgumentPushExpectedImageOffset,
              fullHookStillAdmitted);
        return;
    }

    NSString *managerToken = MFQRD1OpaqueObjectToken(manager);
    NSString *currentContactToken = MFQRD1OpaqueObjectToken(currentContact);
    NSString *targetContactToken = MFQRD1OpaqueObjectToken(targetContact);
    NSString *navigationToken = MFQRD1OpaqueObjectToken(navigationController);
    NSString *windowToken = MFQRD1OpaqueObjectToken(currentWindow);
    NSString *sceneToken = MFQRD1OpaqueObjectToken(currentScene);
    NSString *topToken = MFQRD1OpaqueObjectToken(currentTop);
    NSLog(@"[MeiFlow] quick-reply-d1 event=activation phase=before sequence=%llu main=1 oneShotConsumed=1 retryAllowed=0 managerClass=%@ managerToken=%@ currentContactClass=%@ currentContactToken=%@ targetContactClass=%@ targetContactToken=%@ targetAlive=1 contactsDiffer=1 navigationClass=%@ navigationToken=%@ windowClass=%@ windowToken=%@ sceneClass=%@ sceneToken=%@ stackCount=%ld topClass=%@ topToken=%@ topUnchangedSinceASettled=1 animated=1 jumpPresent=0 shortContractMatched=1 shortImplementationImage=%@ shortImplementationOffset=0x%llx sixArgumentContractMatched=1 sixArgumentImplementationImage=%@ sixArgumentImplementationOffset=0x%llx fullHookStillAdmitted=1 staticShortForwardingVerified=1 privateInvocation=1 contentCaptured=0 fieldRead=0",
          (unsigned long long)sequence,
          MFQRD1ClassName(manager),
          managerToken,
          MFQRD1ClassName(currentContact),
          currentContactToken,
          MFQRD1ClassName(targetContact),
          targetContactToken,
          MFQRD1ClassName(navigationController),
          navigationToken,
          MFQRD1ClassName(currentWindow),
          windowToken,
          MFQRD1ClassName(currentScene),
          sceneToken,
          (long)MFQRD1NavigationStackCount(navigationController),
          MFQRD1ClassName(currentTop),
          topToken,
          implementationImage,
          (unsigned long long)implementationOffset,
          sixArgumentImplementationImage,
          (unsigned long long)sixArgumentImplementationOffset);

    BOOL invocationReturned = NO;
    BOOL exceptionCaught = NO;
    self.activationInvocationInProgress = YES;
    @try {
        MFQRD1ShortPushLogicControllerIMP invokeShortPush =
            (MFQRD1ShortPushLogicControllerIMP)(void *)shortImplementation;
        invokeShortPush(manager,
                        selector,
                        targetContact,
                        navigationController,
                        YES,
                        nil);
        invocationReturned = YES;
    } @catch (__unused NSException *exception) {
        exceptionCaught = YES;
    } @finally {
        self.activationInvocationInProgress = NO;
    }

    UIViewController *returnedTop = MFQRD1NavigationTop(navigationController);
    UIWindow *returnedWindow = MFQRD1NavigationWindow(navigationController);
    UIWindowScene *returnedScene = returnedWindow.windowScene;
    uint64_t expectedActiveSequence = sequence + 1;
    uint64_t returnedLatestSequence = atomic_load_explicit(
        &MFQRD1LatestFullNavigationSequence,
        memory_order_acquire);
    BOOL activeSequenceObserved =
        returnedLatestSequence == expectedActiveSequence;
    NSLog(@"[MeiFlow] quick-reply-d1 event=activation phase=returned sequence=%llu main=1 invocationReturned=%d exceptionCaught=%d retryAllowed=0 fallbackAttempted=0 managerSame=%d navigationSame=%d windowSame=%d sceneSame=%d stackCount=%ld topClass=%@ topToken=%@ topChanged=%d activeFullSequenceObserved=%d expectedActiveSequence=%llu observedLatestSequence=%llu privateInvocation=1 contentCaptured=0 fieldRead=0",
          (unsigned long long)sequence,
          invocationReturned,
          exceptionCaught,
          manager == self.managerAnchor,
          navigationController == self.navigationAnchor,
          returnedWindow == window,
          returnedScene == scene,
          (long)MFQRD1NavigationStackCount(navigationController),
          MFQRD1ClassName(returnedTop),
          MFQRD1OpaqueObjectToken(returnedTop),
          returnedTop != currentTop,
          activeSequenceObserved,
          (unsigned long long)expectedActiveSequence,
          (unsigned long long)returnedLatestSequence);

    if (!invocationReturned || !activeSequenceObserved) {
        if (invocationReturned) {
            NSLog(@"[MeiFlow] quick-reply-d1 event=activation-rejected sequence=%llu reason=active-full-sequence stage=%lu oneShotConsumed=1 retryAllowed=0 fallbackAttempted=0 expectedActiveSequence=%llu observedLatestSequence=%llu privateInvocation=1 contentCaptured=0 fieldRead=0",
                  (unsigned long long)sequence,
                  (unsigned long)self.patternStage,
                  (unsigned long long)expectedActiveSequence,
                  (unsigned long long)returnedLatestSequence);
        }
        return;
    }

    __weak id weakManager = manager;
    __weak id weakTargetContact = targetContact;
    __weak id weakNavigationController = navigationController;
    __weak UIWindow *weakWindow = window;
    __weak UIWindowScene *weakScene = scene;
    __weak UIViewController *weakOriginalTop = currentTop;
    dispatch_after(dispatch_time(
        DISPATCH_TIME_NOW,
        (int64_t)(MFQRD1SettledDelay * NSEC_PER_SEC)),
        dispatch_get_main_queue(), ^{
        id settledManager = weakManager;
        id settledTargetContact = weakTargetContact;
        id settledNavigationController = weakNavigationController;
        UIWindow *expectedWindow = weakWindow;
        UIWindowScene *expectedScene = weakScene;
        UIViewController *originalTop = weakOriginalTop;
        UIViewController *settledTop =
            MFQRD1NavigationTop(settledNavigationController);
        UIViewController *settledRoot =
            MFQRD1NavigationRoot(settledNavigationController);
        UIWindow *settledWindow =
            MFQRD1NavigationWindow(settledNavigationController);
        UIWindowScene *settledScene = settledWindow.windowScene;
        NSInteger settledStack =
            MFQRD1NavigationStackCount(settledNavigationController);
        BOOL managerSame = settledManager != nil &&
            settledManager == self.managerAnchor;
        BOOL navigationSame = settledNavigationController != nil &&
            settledNavigationController == self.navigationAnchor;
        BOOL windowSame = settledWindow != nil &&
            settledWindow == expectedWindow;
        BOOL sceneSame = settledScene != nil &&
            settledScene == expectedScene;
        BOOL targetAlive = settledTargetContact != nil;
        Class settledListControllerClass = NSClassFromString(
            MFQRD1ListControllerClassName);
        Class settledChatControllerClass = NSClassFromString(
            MFQRD1ChatControllerClassName);
        BOOL rootClassMatches = settledListControllerClass != Nil &&
            [settledRoot isKindOfClass:settledListControllerClass];
        BOOL topClassMatches = settledChatControllerClass != Nil &&
            [settledTop isKindOfClass:settledChatControllerClass];
        BOOL topChanged = settledTop != nil && settledTop != originalTop;
        uint64_t settledLatestSequence = atomic_load_explicit(
            &MFQRD1LatestFullNavigationSequence,
            memory_order_acquire);
        BOOL noInterveningFullPush =
            settledLatestSequence == expectedActiveSequence;
        BOOL accepted = managerSame && navigationSame && windowSame &&
            sceneSame && targetAlive &&
            settledStack == MFQRD1ExpectedChatStackCount &&
            rootClassMatches && topClassMatches && topChanged &&
            noInterveningFullPush;
        NSLog(@"[MeiFlow] quick-reply-d1 event=activation phase=settled sequence=%llu delayMilliseconds=450 accepted=%d retryAllowed=0 fallbackAttempted=0 managerAlive=%d managerSame=%d targetAlive=%d navigationAlive=%d navigationSame=%d windowSame=%d sceneSame=%d stackCount=%ld stackDidNotGrow=%d rootClassMatches=%d topClass=%@ topToken=%@ topClassMatches=%d topChanged=%d noInterveningFullPush=%d expectedActiveSequence=%llu observedLatestSequence=%llu privateInvocation=1 contentCaptured=0 fieldRead=0",
              (unsigned long long)sequence,
              accepted,
              settledManager != nil,
              managerSame,
              targetAlive,
              settledNavigationController != nil,
              navigationSame,
              windowSame,
              sceneSame,
              (long)settledStack,
              settledStack == MFQRD1ExpectedChatStackCount,
              rootClassMatches,
              MFQRD1ClassName(settledTop),
              MFQRD1OpaqueObjectToken(settledTop),
              topClassMatches,
              topChanged,
              noInterveningFullPush,
              (unsigned long long)expectedActiveSequence,
              (unsigned long long)settledLatestSequence);
    });
}

- (void)observeSettledUserNavigationWithSequence:(uint64_t)sequence
                                          manager:(id)manager
                                          contact:(id)contact
                             navigationController:(id)navigationController
                                         animated:(BOOL)animated
                                   jumpWasPresent:(BOOL)jumpWasPresent
                                 beforeStackCount:(NSInteger)beforeStackCount
                                      beforeWindow:(id)beforeWindow
                                       beforeScene:(id)beforeScene
                               noLaterPushObserved:(BOOL)noLaterPushObserved {
    if (!NSThread.isMainThread || self.activationInvocationInProgress ||
        self.oneShotConsumed || !self.diagnosticArmed ||
        !self.fullNavigationHookAdmitted) {
        return;
    }
    // A full-Push that started before the explicit arm can still have a
    // pending 450 ms settled callback. It is stale evidence and must neither
    // seed nor consume the freshly armed A/B/A diagnostic.
    if (sequence <= self.armBaselineSequence) {
        return;
    }

    UIWindow *currentWindow = nil;
    UIWindowScene *currentScene = nil;
    UIViewController *currentTop = nil;
    BOOL baseMatches = animated && !jumpWasPresent &&
        [self baseCandidateMatchesWithManager:manager
                                     contact:contact
                        navigationController:navigationController
                            beforeStackCount:beforeStackCount
                                 beforeWindow:beforeWindow
                                  beforeScene:beforeScene
                          noLaterPushObserved:noLaterPushObserved
                                currentWindow:&currentWindow
                                 currentScene:&currentScene
                                   currentTop:&currentTop];
    if (!baseMatches) {
        if (self.patternStage == MFQRD1PatternStageWaitingForFirstA) {
            if (!self.ignoredCandidateLogged) {
                self.ignoredCandidateLogged = YES;
                Class listControllerClass = NSClassFromString(
                    MFQRD1ListControllerClassName);
                Class chatControllerClass = NSClassFromString(
                    MFQRD1ChatControllerClassName);
                UIViewController *candidateRoot =
                    MFQRD1NavigationRoot(navigationController);
                UIViewController *candidateTop =
                    MFQRD1NavigationTop(navigationController);
                BOOL rootClassMatches = listControllerClass != Nil &&
                    [candidateRoot isKindOfClass:listControllerClass];
                BOOL topClassMatches = chatControllerClass != Nil &&
                    [candidateTop isKindOfClass:chatControllerClass];
                BOOL dockEligible = [[MFWeChatConversationAdapter
                    sharedAdapter]
                    isVerifiedDockEligibleNativeConversationObject:contact];
                NSLog(@"[MeiFlow] quick-reply-d1 event=candidate-ignored sequence=%llu main=%d animated=%d jumpPresent=%d beforeStackCount=%ld settledStackCount=%ld rootClassMatches=%d topClassMatches=%d noLaterPushObserved=%d hookAdmitted=%d verifiedDockEligible=%d bounded=1 oneShotConsumed=0 privateInvocation=0 contentCaptured=0 fieldRead=0",
                      (unsigned long long)sequence,
                      NSThread.isMainThread,
                      animated,
                      jumpWasPresent,
                      (long)beforeStackCount,
                      (long)MFQRD1NavigationStackCount(navigationController),
                      rootClassMatches,
                      topClassMatches,
                      noLaterPushObserved,
                      self.fullNavigationHookAdmitted,
                      dockEligible);
            }
            return;
        }
        [self consumeWithReason:@"native-sequence-contract"
                       sequence:sequence];
        return;
    }

    if (self.patternStage == MFQRD1PatternStageWaitingForFirstA) {
        if (sequence != self.armBaselineSequence + 1) {
            [self consumeWithReason:@"first-post-arm-sequence-gap"
                           sequence:sequence];
            return;
        }
        self.managerAnchor = manager;
        self.firstContactAnchor = contact;
        self.navigationAnchor = navigationController;
        self.windowAnchor = currentWindow;
        self.sceneAnchor = currentScene;
        self.navigationRuntimeClass = object_getClass(navigationController);
        self.lastPatternSequence = sequence;
        self.patternStage = MFQRD1PatternStageWaitingForB;
        [self logPatternProgress:@"first-a"
                       sequence:sequence
                        manager:manager
                        contact:contact
           navigationController:navigationController
                         window:currentWindow
                          scene:currentScene];
        return;
    }

    if (sequence != self.lastPatternSequence + 1) {
        [self consumeWithReason:@"non-contiguous-native-sequence"
                       sequence:sequence];
        return;
    }

    BOOL sharedAnchorsMatch = manager == self.managerAnchor &&
        navigationController == self.navigationAnchor &&
        object_getClass(navigationController) == self.navigationRuntimeClass &&
        currentWindow == self.windowAnchor &&
        currentScene == self.sceneAnchor;
    if (!sharedAnchorsMatch) {
        [self consumeWithReason:@"shared-anchor-mismatch"
                       sequence:sequence];
        return;
    }

    if (self.patternStage == MFQRD1PatternStageWaitingForB) {
        id firstContact = self.firstContactAnchor;
        if (firstContact == nil || contact == firstContact) {
            [self consumeWithReason:@"second-contact-not-distinct"
                           sequence:sequence];
            return;
        }
        self.targetContactAnchor = contact;
        self.lastPatternSequence = sequence;
        self.patternStage = MFQRD1PatternStageWaitingForSecondA;
        [self logPatternProgress:@"target-b"
                       sequence:sequence
                        manager:manager
                        contact:contact
           navigationController:navigationController
                         window:currentWindow
                          scene:currentScene];
        return;
    }

    if (contact != self.firstContactAnchor) {
        [self consumeWithReason:@"third-contact-not-first-a"
                       sequence:sequence];
        return;
    }
    [self logPatternProgress:@"second-a"
                   sequence:sequence
                    manager:manager
                    contact:contact
       navigationController:navigationController
                     window:currentWindow
                      scene:currentScene];
    // Consume before arming so no fourth user event can be interpreted as a
    // second pattern. The extra bounded delay gives top/stack and the global
    // full-Push sequence one final no-intervening-navigation check.
    self.oneShotConsumed = YES;
    self.diagnosticArmed = NO;
    __weak typeof(self) weakSelf = self;
    __weak id weakCurrentContact = contact;
    __weak UIViewController *weakCurrentTop = currentTop;
    dispatch_after(dispatch_time(
        DISPATCH_TIME_NOW,
        (int64_t)(MFQRD1ActivationArmDelay * NSEC_PER_SEC)),
        dispatch_get_main_queue(), ^{
        typeof(self) strongSelf = weakSelf;
        id strongCurrentContact = weakCurrentContact;
        UIViewController *strongCurrentTop = weakCurrentTop;
        uint64_t latestSequence = atomic_load_explicit(
            &MFQRD1LatestFullNavigationSequence,
            memory_order_acquire);
        BOOL topStillCurrent = strongCurrentTop != nil &&
            strongCurrentTop == MFQRD1NavigationTop(
                strongSelf.navigationAnchor);
        if (strongSelf == nil || strongCurrentContact == nil ||
            !topStillCurrent || latestSequence != sequence) {
            [strongSelf consumeWithReason:@"arm-intervening-navigation"
                                 sequence:sequence];
            return;
        }
        NSLog(@"[MeiFlow] quick-reply-d1 event=activation-armed sequence=%llu armDelayMilliseconds=100 topStillCurrent=1 noInterveningFullPush=1 oneShotConsumed=1 retryAllowed=0 privateInvocation=0 contentCaptured=0 fieldRead=0",
              (unsigned long long)sequence);
        [strongSelf attemptActivationForSequence:sequence
                                  currentContact:strongCurrentContact
                                      currentTop:strongCurrentTop];
    });
}

@end
