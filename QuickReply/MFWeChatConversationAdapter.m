#import "MFWeChatConversationAdapter.h"
#import "MFQuickReplyDockProjectionPolicy.h"
#import "MFWeChatAvatarProvider.h"
#import "MFWeChatConversationKindProbe.h"
#import "MFWeChatDockEligibilityProbe.h"
#import "MFWeChatExistingSurfaceConnector.h"
#import "MFGlobalDockActivationCoordinator.h"
#import "MFWeChatNicknameProvider.h"
#import "MFWeChatStableIdentityProbe.h"
#import "MFQuickReplyTransport.h"

#import <UIKit/UIKit.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import <stdatomic.h>
#import <stdint.h>
#import <stdlib.h>
#import <string.h>

static NSString * const MFWeChatConversationAdapterIdentifier =
    @"wechat-8.0.75.33-observed-contact-v1";
static NSString * const MFWeChatConversationClassName = @"CContact";
static NSString * const MFWeChatListControllerClassName =
    @"NewMainFrameViewController";
static NSString * const MFWeChatExpectedVersion = @"8.0.75";
static NSString * const MFWeChatExpectedBuild = @"8.0.75.33";
static NSUInteger const MFWeChatRegistryDiagnosticMaximum = 32;
static NSUInteger const MFWeChatAvatarMaximumAttemptCount = 3;
static NSTimeInterval const MFWeChatListVisibilityObservationInterval = 0.50;
static NSTimeInterval const MFWeChatUnreadEventDebounceInterval = 0.18;

static _Atomic(uint64_t) MFWeChatRegistryDiagnosticSequence = 0;
static _Atomic(BOOL) MFWeChatRegistryDiagnosticSuppressionLogged = NO;
static _Atomic(uint64_t) MFWeChatAvatarDiagnosticCount = 0;
static _Atomic(BOOL) MFWeChatAvatarDiagnosticSuppressionLogged = NO;
static _Atomic(uint64_t) MFWeChatListVisibilityDiagnosticCount = 0;
static _Atomic(uint64_t) MFWeChatIdentityComparisonDiagnosticCount = 0;
static _Atomic(uint64_t) MFWeChatActivationAnchorDiagnosticCount = 0;
static _Atomic(uint64_t) MFWeChatUnreadRefreshDiagnosticCount = 0;

typedef int64_t (*MFWeChatUnreadCountIMP)(id, SEL, id);

static Method MFWeChatAdapterExactInstanceMethod(Class cls, SEL selector) {
    if (cls == Nil || selector == NULL) {
        return NULL;
    }
    unsigned int count = 0;
    Method *methods = class_copyMethodList(cls, &count);
    Method exact = NULL;
    for (unsigned int index = 0; index < count; index += 1) {
        if (method_getName(methods[index]) == selector) {
            exact = methods[index];
            break;
        }
    }
    free(methods);
    return exact;
}

static NSDictionary<NSString *, id> *
MFWeChatAdapterProbeContactReresolution(
    id managerProxy,
    NSString *internalUsername
) {
    BOOL attempted = managerProxy != nil && internalUsername.length > 0;
    BOOL signatureContract = NO;
    BOOL invoked = NO;
    BOOL sessionInfoExact = NO;
    BOOL contactContract = NO;
    BOOL contactExact = NO;
    BOOL exceptionCaught = NO;
    id resolvedContact = nil;
    if (attempted) {
        @try {
            SEL lookupSelector = NSSelectorFromString(@"GetSessionByUserName:");
            NSMethodSignature *signature =
                [managerProxy methodSignatureForSelector:lookupSelector];
            signatureContract = signature != nil &&
                signature.numberOfArguments == 3 &&
                strcmp(signature.methodReturnType, "@") == 0 &&
                strcmp([signature getArgumentTypeAtIndex:2], "@") == 0;
            if (signatureContract) {
                NSInvocation *invocation =
                    [NSInvocation invocationWithMethodSignature:signature];
                invocation.target = managerProxy;
                invocation.selector = lookupSelector;
                id argument = internalUsername;
                [invocation setArgument:&argument atIndex:2];
                [invocation invoke];
                __unsafe_unretained id sessionInfo = nil;
                [invocation getReturnValue:&sessionInfo];
                invoked = YES;
                Class sessionInfoClass = NSClassFromString(@"MMSessionInfo");
                sessionInfoExact = sessionInfo != nil &&
                    sessionInfoClass != Nil &&
                    object_getClass(sessionInfo) == sessionInfoClass;
                SEL contactSelector = NSSelectorFromString(@"m_contact");
                Method contactMethod = MFWeChatAdapterExactInstanceMethod(
                    sessionInfoClass, contactSelector);
                const char *contactTypes = contactMethod == NULL ? NULL :
                    method_getTypeEncoding(contactMethod);
                contactContract = sessionInfoExact && contactMethod != NULL &&
                    contactTypes != NULL &&
                    strcmp(contactTypes, "@16@0:8") == 0 &&
                    method_getNumberOfArguments(contactMethod) == 2 &&
                    method_getImplementation(contactMethod) != NULL;
                if (contactContract) {
                    id contact = ((id (*)(id, SEL))
                        method_getImplementation(contactMethod))(
                            sessionInfo, contactSelector);
                    Class contactClass =
                        NSClassFromString(MFWeChatConversationClassName);
                    contactExact = contact != nil && contactClass != Nil &&
                        object_getClass(contact) == contactClass;
                    if (contactExact) {
                        resolvedContact = contact;
                    }
                }
            }
        } @catch (__unused NSException *exception) {
            exceptionCaught = YES;
        }
    }
    return @{
        @"attempted": @(attempted),
        @"signatureContract": @(signatureContract),
        @"invoked": @(invoked),
        @"sessionInfoExact": @(sessionInfoExact),
        @"contactContract": @(contactContract),
        @"contactExact": @(contactExact),
        @"exceptionCaught": @(exceptionCaught),
        @"resolvedContact": resolvedContact ?: NSNull.null
    };
}

static BOOL MFWeChatAdapterStableIdentityMatches(
    id leftContact,
    id rightContact,
    BOOL *contractMatched
) {
    if (contractMatched != NULL) {
        *contractMatched = NO;
    }
    MFWeChatStableIdentityProbeResult *left =
        MFWeChatProbeStableIdentity(leftContact);
    MFWeChatStableIdentityProbeResult *right =
        MFWeChatProbeStableIdentity(rightContact);
    BOOL contract = left.contractMatched && right.contractMatched &&
        left.identifierAccepted && right.identifierAccepted &&
        left.diagnosticHMACToken.length == 64 &&
        right.diagnosticHMACToken.length == 64;
    BOOL matched = contract &&
        [left.diagnosticHMACToken isEqualToString:
            right.diagnosticHMACToken];
    if (contractMatched != NULL) {
        *contractMatched = contract;
    }
    uint64_t sequence = atomic_fetch_add_explicit(
        &MFWeChatIdentityComparisonDiagnosticCount,
        1,
        memory_order_relaxed) + 1;
    if (sequence <= 64) {
        NSLog(@"[MeiFlow] quick-reply-contact-identity event=compared sequence=%llu leftContract=%d leftInvocation=%d leftAccepted=%d leftReason=%lu rightContract=%d rightInvocation=%d rightAccepted=%d rightReason=%lu comparisonContract=%d matched=%d affectsAdmission=1 affectsAcceptance=1 anchorMutated=0 activeKeyMutated=0 identityLogged=0 usernameLogged=0 nicknameLogged=0",
              sequence,
              left.contractMatched,
              left.privateInvocationPerformed,
              left.identifierAccepted,
              (unsigned long)left.reason,
              right.contractMatched,
              right.privateInvocationPerformed,
              right.identifierAccepted,
              (unsigned long)right.reason,
              contract,
              matched);
    }
    return matched;
}

static BOOL MFWeChatAdapterUnreadManagerContract(id managerProxy) {
    if (managerProxy == nil) {
        return NO;
    }
    Class wrapperClass = NSClassFromString(@"MMServiceWrapper");
    if (wrapperClass == Nil || object_getClass(managerProxy) != wrapperClass) {
        return NO;
    }
    @try {
        SEL selector = NSSelectorFromString(@"getUnreadCountInSession:");
        NSMethodSignature *signature =
            [managerProxy methodSignatureForSelector:selector];
        return signature != nil &&
            signature.numberOfArguments == 3 &&
            strcmp(signature.methodReturnType, "q") == 0 &&
            strcmp([signature getArgumentTypeAtIndex:2], "@") == 0;
    } @catch (__unused NSException *exception) {
        return NO;
    }
}

@interface MFWeChatConversationAdapter ()

@property (nonatomic, copy, readwrite) NSString *platformIdentifier;
@property (nonatomic, copy, readwrite) NSString *adapterIdentifier;
@property (nonatomic, copy, readwrite) NSString
    *processGenerationIdentifier;
@property (nonatomic, strong, readwrite)
    MFInProcessConversationRegistry *conversationRegistry;
// Platform-private anchors never enter the shared registry.
@property (nonatomic, strong)
    NSMapTable<id, MFQuickReplySessionKey *> *objectToKey;
@property (nonatomic, strong)
    NSMapTable<MFQuickReplySessionKey *, id> *keyToObject;
@property (nonatomic, strong)
    NSMapTable<MFQuickReplySessionKey *, id> *keyToNavigationContext;
@property (nonatomic, strong)
    NSMapTable<MFQuickReplySessionKey *, id> *keyToManager;
@property (nonatomic, weak, nullable) UINavigationController
    *enumeratedNavigationContext;
@property (nonatomic, weak, nullable) id enumeratedManagerProxy;
@property (nonatomic, weak, nullable) id enumeratedSessionManagerProxy;
@property (nonatomic, assign) BOOL enumeratedActivationContextComplete;
@property (nonatomic, strong)
    NSMutableDictionary<NSString *, MFQuickReplySessionKey *> *keyByHandle;
@property (nonatomic, strong)
    NSMutableDictionary<NSString *, MFQuickReplySessionKey *>
        *keyByStableIdentityToken;
@property (nonatomic, strong)
    NSMutableDictionary<MFQuickReplySessionKey *, NSString *>
        *stableIdentityTokenByKey;
@property (nonatomic, strong)
    NSMutableDictionary<MFQuickReplySessionKey *, NSData *> *avatarDataByKey;
@property (nonatomic, strong)
    NSMutableDictionary<MFQuickReplySessionKey *, NSNumber *>
        *avatarAttemptCountByKey;
@property (nonatomic, strong)
    NSMutableDictionary<MFQuickReplySessionKey *, NSString *>
        *internalUsernameByKey;
@property (nonatomic, strong)
    NSMutableDictionary<MFQuickReplySessionKey *, NSNumber *>
        *unreadStateByKey;
@property (nonatomic, strong)
    NSMutableSet<MFQuickReplySessionKey *> *avatarRetryPendingKeys;
@property (nonatomic, copy, nullable) MFQuickReplySessionKey
    *publishedActiveKey;
@property (nonatomic, assign) uint64_t transportRevision;
// A new WeChat generation starts with value-only state but no native evidence.
// This internal name is intentional: the wire field is still named
// `rebindComplete` for protocol compatibility, but it means only that the
// first current-generation native observation finished its kind/eligibility
// checks. It never means that all WeChat conversations were enumerated.
@property (nonatomic, assign) BOOL firstNativeObservationComplete;
@property (nonatomic, copy, nullable) void
    (^snapshotUpdateHandlerBlock)(NSDictionary<NSString *, id> *snapshot);
@property (nonatomic, assign) uint64_t listVisibilityObservationGeneration;
@property (nonatomic, assign) uint64_t unreadRefreshGeneration;
@property (nonatomic, assign) uint64_t unreadEventDebounceGeneration;
@property (nonatomic, assign) BOOL unreadUpdateInFlight;
// Platform-private staged evidence. A verified non-brand result is cached so
// the private getter is not repeated. In this adapter, the exact native chat
// navigation observation plus verified NonGroup and verified NonBrand evidence
// together form the current version-pinned personal-chat admission contract.
@property (nonatomic, strong)
    NSMutableDictionary<MFQuickReplySessionKey *, NSValue *>
        *brandProbeResultByKey;

- (void)publishQuickReplySnapshotIfConfigured;
- (NSSet<NSString *> *)projectedOpaqueHandles;
- (BOOL)prepareRegistryCapacityForNewSession:(BOOL *)evicted;
- (void)pruneUnavailableAnchors;
- (void)armListVisibilityObservationForActiveKey:
            (MFQuickReplySessionKey *)activeKey
                             navigationController:(id)navigationController;
- (void)armForegroundUnreadRefresh;
- (void)refreshForegroundUnreadForGeneration:(uint64_t)generation;
- (void)emitGlobalDockDiagnosticForNavigationController:
            (nullable id)navigationController
                                                   manager:(nullable id)manager
                                          listManagerProxy:
            (nullable id)listManagerProxy;
@end

static BOOL MFWeChatAdapterHostMatches(void) {
    NSDictionary<NSString *, id> *info = NSBundle.mainBundle.infoDictionary;
    return [NSBundle.mainBundle.bundleIdentifier
                isEqualToString:MFConversationPlatformWeChatIdentifier] &&
        [info[@"CFBundleShortVersionString"]
            isEqual:MFWeChatExpectedVersion] &&
        [info[@"CFBundleVersion"] isEqual:MFWeChatExpectedBuild];
}

static UINavigationController *MFWeChatAdapterNavigation(id object) {
    return [object isKindOfClass:UINavigationController.class] ? object : nil;
}

static UIWindow *MFWeChatAdapterWindow(
    UINavigationController *navigation
) {
    @try {
        return navigation.isViewLoaded ? navigation.viewIfLoaded.window : nil;
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

static UIWindow *MFWeChatAdapterForegroundWindow(void) {
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class] ||
            scene.activationState != UISceneActivationStateForegroundActive) {
            continue;
        }
        UIWindow *candidate = nil;
        for (UIWindow *window in ((UIWindowScene *)scene).windows) {
            if (window.hidden || window.alpha <= 0.01 ||
                window.windowLevel != UIWindowLevelNormal) {
                continue;
            }
            if (candidate == nil || window.isKeyWindow) {
                candidate = window;
            }
        }
        if (candidate != nil) {
            return candidate;
        }
    }
    return nil;
}

static UIViewController *MFWeChatAdapterVisibleController(
    UIViewController *root
) {
    UIViewController *controller = root;
    for (NSUInteger depth = 0; controller != nil && depth < 16;
         depth += 1) {
        UIViewController *next = controller.presentedViewController;
        if (next == nil &&
            [controller isKindOfClass:UINavigationController.class]) {
            next = ((UINavigationController *)controller)
                .visibleViewController;
        }
        if (next == nil &&
            [controller isKindOfClass:UITabBarController.class]) {
            next = ((UITabBarController *)controller)
                .selectedViewController;
        }
        if (next == nil || next == controller) {
            break;
        }
        controller = next;
    }
    return controller;
}

static BOOL MFWeChatAdapterContainsController(
    UIViewController *root,
    UIViewController *target
) {
    if (root == nil || target == nil) {
        return NO;
    }
    NSMutableArray<UIViewController *> *queue = [NSMutableArray
        arrayWithObject:root];
    NSHashTable<UIViewController *> *visited = [NSHashTable
        hashTableWithOptions:NSHashTableObjectPointerPersonality];
    for (NSUInteger index = 0;
         index < queue.count && index < 64; index += 1) {
        UIViewController *controller = queue[index];
        if (controller == target) {
            return YES;
        }
        if ([visited containsObject:controller]) {
            continue;
        }
        [visited addObject:controller];
        NSMutableArray<UIViewController *> *children = [NSMutableArray
            arrayWithArray:controller.childViewControllers ?: @[]];
        if ([controller isKindOfClass:UINavigationController.class]) {
            [children addObjectsFromArray:
                ((UINavigationController *)controller).viewControllers ?: @[]];
        }
        if ([controller isKindOfClass:UITabBarController.class]) {
            [children addObjectsFromArray:
                ((UITabBarController *)controller).viewControllers ?: @[]];
        }
        for (UIViewController *child in children) {
            if (child != nil && ![visited containsObject:child] &&
                queue.count < 64) {
                [queue addObject:child];
            }
        }
    }
    return NO;
}

static BOOL MFWeChatAdapterListSurfaceMatches(
    UINavigationController *navigation
) {
    if (!MFWeChatAdapterHostMatches() || navigation == nil) {
        return NO;
    }
    NSArray<UIViewController *> *stack = navigation.viewControllers;
    UIViewController *root = stack.firstObject;
    UIViewController *top = navigation.topViewController;
    UIWindow *window = MFWeChatAdapterWindow(navigation);
    Class listClass = NSClassFromString(MFWeChatListControllerClassName);
    return listClass != Nil && stack.count == 1 && root != nil &&
        root == top && [root isKindOfClass:listClass] &&
        navigation.isViewLoaded && navigation.viewIfLoaded.window == window &&
        window != nil && window.windowScene != nil;
}

static NSData *MFWeChatDefaultConversationAvatarData(void) {
    NSCAssert(NSThread.isMainThread,
              @"Placeholder avatar requires main thread.");
    static NSData *placeholderData;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        CGSize size = CGSizeMake(96.0, 96.0);
        UIGraphicsBeginImageContextWithOptions(size, YES, 1.0);
        [[UIColor colorWithRed:0.89 green:0.91 blue:0.94 alpha:1.0] setFill];
        UIRectFill((CGRect){CGPointZero, size});
        [[UIColor colorWithRed:0.62 green:0.66 blue:0.72 alpha:1.0] setFill];
        [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(32.0, 19.0,
                                                           32.0, 32.0)] fill];
        [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(20.0, 56.0,
                                                            56.0, 31.0)
                                    cornerRadius:15.5] fill];
        UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
        UIGraphicsEndImageContext();
        NSData *encoded = image == nil ? nil : UIImagePNGRepresentation(image);
        if (encoded.length > 0 &&
            encoded.length <= MFQuickReplyMaximumAvatarBytes) {
            placeholderData = [encoded copy];
        }
    });
    return placeholderData;
}

@implementation MFWeChatConversationAdapter

+ (instancetype)sharedAdapter {
    static MFWeChatConversationAdapter *adapter;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        adapter = [MFWeChatConversationAdapter new];
    });
    return adapter;
}

- (instancetype)init {
    self = [super init];
    if (self != nil) {
        _platformIdentifier = MFConversationPlatformWeChatIdentifier;
        _adapterIdentifier = MFWeChatConversationAdapterIdentifier;
        _processGenerationIdentifier = NSUUID.UUID.UUIDString;
        _conversationRegistry = [[MFInProcessConversationRegistry alloc]
            initWithPlatformIdentifier:_platformIdentifier
                      adapterIdentifier:_adapterIdentifier
             processGenerationIdentifier:_processGenerationIdentifier
                  maximumRecordCount:MFQuickReplyMaximumRecordCount];
        NSPointerFunctionsOptions objectKeyOptions =
            NSPointerFunctionsWeakMemory |
            NSPointerFunctionsObjectPointerPersonality;
        _objectToKey = [[NSMapTable alloc]
            initWithKeyOptions:objectKeyOptions
                  valueOptions:NSPointerFunctionsStrongMemory
                      capacity:MFQuickReplyMaximumRecordCount];
        _keyToObject = [[NSMapTable alloc]
            initWithKeyOptions:NSPointerFunctionsStrongMemory
                  valueOptions:NSPointerFunctionsWeakMemory
                      capacity:MFQuickReplyMaximumRecordCount];
        _keyToNavigationContext = [[NSMapTable alloc]
            initWithKeyOptions:NSPointerFunctionsStrongMemory
                  valueOptions:NSPointerFunctionsWeakMemory
                      capacity:MFQuickReplyMaximumRecordCount];
        _keyToManager = [[NSMapTable alloc]
            initWithKeyOptions:NSPointerFunctionsStrongMemory
                  valueOptions:NSPointerFunctionsWeakMemory
                      capacity:MFQuickReplyMaximumRecordCount];
        _keyByHandle = [NSMutableDictionary dictionary];
        _keyByStableIdentityToken = [NSMutableDictionary dictionary];
        _stableIdentityTokenByKey = [NSMutableDictionary dictionary];
        _avatarDataByKey = [NSMutableDictionary dictionary];
        _avatarAttemptCountByKey = [NSMutableDictionary dictionary];
        _internalUsernameByKey = [NSMutableDictionary dictionary];
        _unreadStateByKey = [NSMutableDictionary dictionary];
        _avatarRetryPendingKeys = [NSMutableSet set];
        _brandProbeResultByKey = [NSMutableDictionary dictionary];
    }
    return self;
}

- (void)scheduleListVisibilityObservationForActiveKey:
            (MFQuickReplySessionKey *)activeKey
                             navigationController:
            (UINavigationController *)navigation
                                              root:(UIViewController *)root
                                            window:(UIWindow *)window
                                             scene:(UIWindowScene *)scene
                                        generation:(uint64_t)generation {
    __weak typeof(self) weakSelf = self;
    __weak UINavigationController *weakNavigation = navigation;
    __weak UIViewController *weakRoot = root;
    __weak UIWindow *weakWindow = window;
    __weak UIWindowScene *weakScene = scene;
    dispatch_after(dispatch_time(
        DISPATCH_TIME_NOW,
        (int64_t)(MFWeChatListVisibilityObservationInterval * NSEC_PER_SEC)),
        dispatch_get_main_queue(), ^{
        typeof(self) strongSelf = weakSelf;
        UINavigationController *strongNavigation = weakNavigation;
        UIViewController *expectedRoot = weakRoot;
        UIWindow *expectedWindow = weakWindow;
        UIWindowScene *expectedScene = weakScene;
        if (strongSelf == nil ||
            strongSelf.listVisibilityObservationGeneration != generation ||
            ![strongSelf.publishedActiveKey isEqual:activeKey] ||
            [strongSelf.keyToNavigationContext objectForKey:activeKey] !=
                strongNavigation ||
            strongNavigation == nil || expectedRoot == nil ||
            expectedWindow == nil || expectedScene == nil ||
            !MFWeChatAdapterHostMatches()) {
            return;
        }

        NSArray<UIViewController *> *stack = strongNavigation.viewControllers;
        UIViewController *currentRoot = stack.firstObject;
        UIViewController *currentTop = strongNavigation.topViewController;
        UIWindow *currentWindow = MFWeChatAdapterWindow(strongNavigation);
        UIWindowScene *currentScene = currentWindow.windowScene;
        Class listClass = NSClassFromString(MFWeChatListControllerClassName);
        BOOL sameSurface = currentRoot == expectedRoot &&
            currentWindow == expectedWindow && currentScene == expectedScene;
        BOOL rootVisible = currentRoot.isViewLoaded &&
            currentRoot.viewIfLoaded.window == expectedWindow;
        BOOL listVisible = sameSurface && rootVisible && listClass != Nil &&
            stack.count == 1 && currentRoot == currentTop &&
            [currentRoot isKindOfClass:listClass];
        if (listVisible) {
            strongSelf.publishedActiveKey = nil;
            strongSelf.listVisibilityObservationGeneration += 1;
            [strongSelf publishQuickReplySnapshotIfConfigured];
            uint64_t diagnosticSequence = atomic_fetch_add_explicit(
                &MFWeChatListVisibilityDiagnosticCount,
                1,
                memory_order_relaxed) + 1;
            if (diagnosticSequence <= MFWeChatRegistryDiagnosticMaximum) {
                @try {
                    NSLog(@"[MeiFlow] quick-reply-surface event=list-visible selectedCleared=1 stack=1 rootEqualsTop=1 rootIsList=1 sameNavigation=1 sameRoot=1 sameWindow=1 sameScene=1 contentCaptured=0 identityLogged=0");
                } @catch (__unused NSException *exception) {
                }
            }
            [[MFGlobalDockActivationCoordinator sharedCoordinator]
                restoreOriginIfNavigationReturnedToRoot:strongNavigation];
            return;
        }
        if (!sameSurface || currentRoot == nil) {
            return;
        }
        [strongSelf
            scheduleListVisibilityObservationForActiveKey:activeKey
            navigationController:strongNavigation
            root:expectedRoot
            window:expectedWindow
            scene:expectedScene
            generation:generation];
    });
}

- (void)armListVisibilityObservationForActiveKey:
            (MFQuickReplySessionKey *)activeKey
                             navigationController:(id)navigationController {
    NSParameterAssert(NSThread.isMainThread);
    self.listVisibilityObservationGeneration += 1;
    uint64_t generation = self.listVisibilityObservationGeneration;
    UINavigationController *navigation =
        MFWeChatAdapterNavigation(navigationController);
    UIViewController *root = navigation.viewControllers.firstObject;
    UIWindow *window = MFWeChatAdapterWindow(navigation);
    UIWindowScene *scene = window.windowScene;
    Class listClass = NSClassFromString(MFWeChatListControllerClassName);
    BOOL admitted = MFWeChatAdapterHostMatches() && activeKey != nil &&
        [self.publishedActiveKey isEqual:activeKey] && navigation != nil &&
        [self.keyToNavigationContext objectForKey:activeKey] == navigation &&
        root != nil && listClass != Nil && [root isKindOfClass:listClass] &&
        window != nil && scene != nil;
    if (!admitted) {
        return;
    }
    [self scheduleListVisibilityObservationForActiveKey:activeKey
                                  navigationController:navigation
                                                   root:root
                                                 window:window
                                                  scene:scene
                                             generation:generation];
}

- (void)armForegroundUnreadRefresh {
    NSParameterAssert(NSThread.isMainThread);
    self.unreadRefreshGeneration += 1;
    self.unreadEventDebounceGeneration += 1;
    self.unreadUpdateInFlight = NO;
    NSLog(@"[MeiFlow] quick-reply-unread-refresh event=armed mode=wechat-event debounceMs=180 baselines=%lu currentGeneration=1 listOnly=0 identityLogged=0 unreadCountsLogged=0 contentCaptured=0",
          (unsigned long)self.unreadStateByKey.count);
}

- (void)refreshForegroundUnreadForGeneration:(uint64_t)generation {
    NSParameterAssert(NSThread.isMainThread);
    if (self.unreadRefreshGeneration != generation ||
        self.unreadUpdateInFlight ||
        UIApplication.sharedApplication.applicationState !=
            UIApplicationStateActive) {
        return;
    }
    id sessionManager = self.enumeratedSessionManagerProxy;
    if (!self.enumeratedActivationContextComplete ||
        !MFWeChatAdapterUnreadManagerContract(sessionManager)) {
        return;
    }

    NSArray<MFQuickReplySessionRecord *> *records =
        self.conversationRegistry.snapshot.records;
    if (records.count == 0 ||
        records.count > MFQuickReplyMaximumRecordCount) {
        return;
    }
    SEL unreadSelector =
        NSSelectorFromString(@"getUnreadCountInSession:");
    NSMutableDictionary<MFQuickReplySessionKey *, NSNumber *> *observed =
        [NSMutableDictionary dictionaryWithCapacity:records.count];
    BOOL scanComplete = YES;
    NSUInteger exceptionCount = 0;
    for (MFQuickReplySessionRecord *record in records) {
        MFQuickReplySessionKey *key = record.key;
        NSString *username = self.internalUsernameByKey[key];
        NSString *handle = key.opaqueSessionToken;
        if (key == nil || username.length == 0 ||
            handle.length != 36 ||
            [[NSUUID alloc] initWithUUIDString:handle] == nil) {
            scanComplete = NO;
            break;
        }
        int64_t unreadCount = -1;
        @try {
            unreadCount =
                ((MFWeChatUnreadCountIMP)(void *)objc_msgSend)(
                    sessionManager,
                    unreadSelector,
                    username);
        } @catch (__unused NSException *exception) {
            exceptionCount += 1;
            scanComplete = NO;
            break;
        }
        if (unreadCount < 0) {
            scanComplete = NO;
            break;
        }
        BOOL hasUnread = unreadCount > 0;
        observed[key] = @(hasUnread);
    }
    if (!scanComplete || observed.count != records.count) {
        uint64_t sequence = atomic_fetch_add_explicit(
            &MFWeChatUnreadRefreshDiagnosticCount,
            1,
            memory_order_relaxed) + 1;
        if (sequence <= 32) {
            NSLog(@"[MeiFlow] quick-reply-unread-refresh event=scan-rejected records=%lu observed=%lu exceptions=%lu signatureMatched=1 listVisible=1 deltaSubmitted=0 identityLogged=0 unreadCountsLogged=0 contentCaptured=0",
                  (unsigned long)records.count,
                  (unsigned long)observed.count,
                  (unsigned long)exceptionCount);
        }
        return;
    }

    NSMutableArray<NSDictionary<NSString *, id> *> *wireChanges =
        [NSMutableArray array];
    NSMutableDictionary<MFQuickReplySessionKey *, NSNumber *> *changedStates =
        [NSMutableDictionary dictionary];
    for (MFQuickReplySessionKey *key in observed) {
        NSNumber *previous = self.unreadStateByKey[key];
        NSNumber *current = observed[key];
        if (previous == nil) {
            self.unreadStateByKey[key] = current;
            continue;
        }
        if (previous.boolValue == current.boolValue) {
            continue;
        }
        NSString *handle = key.opaqueSessionToken;
        BOOL hasUnread = current.boolValue;
        [wireChanges addObject:@{
            @"opaqueHandle": handle,
            @"hasUnread": @(hasUnread)
        }];
        changedStates[key] = @(hasUnread);
    }
    if (wireChanges.count == 0) {
        return;
    }

    NSArray<NSDictionary<NSString *, id> *> *changes = [wireChanges copy];
    NSDictionary<MFQuickReplySessionKey *, NSNumber *> *states =
        [changedStates copy];
    self.unreadUpdateInFlight = YES;
    __weak typeof(self) weakSelf = self;
    BOOL submitted = [MFQuickReplyTransport
        publishClientUnreadStateChanges:changes
        completion:^(BOOL accepted) {
        typeof(self) strongSelf = weakSelf;
        if (strongSelf == nil ||
            strongSelf.unreadRefreshGeneration != generation) {
            return;
        }
        strongSelf.unreadUpdateInFlight = NO;
        if (accepted) {
            for (MFQuickReplySessionKey *key in states) {
                if ([strongSelf.keyByHandle[
                        key.opaqueSessionToken] isEqual:key]) {
                    strongSelf.unreadStateByKey[key] = states[key];
                }
            }
        }
        NSLog(@"[MeiFlow] quick-reply-unread-refresh event=delta-completed changes=%lu accepted=%d identityLogged=0 unreadCountsLogged=0 contentCaptured=0",
              (unsigned long)changes.count,
              accepted);
    }];
    if (!submitted) {
        self.unreadUpdateInFlight = NO;
    }
    NSLog(@"[MeiFlow] quick-reply-unread-refresh event=delta-detected records=%lu changes=%lu submitted=%d identityLogged=0 unreadCountsLogged=0 contentCaptured=0",
          (unsigned long)records.count,
          (unsigned long)changes.count,
          submitted);
}

- (void)noteForegroundUnreadStateMayHaveChanged {
    if (!NSThread.isMainThread) {
        __weak typeof(self) weakSelf = self;
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf noteForegroundUnreadStateMayHaveChanged];
        });
        return;
    }
    if (!MFWeChatAdapterHostMatches() ||
        self.unreadRefreshGeneration == 0 ||
        !self.enumeratedActivationContextComplete ||
        self.enumeratedSessionManagerProxy == nil) {
        return;
    }
    uint64_t refreshGeneration = self.unreadRefreshGeneration;
    self.unreadEventDebounceGeneration += 1;
    uint64_t debounceGeneration = self.unreadEventDebounceGeneration;
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(
        DISPATCH_TIME_NOW,
        (int64_t)(MFWeChatUnreadEventDebounceInterval * NSEC_PER_SEC)),
        dispatch_get_main_queue(), ^{
        typeof(self) strongSelf = weakSelf;
        if (strongSelf == nil ||
            strongSelf.unreadRefreshGeneration != refreshGeneration ||
            strongSelf.unreadEventDebounceGeneration != debounceGeneration) {
            return;
        }
        [strongSelf refreshForegroundUnreadForGeneration:refreshGeneration];
    });
}

- (void)removeAdapterAnchorForKey:(MFQuickReplySessionKey *)key {
    if (key == nil) {
        return;
    }
    // A weak native object can disappear before keyToObject is queried. Walk
    // the reverse map as well so eviction never leaves a stale object->key
    // entry behind.
    NSMutableArray<id> *objectsToRemove = [NSMutableArray array];
    for (id object in self.objectToKey.keyEnumerator) {
        if ([[self.objectToKey objectForKey:object] isEqual:key]) {
            [objectsToRemove addObject:object];
        }
    }
    for (id object in objectsToRemove) {
        [self.objectToKey removeObjectForKey:object];
    }
    id object = [self.keyToObject objectForKey:key];
    if (object != nil) {
        [self.objectToKey removeObjectForKey:object];
    }
    [self.keyToObject removeObjectForKey:key];
    [self.keyToNavigationContext removeObjectForKey:key];
    [self.keyToManager removeObjectForKey:key];
    [self.keyByHandle removeObjectForKey:key.opaqueSessionToken];
    NSString *stableIdentityToken = self.stableIdentityTokenByKey[key];
    if (stableIdentityToken.length > 0 &&
        [self.keyByStableIdentityToken[stableIdentityToken] isEqual:key]) {
        [self.keyByStableIdentityToken removeObjectForKey:stableIdentityToken];
    }
    [self.stableIdentityTokenByKey removeObjectForKey:key];
    [self.avatarDataByKey removeObjectForKey:key];
    [self.avatarAttemptCountByKey removeObjectForKey:key];
    [self.internalUsernameByKey removeObjectForKey:key];
    [self.unreadStateByKey removeObjectForKey:key];
    [self.avatarRetryPendingKeys removeObject:key];
    [self.brandProbeResultByKey removeObjectForKey:key];
    if ([self.publishedActiveKey isEqual:key]) {
        self.publishedActiveKey = nil;
        self.listVisibilityObservationGeneration += 1;
    }
}

- (BOOL)prepareRegistryCapacityForNewSession:(BOOL *)evicted {
    NSParameterAssert(NSThread.isMainThread);
    if (evicted != NULL) {
        *evicted = NO;
    }
    MFQuickReplyRegistrySnapshot *snapshot = self.conversationRegistry.snapshot;
    if (snapshot.records.count < self.conversationRegistry.maximumRecordCount) {
        return YES;
    }

    NSSet<MFQuickReplySessionKey *> *protectedKeys =
        self.publishedActiveKey == nil ? [NSSet set] :
        [NSSet setWithObject:self.publishedActiveKey];
    MFQuickReplySessionKey *evictedKey =
        [self.conversationRegistry
            evictLeastRecentlyObservedSessionKeyProtectingKeys:protectedKeys];
    if (evictedKey != nil) {
        [self removeAdapterAnchorForKey:evictedKey];
        if (evicted != NULL) {
            *evicted = YES;
        }
    }
    return self.conversationRegistry.snapshot.records.count <
        self.conversationRegistry.maximumRecordCount;
}

- (BOOL)avatarFailureCanRetry:
        (MFWeChatAvatarProviderResult *)result {
    return result.contractMatched && result.privateInvocationPerformed &&
        (result.reason == MFWeChatAvatarProviderReasonResultMismatch ||
         result.reason == MFWeChatAvatarProviderReasonEncodingFailed);
}

- (void)attemptAvatarForKey:(MFQuickReplySessionKey *)key
         conversationObject:(id)conversationObject
            publishOnSuccess:(BOOL)publishOnSuccess {
    NSParameterAssert(NSThread.isMainThread);
    if (key == nil || conversationObject == nil ||
        self.avatarDataByKey[key].length > 0) {
        return;
    }
    NSUInteger priorAttempts =
        [self.avatarAttemptCountByKey[key] unsignedIntegerValue];
    if (priorAttempts >= MFWeChatAvatarMaximumAttemptCount) {
        return;
    }
    NSUInteger attempt = priorAttempts + 1;
    self.avatarAttemptCountByKey[key] = @(attempt);
    MFWeChatAvatarProviderResult *result =
        MFWeChatCopyConversationAvatar(conversationObject);
    [self emitAvatarDiagnostic:result];
    if (result.avatarAccepted && result.avatarData.length > 0) {
        self.avatarDataByKey[key] = result.avatarData;
        [self.avatarRetryPendingKeys removeObject:key];
        if (publishOnSuccess) {
            [self publishQuickReplySnapshotIfConfigured];
        }
        return;
    }
    if (![self avatarFailureCanRetry:result] ||
        attempt >= MFWeChatAvatarMaximumAttemptCount ||
        [self.avatarRetryPendingKeys containsObject:key]) {
        return;
    }
    [self.avatarRetryPendingKeys addObject:key];
    NSTimeInterval delay = attempt == 1 ? 0.8 : 2.0;
    __weak typeof(self) weakSelf = self;
    __weak id weakConversationObject = conversationObject;
    dispatch_after(dispatch_time(
        DISPATCH_TIME_NOW,
        (int64_t)(delay * NSEC_PER_SEC)),
        dispatch_get_main_queue(), ^{
        typeof(self) strongSelf = weakSelf;
        id strongConversationObject = weakConversationObject;
        if (strongSelf == nil) {
            return;
        }
        [strongSelf.avatarRetryPendingKeys removeObject:key];
        if (strongConversationObject == nil ||
            [strongSelf.keyToObject objectForKey:key] !=
                strongConversationObject) {
            return;
        }
        MFQuickReplySessionRecord *record = [strongSelf recordForKey:key
            snapshot:strongSelf.conversationRegistry.snapshot];
        if (record == nil ||
            record.dockEligibilityEvidenceState !=
                MFQuickReplyEvidenceStateVerified ||
            record.dockEligibility !=
                MFQuickReplyDockEligibilityEligible) {
            return;
        }
        [strongSelf attemptAvatarForKey:key
                     conversationObject:strongConversationObject
                        publishOnSuccess:YES];
    });
}

- (void)emitAvatarDiagnostic:(MFWeChatAvatarProviderResult *)result {
    uint64_t sequence = atomic_fetch_add_explicit(
        &MFWeChatAvatarDiagnosticCount,
        1,
        memory_order_relaxed) + 1;
    if (sequence > MFWeChatRegistryDiagnosticMaximum) {
        if (!atomic_exchange_explicit(
                &MFWeChatAvatarDiagnosticSuppressionLogged,
                YES,
                memory_order_relaxed)) {
            @try {
                NSLog(@"[MeiFlow] quick-reply-avatar event=probe-suppressed maximum=32 bounded=1 privateInvocation=0 avatarBytesLogged=0 identityLogged=0");
            } @catch (__unused NSException *exception) {
            }
        }
        return;
    }
    @try {
        NSLog(@"[MeiFlow] quick-reply-avatar event=probe-result sequence=%llu contractMatched=%d privateInvocation=%d accepted=%d sourceWidth=%lu sourceHeight=%lu encodedBytes=%lu reason=%lu bounded=1 identityLogged=0 avatarBytesLogged=0 usernameLogged=0 displayNameLogged=0 urlLogged=0 messageLogged=0",
              (unsigned long long)sequence,
              result.contractMatched,
              result.privateInvocationPerformed,
              result.avatarAccepted,
              (unsigned long)result.sourcePixelWidth,
              (unsigned long)result.sourcePixelHeight,
              (unsigned long)result.avatarData.length,
              (unsigned long)result.reason);
    } @catch (__unused NSException *exception) {
    }
}

- (void)publishQuickReplySnapshotIfConfigured {
    NSParameterAssert(NSThread.isMainThread);
    void (^handler)(NSDictionary<NSString *, id> *) =
        self.snapshotUpdateHandlerBlock;
    if (handler == nil) {
        return;
    }
    self.transportRevision += 1;
    NSDictionary<NSString *, id> *snapshot =
        [self quickReplyTransportSnapshot];
    @try {
        handler(snapshot);
    } @catch (__unused NSException *exception) {
    }
}

- (NSSet<NSString *> *)projectedOpaqueHandles {
    NSParameterAssert(NSThread.isMainThread);
    NSDictionary<NSString *, id> *snapshot = [self quickReplyTransportSnapshot];
    NSArray<NSDictionary<NSString *, id> *> *items = snapshot[@"items"];
    NSMutableSet<NSString *> *handles = [NSMutableSet setWithCapacity:items.count];
    for (NSDictionary<NSString *, id> *item in items) {
        NSString *handle = [item[@"opaqueHandle"] isKindOfClass:NSString.class]
            ? item[@"opaqueHandle"] : nil;
        if (handle.length > 0) {
            [handles addObject:handle];
        }
    }
    return [handles copy];
}

- (void)pruneUnavailableAnchors {
    NSParameterAssert(NSThread.isMainThread);
    MFQuickReplyRegistrySnapshot *snapshot =
        self.conversationRegistry.snapshot;
    for (MFQuickReplySessionRecord *record in snapshot.records) {
        MFQuickReplySessionKey *key = record.key;
        if ([self.keyToObject objectForKey:key] != nil) {
            continue;
        }
        // Complete primary-list projections are value records first. Missing
        // or later-released CContact anchors disable activation but must not
        // erase their persisted visual entry.
        if ((record.capabilities & MFQuickReplySessionCapabilityEnumerated) !=
                0) {
            continue;
        }
        [self removeAdapterAnchorForKey:key];
        [self.conversationRegistry invalidateSessionKey:key];
    }
}

- (nullable MFQuickReplySessionRecord *)recordForKey:
        (MFQuickReplySessionKey *)key
                                            snapshot:
        (MFQuickReplyRegistrySnapshot *)snapshot {
    for (MFQuickReplySessionRecord *record in snapshot.records) {
        if ([record.key isEqual:key]) {
            return record;
        }
    }
    return nil;
}

- (void)emitObservationDiagnosticWithResult:
        (nullable MFQuickReplyApplyResult *)result
                                            snapshot:
        (MFQuickReplyRegistrySnapshot *)snapshot
                                                 key:
        (MFQuickReplySessionKey *)key
                                        kindAttempted:
        (BOOL)kindAttempted
                                          kindResult:
        (MFWeChatConversationKindProbeResult)kindResult
                                brandProbeAttempted:
        (BOOL)brandProbeAttempted
                                     brandProbeResult:
        (MFWeChatDockEligibilityProbeResult)brandProbeResult
                                               error:
        (nullable NSError *)error {
    MFQuickReplySessionRecord *record = [self recordForKey:key
                                                  snapshot:snapshot];
    uint64_t sequence = atomic_fetch_add_explicit(
        &MFWeChatRegistryDiagnosticSequence,
        1,
        memory_order_relaxed) + 1;
    if (sequence <= MFWeChatRegistryDiagnosticMaximum) {
        @try {
            NSLog(@"[MeiFlow] quick-reply-registry event=conversation-observed sequence=%llu accepted=%d created=%d recordCount=%lu active=%d capabilityMask=%lu kindProbeAttempted=%d kindContractMatched=%d kindPrivateInvocation=%d kindEvidenceState=%lu conversationKind=%lu kindProbeReason=%lu brandProbeAttempted=%d brandContractMatched=%d brandPrivateInvocation=%d brandEvidenceState=%lu brandContact=%d brandProbeReason=%lu dockEligibilityEvidenceState=%lu dockEligibility=%lu errorCode=%ld platform=wechat candidatePool=1 capabilityLogged=1 contentCaptured=0 persistence=0 ipc=0",
                  (unsigned long long)sequence,
                  result != nil,
                  result.wasCreated,
                  (unsigned long)snapshot.records.count,
                  [snapshot.activeKey isEqual:key],
                  (unsigned long)record.capabilities,
                  kindAttempted,
                  kindResult.contractMatched,
                  kindResult.privateInvocationPerformed,
                  (unsigned long)record.conversationKindEvidenceState,
                  (unsigned long)record.conversationKind,
                  (unsigned long)kindResult.reason,
                  brandProbeAttempted,
                  brandProbeResult.contractMatched,
                  brandProbeResult.privateInvocationPerformed,
                  (unsigned long)brandProbeResult.brandEvidenceState,
                  brandProbeResult.brandContact,
                  (unsigned long)brandProbeResult.reason,
                  (unsigned long)record.dockEligibilityEvidenceState,
                  (unsigned long)record.dockEligibility,
                  (long)error.code);
        } @catch (__unused NSException *exception) {
        }
    } else if (!atomic_exchange_explicit(
        &MFWeChatRegistryDiagnosticSuppressionLogged,
        YES,
        memory_order_relaxed)) {
        @try {
            NSLog(@"[MeiFlow] quick-reply-registry event=observation-suppressed maximum=%lu bounded=1 capabilityLogged=0 contentCaptured=0 persistence=0 ipc=0",
                  (unsigned long)MFWeChatRegistryDiagnosticMaximum);
        } @catch (__unused NSException *exception) {
        }
    }
}

- (NSDictionary<NSString *, id> *)quickReplyTransportSnapshot {
    if (!NSThread.isMainThread) {
        return @{};
    }
    MFQuickReplyRegistrySnapshot *registrySnapshot =
        self.conversationRegistry.snapshot;
    NSMutableArray<NSDictionary<NSString *, id> *> *items =
        [NSMutableArray arrayWithCapacity:registrySnapshot.records.count];
    NSMutableSet<NSString *> *seenHandles = [NSMutableSet set];
    for (MFQuickReplySessionRecord *record in registrySnapshot.records) {
        if (!MFQuickReplyRecordIsEligibleForDockProjection(record)) {
            continue;
        }
        MFQuickReplySessionKey *key = record.key;
        NSData *avatarData = self.avatarDataByKey[key];
        NSString *handle = key.opaqueSessionToken;
        if (avatarData.length == 0 ||
            avatarData.length > MFQuickReplyMaximumAvatarBytes ||
            handle.length == 0 || handle.length > 128 ||
            record == nil || [seenHandles containsObject:handle]) {
            continue;
        }
        [seenHandles addObject:handle];
        [items addObject:@{
            @"opaqueHandle": handle,
            @"avatarData": avatarData,
            @"activationCount": @(record.activationCount),
            @"firstObservedSequence": @(record.firstObservedSequence),
            @"selected": @([key isEqual:self.publishedActiveKey])
        }];
    }
    NSString *selectedHandle = self.publishedActiveKey == nil ? @"" :
        self.publishedActiveKey.opaqueSessionToken;
    if (selectedHandle.length > 0 &&
        ![seenHandles containsObject:selectedHandle]) {
        selectedHandle = @"";
    }
    BOOL enumeratedActivationContextAvailable =
        self.enumeratedActivationContextComplete &&
        self.enumeratedNavigationContext != nil &&
        self.enumeratedManagerProxy != nil;
    return @{
        @"platform": @"wechat",
        @"processGeneration": self.processGenerationIdentifier,
        @"revision": @(self.transportRevision),
        @"rebindComplete": @(self.firstNativeObservationComplete ||
            enumeratedActivationContextAvailable),
        @"selectedOpaqueHandle": selectedHandle,
        @"items": [items copy],
        @"containsNames": @NO,
        @"containsMessages": @NO
    };
}

- (void)setQuickReplySnapshotUpdateHandler:
        (void (^)(NSDictionary<NSString *, id> *snapshot))handler {
    if (!NSThread.isMainThread) {
        __weak typeof(self) weakSelf = self;
        void (^handlerCopy)(NSDictionary<NSString *, id> *) = [handler copy];
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf setQuickReplySnapshotUpdateHandler:handlerCopy];
        });
        return;
    }
    self.snapshotUpdateHandlerBlock = [handler copy];
    // Registration runs during WeChat tweak startup. Defer the first value
    // snapshot to the next main-queue turn so transport/profile setup cannot
    // synchronously re-enter the startup call stack or dyld loader path.
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        typeof(self) strongSelf = weakSelf;
        if (strongSelf != nil && strongSelf.snapshotUpdateHandlerBlock != nil) {
            [strongSelf publishQuickReplySnapshotIfConfigured];
        }
    });
}

- (void)rebindEnumeratedConversationCandidates:
        (NSArray<NSDictionary<NSString *, id> *> *)candidates {
    [self rebindEnumeratedConversationCandidates:candidates
                            navigationController:nil
                                     managerProxy:nil
                    contactResolutionManagerProxy:nil];
}

- (void)rebindEnumeratedConversationCandidates:
            (NSArray<NSDictionary<NSString *, id> *> *)candidates
                     navigationController:(id)navigationController
                              managerProxy:(id)managerProxy {
    [self rebindEnumeratedConversationCandidates:candidates
                            navigationController:navigationController
                                     managerProxy:managerProxy
                    contactResolutionManagerProxy:nil];
}

- (void)rebindEnumeratedConversationCandidates:
            (NSArray<NSDictionary<NSString *, id> *> *)candidates
                     navigationController:(id)navigationController
                              managerProxy:(id)managerProxy
             contactResolutionManagerProxy:(id)contactResolutionManagerProxy {
    if (!NSThread.isMainThread) {
        NSArray *candidateCopy = [candidates copy];
        __weak id weakNavigationController = navigationController;
        __weak id weakManagerProxy = managerProxy;
        __weak id weakContactResolutionManagerProxy =
            contactResolutionManagerProxy;
        __weak typeof(self) weakSelf = self;
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf rebindEnumeratedConversationCandidates:candidateCopy
                navigationController:weakNavigationController
                managerProxy:weakManagerProxy
                contactResolutionManagerProxy:
                    weakContactResolutionManagerProxy];
        });
        return;
    }
    if (!MFWeChatAdapterHostMatches() ||
        ![candidates isKindOfClass:NSArray.class] ||
        candidates.count == 0 ||
        candidates.count > MFQuickReplyMaximumRecordCount) {
        return;
    }
    Class contactClass = NSClassFromString(MFWeChatConversationClassName);
    Class wrapperClass = NSClassFromString(@"MMServiceWrapper");
    UINavigationController *enumeratedNavigation =
        MFWeChatAdapterNavigation(navigationController);
    BOOL activationContextInputMatches =
        MFWeChatAdapterListSurfaceMatches(enumeratedNavigation) &&
        wrapperClass != Nil && managerProxy != nil &&
        object_getClass(managerProxy) == wrapperClass;
    BOOL contactResolutionContextInputMatches = wrapperClass != Nil &&
        contactResolutionManagerProxy != nil &&
        object_getClass(contactResolutionManagerProxy) == wrapperClass;
    self.unreadRefreshGeneration += 1;
    self.unreadEventDebounceGeneration += 1;
    self.unreadUpdateInFlight = NO;
    [self.unreadStateByKey removeAllObjects];
    self.enumeratedActivationContextComplete = NO;
    self.enumeratedNavigationContext = nil;
    self.enumeratedManagerProxy = nil;
    self.enumeratedSessionManagerProxy = nil;
    NSMutableArray<NSDictionary<NSString *, id> *> *wireRecords =
        [NSMutableArray arrayWithCapacity:candidates.count];
    NSMutableDictionary<NSString *, NSDictionary<NSString *, id> *>
        *candidateByRecordID = [NSMutableDictionary dictionary];
    NSMutableSet<NSString *> *seenUsernames = [NSMutableSet set];
    NSUInteger rejectedCount = 0;
    NSUInteger duplicateCount = 0;
    NSUInteger indeterminateCount = 0;
    NSUInteger invalidCandidateCount = 0;
    NSUInteger contactAnchorUnavailableCount = 0;
    NSUInteger avatarUnavailableCount = 0;
    NSUInteger placeholderAvatarCount = 0;
    NSUInteger placeholderAvatarFailureCount = 0;
    NSUInteger nicknameUnavailableCount = 0;
    BOOL completePrimaryListProjection = YES;
    for (id object in candidates) {
        NSDictionary<NSString *, id> *candidate =
            [object isKindOfClass:NSDictionary.class] ? object : nil;
        id contact = candidate[@"contact"];
        NSString *internalUsername =
            [candidate[@"internalUsername"] isKindOfClass:NSString.class] ?
            candidate[@"internalUsername"] : @"";
        BOOL contactIsExact = contactClass != Nil && contact != nil &&
            contact != NSNull.null && object_getClass(contact) == contactClass;
        BOOL contactIsUnavailable = contact == NSNull.null;
        id hasUnreadValue = candidate[@"hasUnread"];
        id unreadStateKnownValue = candidate[@"unreadStateKnown"];
        BOOL unreadValuesValid = hasUnreadValue != nil &&
            unreadStateKnownValue != nil &&
            CFGetTypeID((__bridge CFTypeRef)hasUnreadValue) ==
                CFBooleanGetTypeID() &&
            CFGetTypeID((__bridge CFTypeRef)unreadStateKnownValue) ==
                CFBooleanGetTypeID();
        if (candidate.count != 4 ||
            (!contactIsExact && !contactIsUnavailable) ||
            !unreadValuesValid ||
            internalUsername.length == 0 || internalUsername.length > 256 ||
            [internalUsername lengthOfBytesUsingEncoding:NSUTF8StringEncoding] >
                512 || [internalUsername rangeOfCharacterFromSet:
                    NSCharacterSet.controlCharacterSet].location !=
                        NSNotFound) {
            rejectedCount += 1;
            indeterminateCount += 1;
            invalidCandidateCount += 1;
            completePrimaryListProjection = NO;
            continue;
        }
        if ([seenUsernames containsObject:internalUsername]) {
            duplicateCount += 1;
            indeterminateCount += 1;
            completePrimaryListProjection = NO;
            continue;
        }
        [seenUsernames addObject:internalUsername];

        if (!contactIsExact) {
            contactAnchorUnavailableCount += 1;
        }
        MFWeChatAvatarProviderResult *avatarResult = contactIsExact ?
            MFWeChatCopyConversationAvatar(contact) : nil;
        BOOL avatarUnavailable = avatarResult == nil ||
            !avatarResult.avatarAccepted || avatarResult.avatarData.length == 0;
        NSData *avatarData = avatarUnavailable ?
            MFWeChatDefaultConversationAvatarData() : avatarResult.avatarData;
        if (avatarUnavailable) {
            avatarUnavailableCount += 1;
            placeholderAvatarCount += 1;
        }
        if (avatarData.length == 0 ||
            avatarData.length > MFQuickReplyMaximumAvatarBytes) {
            rejectedCount += 1;
            indeterminateCount += 1;
            placeholderAvatarFailureCount += 1;
            completePrimaryListProjection = NO;
            continue;
        }
        MFWeChatNicknameProviderResult *nicknameResult = contactIsExact ?
            MFWeChatCopyConversationNickname(contact) : nil;
        BOOL nicknameUnavailable = nicknameResult == nil ||
            !nicknameResult.nicknameAccepted;
        nicknameUnavailableCount += nicknameUnavailable ? 1 : 0;
        NSString *nickname = nicknameUnavailable ? @"" :
            nicknameResult.nickname;
        NSString *recordID = NSUUID.UUID.UUIDString;
        MFWeChatStableIdentityProbeResult *stableIdentityResult =
            contactIsExact ? MFWeChatProbeStableIdentity(contact) : nil;
        NSString *stableIdentityToken =
            stableIdentityResult.identifierAccepted &&
            stableIdentityResult.diagnosticHMACToken.length == 64 ?
                stableIdentityResult.diagnosticHMACToken : @"";
        NSMutableDictionary<NSString *, id> *retainedCandidate = [@{
            @"contact": contact,
            @"avatarData": avatarData,
            @"internalUsername": internalUsername,
            @"listOrder": @(wireRecords.count + 1),
            @"hasUnread": hasUnreadValue,
            @"unreadStateKnown": unreadStateKnownValue
        } mutableCopy];
        if (stableIdentityToken.length == 64) {
            retainedCandidate[@"stableIdentityToken"] = stableIdentityToken;
        }
        candidateByRecordID[recordID] = [retainedCandidate copy];
        [wireRecords addObject:@{
            @"clientRecordID": recordID,
            @"internalUsername": internalUsername,
            @"nickname": nickname,
            @"avatarData": avatarData,
            @"activationCount": @0,
            @"hasUnread": hasUnreadValue,
            @"unreadStateKnown": unreadStateKnownValue
        }];
    }
    if (!completePrimaryListProjection) {
        NSLog(@"[MeiFlow] quick-reply-auto-rebind event=projection-incomplete received=%lu projected=%lu duplicates=%lu indeterminate=%lu invalidCandidates=%lu contactAnchorUnavailable=%lu avatarUnavailable=%lu placeholderAvatars=%lu placeholderFailures=%lu nicknameUnavailable=%lu primaryListStructuralAdmission=1 kindAdmission=0 brandAdmission=0 identityLogged=0 nicknameLogged=0 avatarBytesLogged=0",
              (unsigned long)candidates.count,
              (unsigned long)wireRecords.count,
              (unsigned long)duplicateCount,
              (unsigned long)indeterminateCount,
              (unsigned long)invalidCandidateCount,
              (unsigned long)contactAnchorUnavailableCount,
              (unsigned long)avatarUnavailableCount,
              (unsigned long)placeholderAvatarCount,
              (unsigned long)placeholderAvatarFailureCount,
              (unsigned long)nicknameUnavailableCount);
        return;
    }
    __weak typeof(self) weakSelf = self;
    __weak UINavigationController *weakEnumeratedNavigation =
        activationContextInputMatches ? enumeratedNavigation : nil;
    __weak id weakEnumeratedManager =
        activationContextInputMatches ? managerProxy : nil;
    __weak id weakEnumeratedSessionManager =
        contactResolutionContextInputMatches ?
            contactResolutionManagerProxy : nil;
    BOOL submitted = [MFQuickReplyTransport
        rebindClientRecords:wireRecords
        completion:^(NSArray<NSDictionary<NSString *, id> *> *mappings) {
        typeof(self) strongSelf = weakSelf;
        if (strongSelf == nil || !NSThread.isMainThread ||
            !MFWeChatAdapterHostMatches()) {
            return;
        }
        NSUInteger reboundCount = 0;
        NSUInteger targetContactAnchorCount = 0;
        for (NSDictionary<NSString *, id> *mapping in mappings) {
            NSString *recordID = mapping[@"clientRecordID"];
            NSString *handle = mapping[@"opaqueHandle"];
            NSDictionary<NSString *, id> *candidate =
                candidateByRecordID[recordID];
            id contact = candidate[@"contact"];
            NSData *avatarData = candidate[@"avatarData"];
            NSString *stableIdentityToken =
                [candidate[@"stableIdentityToken"]
                    isKindOfClass:NSString.class] ?
                candidate[@"stableIdentityToken"] : @"";
            uint64_t listOrder =
                [candidate[@"listOrder"] unsignedLongLongValue];
            BOOL contactIsExact = contactClass != Nil && contact != nil &&
                contact != NSNull.null &&
                object_getClass(contact) == contactClass;
            if (candidate == nil || handle.length == 0 ||
                avatarData.length == 0) {
                continue;
            }
            MFQuickReplySessionKey *key = strongSelf.keyByHandle[handle];
            if (key == nil) {
                BOOL evicted = NO;
                if (![strongSelf prepareRegistryCapacityForNewSession:&evicted]) {
                    continue;
                }
                key = [[MFQuickReplySessionKey alloc]
                    initWithPlatformIdentifier:strongSelf.platformIdentifier
                    adapterIdentifier:strongSelf.adapterIdentifier
                    processGenerationIdentifier:
                        strongSelf.processGenerationIdentifier
                    opaqueSessionToken:handle];
            }
            if (key == nil) {
                continue;
            }
            if (contactIsExact) {
                [strongSelf.objectToKey setObject:key forKey:contact];
                [strongSelf.keyToObject setObject:contact forKey:key];
                targetContactAnchorCount += 1;
            }
            strongSelf.keyByHandle[handle] = key;
            if (stableIdentityToken.length == 64) {
                MFQuickReplySessionKey *priorStableKey =
                    strongSelf.keyByStableIdentityToken[stableIdentityToken];
                if (priorStableKey != nil && ![priorStableKey isEqual:key]) {
                    [strongSelf removeAdapterAnchorForKey:priorStableKey];
                    [strongSelf.conversationRegistry
                        invalidateSessionKey:priorStableKey];
                }
                strongSelf.keyByStableIdentityToken[stableIdentityToken] = key;
                strongSelf.stableIdentityTokenByKey[key] =
                    stableIdentityToken;
            }
            strongSelf.avatarDataByKey[key] = avatarData;
            NSString *internalUsername = candidate[@"internalUsername"];
            if (internalUsername.length > 0) {
                strongSelf.internalUsernameByKey[key] = internalUsername;
            }
            id hasUnreadValue = candidate[@"hasUnread"];
            id unreadStateKnownValue = candidate[@"unreadStateKnown"];
            if ([unreadStateKnownValue boolValue]) {
                BOOL hasUnread = [hasUnreadValue boolValue];
                strongSelf.unreadStateByKey[key] = @(hasUnread);
            }
            NSError *restoreError = nil;
            MFQuickReplyApplyResult *result =
                [strongSelf.conversationRegistry
                    restoreSessionWithKey:key
                    firstObservedSequence:listOrder
                    lastObservedSequence:listOrder
                    activationCount:
                        [mapping[@"activationCount"] unsignedLongLongValue]
                    capabilities:MFQuickReplySessionCapabilityEnumerated
                    error:&restoreError];
            if (result == nil) {
                [strongSelf removeAdapterAnchorForKey:key];
                continue;
            }
            if (![strongSelf.conversationRegistry
                    commitDockEligibility:MFQuickReplyDockEligibilityEligible
                    evidenceState:MFQuickReplyEvidenceStateVerified
                    forSessionKey:key
                    expectedRevision:result.snapshot.revision
                    error:&restoreError]) {
                [strongSelf removeAdapterAnchorForKey:key];
                [strongSelf.conversationRegistry invalidateSessionKey:key];
                continue;
            }
            reboundCount += 1;
        }
        UINavigationController *strongEnumeratedNavigation =
            weakEnumeratedNavigation;
        id strongEnumeratedManager = weakEnumeratedManager;
        id strongEnumeratedSessionManager = weakEnumeratedSessionManager;
        BOOL activationContextComplete = activationContextInputMatches &&
            mappings.count == wireRecords.count &&
            reboundCount == wireRecords.count &&
            targetContactAnchorCount == wireRecords.count &&
            MFWeChatAdapterListSurfaceMatches(strongEnumeratedNavigation) &&
            wrapperClass != Nil && strongEnumeratedManager != nil &&
            object_getClass(strongEnumeratedManager) == wrapperClass;
        strongSelf.enumeratedNavigationContext = activationContextComplete ?
            strongEnumeratedNavigation : nil;
        strongSelf.enumeratedManagerProxy = activationContextComplete ?
            strongEnumeratedManager : nil;
        BOOL contactResolutionContextComplete =
            contactResolutionContextInputMatches &&
            wrapperClass != Nil && strongEnumeratedSessionManager != nil &&
            object_getClass(strongEnumeratedSessionManager) == wrapperClass;
        strongSelf.enumeratedSessionManagerProxy =
            contactResolutionContextComplete ?
                strongEnumeratedSessionManager : nil;
        strongSelf.enumeratedActivationContextComplete =
            activationContextComplete;
        [strongSelf publishQuickReplySnapshotIfConfigured];
        if (activationContextComplete &&
            contactResolutionContextComplete) {
            [strongSelf armForegroundUnreadRefresh];
        }
        NSLog(@"[MeiFlow] quick-reply-auto-rebind event=completed requested=%lu mapped=%lu rebound=%lu duplicates=%lu rejected=%lu contactAnchorUnavailable=%lu avatarUnavailable=%lu placeholderAvatars=%lu nicknameUnavailable=%lu rebindComplete=%d targetContactAnchors=%lu navigationAnchors=%d managerAnchors=%d activationContextInput=%d contactResolutionManagerPresent=%d contactResolutionContextInput=%d contactResolutionResultApplied=0 primaryListStructuralAdmission=1 kindAdmission=0 brandAdmission=0 identityLogged=0 nicknameLogged=0 avatarBytesLogged=0",
              (unsigned long)wireRecords.count,
              (unsigned long)mappings.count,
              (unsigned long)reboundCount,
              (unsigned long)duplicateCount,
              (unsigned long)rejectedCount,
              (unsigned long)contactAnchorUnavailableCount,
              (unsigned long)avatarUnavailableCount,
              (unsigned long)placeholderAvatarCount,
              (unsigned long)nicknameUnavailableCount,
              activationContextComplete,
              (unsigned long)targetContactAnchorCount,
              strongEnumeratedNavigation != nil,
              strongEnumeratedManager != nil,
              activationContextInputMatches,
              strongSelf.enumeratedSessionManagerProxy != nil,
              contactResolutionContextInputMatches);
    }];
    if (!submitted) {
        NSLog(@"[MeiFlow] quick-reply-auto-rebind event=submit-rejected requested=%lu identityLogged=0 nicknameLogged=0 avatarBytesLogged=0",
              (unsigned long)wireRecords.count);
    }
}

- (void)ingestNativeConversationObject:(id)conversationObject
                navigationContextObject:(id)navigationContextObject
                           managerObject:(id)managerObject
                deferSnapshotPublication:(BOOL)deferSnapshotPublication
                                  atDate:(NSDate *)date {
    NSParameterAssert(NSThread.isMainThread);
    NSSet<NSString *> *projectedHandlesBeforeCleanup =
        [self projectedOpaqueHandles];
    [self pruneUnavailableAnchors];

    MFQuickReplySessionKey *key =
        [self.objectToKey objectForKey:conversationObject];
    NSString *stableIdentityToken = key == nil ? nil :
        self.stableIdentityTokenByKey[key];
    if (key == nil) {
        MFWeChatStableIdentityProbeResult *stableIdentityResult =
            MFWeChatProbeStableIdentity(conversationObject);
        stableIdentityToken =
            stableIdentityResult.identifierAccepted &&
            stableIdentityResult.diagnosticHMACToken.length == 64 ?
                stableIdentityResult.diagnosticHMACToken : nil;
        if (stableIdentityToken.length == 64) {
            key = self.keyByStableIdentityToken[stableIdentityToken];
        }
    }
    BOOL keyCreated = key == nil;
    BOOL cleanupChanged = ![projectedHandlesBeforeCleanup
        isEqualToSet:[self projectedOpaqueHandles]];
    if (key == nil) {
        NSString *opaqueToken = NSUUID.UUID.UUIDString;
        key = [[MFQuickReplySessionKey alloc]
            initWithPlatformIdentifier:self.platformIdentifier
                      adapterIdentifier:self.adapterIdentifier
             processGenerationIdentifier:self.processGenerationIdentifier
                     opaqueSessionToken:opaqueToken];
        if (key == nil) {
            if (cleanupChanged) {
                [self publishQuickReplySnapshotIfConfigured];
            }
            return;
        }
        BOOL evicted = NO;
        if (![self prepareRegistryCapacityForNewSession:&evicted]) {
            if (evicted) {
                cleanupChanged = ![projectedHandlesBeforeCleanup
                    isEqualToSet:[self projectedOpaqueHandles]];
            }
            if (cleanupChanged) {
                [self publishQuickReplySnapshotIfConfigured];
            }
            return;
        }
        [self.objectToKey setObject:key forKey:conversationObject];
        self.keyByHandle[key.opaqueSessionToken] = key;
        if (stableIdentityToken.length == 64) {
            self.keyByStableIdentityToken[stableIdentityToken] = key;
            self.stableIdentityTokenByKey[key] = stableIdentityToken;
        }
        if (evicted) {
            cleanupChanged = ![projectedHandlesBeforeCleanup
                isEqualToSet:[self projectedOpaqueHandles]];
        }
    }
    [self.keyToObject setObject:conversationObject forKey:key];
    [self.objectToKey setObject:key forKey:conversationObject];
    self.keyByHandle[key.opaqueSessionToken] = key;
    if (stableIdentityToken.length == 64) {
        self.keyByStableIdentityToken[stableIdentityToken] = key;
        self.stableIdentityTokenByKey[key] = stableIdentityToken;
    }
    [self.keyToNavigationContext setObject:navigationContextObject forKey:key];
    if (managerObject != nil) {
        [self.keyToManager setObject:managerObject forKey:key];
    }

    MFQuickReplySessionObservation *observation =
        [[MFQuickReplySessionObservation alloc]
            initWithKey:key
              observedAt:date
               activated:YES
            capabilities:MFQuickReplySessionCapabilityObserved];
    NSError *error = nil;
    MFQuickReplyApplyResult *result =
        [self.conversationRegistry applyObservation:observation error:&error];
    if (result == nil && keyCreated) {
        [self removeAdapterAnchorForKey:key];
    }

    MFWeChatConversationKindProbeResult kindResult = {0};
    kindResult.evidenceState = MFQuickReplyEvidenceStateUnknown;
    kindResult.conversationKind = MFQuickReplyConversationKindUnknown;
    BOOL kindAttempted = result != nil &&
        result.record.conversationKindEvidenceState ==
            MFQuickReplyEvidenceStateUnknown;
    if (kindAttempted) {
        kindResult = MFWeChatProbeConversationKind(conversationObject);
        NSError *kindError = nil;
        BOOL committed = [self.conversationRegistry
            commitConversationKind:kindResult.conversationKind
            evidenceState:kindResult.evidenceState
            forSessionKey:key
            expectedRevision:result.snapshot.revision
            error:&kindError];
        if (!committed) {
            error = kindError;
        }
    }

    MFQuickReplyRegistrySnapshot *postKindSnapshot =
        self.conversationRegistry.snapshot;
    MFQuickReplySessionRecord *postKindRecord = [self recordForKey:key
                                                          snapshot:postKindSnapshot];
    MFWeChatDockEligibilityProbeResult brandProbeResult = {0};
    brandProbeResult.brandEvidenceState = MFQuickReplyEvidenceStateUnknown;
    brandProbeResult.dockEligibilityEvidenceState =
        MFQuickReplyEvidenceStateUnknown;
    brandProbeResult.dockEligibility = MFQuickReplyDockEligibilityUnknown;
    BOOL brandProbeAttempted = NO;
    NSValue *cachedBrandValue = self.brandProbeResultByKey[key];
    if (cachedBrandValue != nil) {
        [cachedBrandValue getValue:&brandProbeResult
                              size:sizeof(brandProbeResult)];
    }

    if (postKindRecord != nil &&
        postKindRecord.dockEligibilityEvidenceState ==
            MFQuickReplyEvidenceStateUnknown) {
        MFQuickReplyEvidenceState eligibilityEvidenceState =
            MFQuickReplyEvidenceStateUnknown;
        MFQuickReplyDockEligibility dockEligibility =
            MFQuickReplyDockEligibilityUnknown;

        if (postKindRecord.conversationKindEvidenceState ==
                MFQuickReplyEvidenceStateVerified &&
            postKindRecord.conversationKind ==
                MFQuickReplyConversationKindGroup) {
            // Group is one of the two user-approved Dock categories.
            eligibilityEvidenceState = MFQuickReplyEvidenceStateVerified;
            dockEligibility = MFQuickReplyDockEligibilityEligible;
        } else if (postKindRecord.conversationKindEvidenceState ==
                       MFQuickReplyEvidenceStateVerified &&
                   postKindRecord.conversationKind ==
                       MFQuickReplyConversationKindNonGroup) {
            if (cachedBrandValue == nil) {
                brandProbeAttempted = YES;
                brandProbeResult =
                    MFWeChatProbeDockEligibility(conversationObject);
                self.brandProbeResultByKey[key] = [NSValue
                    valueWithBytes:&brandProbeResult
                           objCType:@encode(MFWeChatDockEligibilityProbeResult)];
            }
            // The adapter composes three independently verified facts: this
            // object came through the exact native chat navigation route, it
            // is NonGroup, and it is NonBrand. The brand probe itself remains
            // narrower and does not claim that NonBrand is globally eligible.
            if (brandProbeResult.brandEvidenceState ==
                    MFQuickReplyEvidenceStateVerified) {
                eligibilityEvidenceState = MFQuickReplyEvidenceStateVerified;
                dockEligibility = brandProbeResult.brandContact ?
                    MFQuickReplyDockEligibilityIneligible :
                    MFQuickReplyDockEligibilityEligible;
            } else if (brandProbeResult.brandEvidenceState ==
                           MFQuickReplyEvidenceStateUnsupported) {
                eligibilityEvidenceState =
                    MFQuickReplyEvidenceStateUnsupported;
            }
        } else if (postKindRecord.conversationKindEvidenceState ==
                       MFQuickReplyEvidenceStateUnsupported) {
            eligibilityEvidenceState = MFQuickReplyEvidenceStateUnsupported;
        }

        if (eligibilityEvidenceState != MFQuickReplyEvidenceStateUnknown) {
            NSError *eligibilityError = nil;
            BOOL eligibilityCommitted = [self.conversationRegistry
                commitDockEligibility:dockEligibility
                evidenceState:eligibilityEvidenceState
                forSessionKey:key
                expectedRevision:postKindSnapshot.revision
                error:&eligibilityError];
            if (!eligibilityCommitted) {
                error = eligibilityError;
            }
        }
    }
    MFQuickReplyRegistrySnapshot *snapshot =
        self.conversationRegistry.snapshot;
    MFQuickReplySessionRecord *finalRecord = [self recordForKey:key
                                                       snapshot:snapshot];
    BOOL finalRecordEligible = finalRecord != nil &&
        finalRecord.dockEligibilityEvidenceState ==
            MFQuickReplyEvidenceStateVerified &&
        finalRecord.dockEligibility == MFQuickReplyDockEligibilityEligible;
    if (finalRecordEligible && self.avatarDataByKey[key].length == 0) {
        [self attemptAvatarForKey:key
               conversationObject:conversationObject
                  publishOnSuccess:NO];
    }
    // A failed capacity admission or an unresolved kind/eligibility probe is
    // not a completed-observation signal. The protocol gate is intentionally
    // per-observation, not a claim that WeChat's complete conversation list
    // has been enumerated. Keep the previous Dock generation retained until
    // this process has produced one native observation whose current evidence
    // is either verified or explicitly unsupported.
    BOOL observationChecksCompleted = result != nil && finalRecord != nil &&
        finalRecord.dockEligibilityEvidenceState !=
            MFQuickReplyEvidenceStateUnknown;
    BOOL rebindCompletedNow = observationChecksCompleted &&
        !self.firstNativeObservationComplete;
    if (observationChecksCompleted) {
        self.firstNativeObservationComplete = YES;
    }
    if (finalRecordEligible && !deferSnapshotPublication) {
        self.publishedActiveKey = key;
        [self armListVisibilityObservationForActiveKey:key
                                  navigationController:
                                      navigationContextObject];
    }
    [self emitObservationDiagnosticWithResult:result
                                      snapshot:snapshot
                                           key:key
                                  kindAttempted:kindAttempted
                                    kindResult:kindResult
                             brandProbeAttempted:brandProbeAttempted
                                  brandProbeResult:brandProbeResult
                                         error:error];
    if (rebindCompletedNow || cleanupChanged ||
        (finalRecordEligible && !deferSnapshotPublication)) {
        [self publishQuickReplySnapshotIfConfigured];
    }
}

- (void)observeNativeConversationObject:(id)conversationObject
                 navigationContextObject:(nullable id)navigationContextObject
                                   atDate:(NSDate *)date {
    [self observeNativeConversationObject:conversationObject
                  navigationContextObject:navigationContextObject
                           managerObject:nil
                deferSnapshotPublication:NO
                                  atDate:date];
}

- (void)observeNativeConversationObject:(id)conversationObject
                  navigationContextObject:(id)navigationContextObject
                           managerObject:(id)managerObject
                deferSnapshotPublication:(BOOL)deferSnapshotPublication
                                  atDate:(NSDate *)date {
    NSDictionary<NSString *, id> *info = NSBundle.mainBundle.infoDictionary;
    Class contactClass = NSClassFromString(MFWeChatConversationClassName);
    Class managerClass = NSClassFromString(@"MMMsgLogicManager");
    BOOL hostMatches = [NSBundle.mainBundle.bundleIdentifier
        isEqualToString:MFConversationPlatformWeChatIdentifier] &&
        [info[@"CFBundleShortVersionString"] isEqual:@"8.0.75"] &&
        [info[@"CFBundleVersion"] isEqual:@"8.0.75.33"];
    BOOL objectMatches = conversationObject != nil &&
        contactClass != Nil && object_getClass(conversationObject) == contactClass;
    BOOL managerMatches = managerObject == nil ||
        (managerClass != Nil && object_getClass(managerObject) == managerClass);
    if (!hostMatches || !objectMatches || navigationContextObject == nil ||
        !managerMatches || date == nil) {
        return;
    }

    __weak id weakConversationObject = conversationObject;
    __weak id weakNavigationContextObject = navigationContextObject;
    __weak id weakManagerObject = managerObject;
    NSDate *observationDate = [date copy];
    dispatch_async(dispatch_get_main_queue(), ^{
        id strongConversationObject = weakConversationObject;
        id strongNavigationContextObject = weakNavigationContextObject;
        id strongManagerObject = weakManagerObject;
        if (strongConversationObject == nil ||
            strongNavigationContextObject == nil) {
            return;
        }
        @try {
            [self ingestNativeConversationObject:strongConversationObject
                         navigationContextObject:strongNavigationContextObject
                                    managerObject:strongManagerObject
                         deferSnapshotPublication:
                             deferSnapshotPublication
                                           atDate:observationDate];
        } @catch (__unused NSException *exception) {
        }
    });
}

- (void)emitGlobalDockDiagnosticForNavigationController:
            (id)navigationController
                                                   manager:(id)manager
                                          listManagerProxy:
            (id)listManagerProxy {
    UINavigationController *targetNavigation =
        MFWeChatAdapterNavigation(navigationController);
    UIWindow *foregroundWindow = MFWeChatAdapterForegroundWindow();
    UIViewController *foregroundRoot = foregroundWindow.rootViewController;
    UIViewController *visibleController =
        MFWeChatAdapterVisibleController(foregroundRoot);
    UITabBarController *targetTab = targetNavigation.tabBarController;
    UIViewController *selectedController = targetTab.selectedViewController;
    UIWindow *targetWindow = MFWeChatAdapterWindow(targetNavigation);
    UIWindow *tabWindow = targetTab.viewIfLoaded.window;
    UIWindow *effectiveTargetWindow = targetWindow ?: tabWindow;
    NSArray<UIViewController *> *stack = targetNavigation.viewControllers;
    UIViewController *root = stack.firstObject;
    UIViewController *top = targetNavigation.topViewController;
    Class listClass = NSClassFromString(MFWeChatListControllerClassName);
    Class chatClass = NSClassFromString(@"BaseMsgContentViewController");
    BOOL rootIsList = listClass != Nil && [root isKindOfClass:listClass];
    BOOL topIsList = listClass != Nil && [top isKindOfClass:listClass];
    BOOL topIsChat = chatClass != Nil && [top isKindOfClass:chatClass];
    BOOL targetReachable = MFWeChatAdapterContainsController(
        foregroundRoot, targetNavigation);
    BOOL targetContainedInTab = MFWeChatAdapterContainsController(
        targetTab, targetNavigation);
    BOOL selectedContainsTarget = MFWeChatAdapterContainsController(
        selectedController, targetNavigation);
    BOOL sameScene = effectiveTargetWindow.windowScene != nil &&
        foregroundWindow.windowScene != nil &&
        effectiveTargetWindow.windowScene == foregroundWindow.windowScene;
    BOOL modalPresented = foregroundRoot.presentedViewController != nil ||
        visibleController.presentedViewController != nil;
    BOOL publicTabSwitchCandidate = targetTab != nil &&
        targetContainedInTab && !selectedContainsTarget && sameScene &&
        !modalPresented;
    NSDictionary<NSString *, NSNumber *> *contracts =
        [[MFWeChatExistingSurfaceConnector sharedConnector]
            diagnosticContractSnapshotForManager:manager
                                  listManagerProxy:listManagerProxy];
    BOOL routeContractsReady = [contracts[@"hostMatched"] boolValue] &&
        ([contracts[@"shortContract"] boolValue] ||
         [contracts[@"proxyShortSignature"] boolValue]) &&
        [contracts[@"fullHookAdmission"] boolValue];
    BOOL existingConnectorAfterSwitch = rootIsList &&
        ((stack.count == 1 && topIsList) ||
         (stack.count == 2 && topIsChat)) && routeContractsReady;
    UIView *rootView = root.viewIfLoaded;
    NSLog(@"[MeiFlow] quick-reply-global-dock-diagnostic event=wechat-topology foregroundRootClass=%@ visibleControllerClass=%@ selectedControllerClass=%@ targetNavigationPresent=%d targetTabPresent=%d targetReachableFromForegroundRoot=%d targetContainedInTab=%d selectedContainsTarget=%d stackCount=%lu rootIsList=%d topIsList=%d topIsChat=%d foregroundWindowPresent=%d targetWindowPresent=%d tabWindowPresent=%d sameScene=%d rootSurfaceAttached=%d rootSurfaceHidden=%d rootSurfaceAlphaPositive=%d modalPresented=%d publicTabSwitchCandidate=%d customContainerCandidate=%d existingConnectorAfterSwitch=%d navigationMutated=0 tabSelectionMutated=0 identityLogged=0 contentCaptured=0",
          foregroundRoot == nil ? @"" :
              NSStringFromClass(foregroundRoot.class),
          visibleController == nil ? @"" :
              NSStringFromClass(visibleController.class),
          selectedController == nil ? @"" :
              NSStringFromClass(selectedController.class),
          targetNavigation != nil,
          targetTab != nil,
          targetReachable,
          targetContainedInTab,
          selectedContainsTarget,
          (unsigned long)stack.count,
          rootIsList,
          topIsList,
          topIsChat,
          foregroundWindow != nil,
          targetWindow != nil,
          tabWindow != nil,
          sameScene,
          rootView.window != nil,
          rootView.hidden,
          rootView.alpha > 0.01,
          modalPresented,
          publicTabSwitchCandidate,
          targetReachable && targetTab == nil,
          existingConnectorAfterSwitch);
    NSLog(@"[MeiFlow] quick-reply-global-dock-diagnostic event=wechat-contracts hostMatched=%d managerPresent=%d listManagerPresent=%d proxyPresent=%d shortContract=%d sixContract=%d openContract=%d methodSignatureContract=%d proxyShortSignature=%d proxyFullSignature=%d fullHookAdmission=%d routeContractsReady=%d navigationInvoked=0 storeMutated=0 identityLogged=0 contentCaptured=0",
          [contracts[@"hostMatched"] boolValue],
          [contracts[@"managerPresent"] boolValue],
          [contracts[@"listManagerPresent"] boolValue],
          [contracts[@"proxyPresent"] boolValue],
          [contracts[@"shortContract"] boolValue],
          [contracts[@"sixContract"] boolValue],
          [contracts[@"openContract"] boolValue],
          [contracts[@"methodSignatureContract"] boolValue],
          [contracts[@"proxyShortSignature"] boolValue],
          [contracts[@"proxyFullSignature"] boolValue],
          [contracts[@"fullHookAdmission"] boolValue],
          routeContractsReady);
}

- (void)activateOpaqueSessionHandle:(NSString *)opaqueSessionHandle
                         completion:(void (^)(BOOL accepted,
                                              NSString *reason))completion {
    if (!NSThread.isMainThread) {
        NSString *handleCopy = [opaqueSessionHandle copy];
        void (^completionCopy)(BOOL, NSString *) = [completion copy];
        __weak typeof(self) weakSelf = self;
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf activateOpaqueSessionHandle:handleCopy
                                       completion:completionCopy];
        });
        return;
    }
    if (opaqueSessionHandle.length == 0) {
        if (completion != nil) {
            completion(NO, @"invalid-handle");
        }
        return;
    }
    MFQuickReplySessionKey *targetKey = self.keyByHandle[opaqueSessionHandle];
    MFQuickReplySessionKey *currentKey = self.publishedActiveKey;
    if (targetKey == nil) {
        uint64_t sequence = atomic_fetch_add_explicit(
            &MFWeChatActivationAnchorDiagnosticCount,
            1,
            memory_order_relaxed) + 1;
        if (sequence <= 128) {
            NSLog(@"[MeiFlow] quick-reply-activation-anchor event=preflight sequence=%llu targetKeyPresent=0 currentKeyPresent=%d targetEqualsCurrent=0 targetRecordPresent=0 targetRecordEligible=0 currentRecordPresent=0 currentRecordEligible=0 targetContactPresent=0 currentContactPresent=0 targetReverseKeyMatches=0 currentReverseKeyMatches=0 targetNavigationPresent=0 currentNavigationPresent=0 enumeratedNavigationPresent=%d selectedNavigationPresent=0 targetManagerPresent=0 currentManagerPresent=0 enumeratedManagerPresent=%d selectedManagerPresent=0 avatarPresent=0 activationContextComplete=%d listActivationContextMatches=0 targetAnchorsMatch=0 currentAnchorVerified=0 connectorInvoked=0 reason=unknown-handle behaviorMutated=0 identityLogged=0 usernameLogged=0 nicknameLogged=0",
                  sequence,
                  currentKey != nil,
                  self.enumeratedNavigationContext != nil,
                  self.enumeratedManagerProxy != nil,
                  self.enumeratedActivationContextComplete);
        }
        if (completion != nil) {
            completion(NO, @"unknown-handle");
        }
        return;
    }
    MFQuickReplyRegistrySnapshot *snapshot =
        self.conversationRegistry.snapshot;
    MFQuickReplySessionRecord *targetRecord = [self recordForKey:targetKey
                                                         snapshot:snapshot];
    MFQuickReplySessionRecord *currentRecord = currentKey == nil ? nil :
        [self recordForKey:currentKey snapshot:snapshot];
    BOOL targetRecordEligible = targetRecord != nil &&
        targetRecord.dockEligibilityEvidenceState ==
            MFQuickReplyEvidenceStateVerified &&
        targetRecord.dockEligibility == MFQuickReplyDockEligibilityEligible;
    BOOL currentRecordEligible = currentRecord != nil &&
        currentRecord.dockEligibilityEvidenceState ==
            MFQuickReplyEvidenceStateVerified &&
        currentRecord.dockEligibility == MFQuickReplyDockEligibilityEligible;
    id targetContact = [self.keyToObject objectForKey:targetKey];
    id currentContact = currentKey == nil ? nil :
        [self.keyToObject objectForKey:currentKey];
    id currentNavigationController = currentKey == nil ? nil :
        [self.keyToNavigationContext objectForKey:currentKey];
    id targetNavigationController =
        [self.keyToNavigationContext objectForKey:targetKey];
    id navigationController = currentNavigationController;
    navigationController = navigationController ?:
        targetNavigationController;
    navigationController = navigationController ?:
        self.enumeratedNavigationContext;
    id currentManager = currentKey == nil ? nil :
        [self.keyToManager objectForKey:currentKey];
    id targetManager = [self.keyToManager objectForKey:targetKey];
    id manager = currentManager;
    manager = manager ?:
        targetManager;
    manager = manager ?: self.enumeratedManagerProxy;
    id listManagerProxy = self.enumeratedManagerProxy;
    id contactResolutionManagerProxy =
        self.enumeratedSessionManagerProxy;
    BOOL listActivationContextMatches =
        self.enumeratedActivationContextComplete &&
        self.enumeratedNavigationContext == navigationController &&
        listManagerProxy != nil;
    [self emitGlobalDockDiagnosticForNavigationController:
            navigationController
                                                   manager:manager
                                          listManagerProxy:listManagerProxy];
    NSString *targetInternalUsername =
        self.internalUsernameByKey[targetKey];
    NSString *currentInternalUsername = currentKey == nil ? nil :
        self.internalUsernameByKey[currentKey];
    BOOL targetContactWasMissing = targetContact == nil;
    BOOL currentContactWasMissing = currentKey != nil && currentContact == nil;
    BOOL targetResolutionApplied = NO;
    BOOL currentResolutionApplied = NO;
    if (targetContactWasMissing || currentContactWasMissing) {
        NSDictionary<NSString *, id> *targetReresolution =
            targetContactWasMissing ?
                MFWeChatAdapterProbeContactReresolution(
                    contactResolutionManagerProxy,
                    targetInternalUsername) : @{};
        NSDictionary<NSString *, id> *currentReresolution =
            currentContactWasMissing ?
                MFWeChatAdapterProbeContactReresolution(
                    contactResolutionManagerProxy,
                    currentInternalUsername) : @{};
        id resolvedTargetContact = targetReresolution[@"resolvedContact"];
        if (resolvedTargetContact == NSNull.null) {
            resolvedTargetContact = nil;
        }
        if (targetContactWasMissing &&
            [targetReresolution[@"contactExact"] boolValue] &&
            resolvedTargetContact != nil) {
            targetContact = resolvedTargetContact;
            targetResolutionApplied = YES;
        }
        id resolvedCurrentContact = currentReresolution[@"resolvedContact"];
        if (resolvedCurrentContact == NSNull.null) {
            resolvedCurrentContact = nil;
        }
        if (currentContactWasMissing &&
            [currentReresolution[@"contactExact"] boolValue] &&
            resolvedCurrentContact != nil) {
            currentContact = resolvedCurrentContact;
            currentResolutionApplied = YES;
        }
        NSLog(@"[MeiFlow] quick-reply-activation-anchor event=reresolution contactResolutionManagerPresent=%d logicManagerUsedForResolution=0 targetMissing=%d targetUsernamePresent=%d targetAttempted=%d targetSignatureContract=%d targetInvoked=%d targetSessionInfoExact=%d targetContactContract=%d targetContactExact=%d targetException=%d currentMissing=%d currentUsernamePresent=%d currentAttempted=%d currentSignatureContract=%d currentInvoked=%d currentSessionInfoExact=%d currentContactContract=%d currentContactExact=%d currentException=%d targetResultApplied=%d currentResultApplied=%d resultApplied=%d targetLocalRetention=%d currentLocalRetention=%d anchorMutated=0 navigationMutated=0 identityLogged=0 usernameLogged=0 nicknameLogged=0",
              contactResolutionManagerProxy != nil,
              targetContactWasMissing,
              targetInternalUsername.length > 0,
              [targetReresolution[@"attempted"] boolValue],
              [targetReresolution[@"signatureContract"] boolValue],
              [targetReresolution[@"invoked"] boolValue],
              [targetReresolution[@"sessionInfoExact"] boolValue],
              [targetReresolution[@"contactContract"] boolValue],
              [targetReresolution[@"contactExact"] boolValue],
              [targetReresolution[@"exceptionCaught"] boolValue],
              currentContactWasMissing,
              currentInternalUsername.length > 0,
              [currentReresolution[@"attempted"] boolValue],
              [currentReresolution[@"signatureContract"] boolValue],
              [currentReresolution[@"invoked"] boolValue],
              [currentReresolution[@"sessionInfoExact"] boolValue],
              [currentReresolution[@"contactContract"] boolValue],
              [currentReresolution[@"contactExact"] boolValue],
              [currentReresolution[@"exceptionCaught"] boolValue],
              targetResolutionApplied,
              currentResolutionApplied,
              targetResolutionApplied || currentResolutionApplied,
              targetResolutionApplied,
              currentResolutionApplied);
    }
    MFGlobalDockActivationCoordinator *globalCoordinator =
        [MFGlobalDockActivationCoordinator sharedCoordinator];
    if (![globalCoordinator isNavigationSurfaceReady:navigationController]) {
        NSString *handleCopy = [opaqueSessionHandle copy];
        void (^completionCopy)(BOOL, NSString *) = [completion copy];
        __weak typeof(self) weakSelf = self;
        [globalCoordinator prepareNavigationSurface:navigationController
            completion:^(BOOL ready, NSString *reasonCode) {
            typeof(self) strongSelf = weakSelf;
            if (strongSelf == nil || !ready) {
                if (ready) {
                    [globalCoordinator
                        completeNavigationActivationForSurface:
                            navigationController
                                                  accepted:NO];
                }
                if (completionCopy != nil) {
                    completionCopy(NO, ready ? @"adapter-deallocated" :
                        reasonCode);
                }
                return;
            }
            [strongSelf activateOpaqueSessionHandle:handleCopy
                completion:^(BOOL accepted, NSString *reason) {
                [globalCoordinator completeNavigationActivationForSurface:
                    navigationController accepted:accepted];
                if (completionCopy != nil) {
                    completionCopy(accepted, reason);
                }
            }];
        }];
        return;
    }
    BOOL targetAnchorsMatch = targetRecordEligible &&
        opaqueSessionHandle.length > 0 &&
        self.avatarDataByKey[targetKey].length > 0 &&
        targetContact != nil && navigationController != nil && manager != nil &&
        listActivationContextMatches;
    BOOL currentAnchorVerified = currentKey == nil ||
        (currentRecordEligible && currentContact != nil);
    uint64_t activationAnchorSequence = atomic_fetch_add_explicit(
        &MFWeChatActivationAnchorDiagnosticCount,
        1,
        memory_order_relaxed) + 1;
    if (activationAnchorSequence <= 128) {
        NSLog(@"[MeiFlow] quick-reply-activation-anchor event=preflight sequence=%llu targetKeyPresent=1 currentKeyPresent=%d targetEqualsCurrent=%d targetRecordPresent=%d targetRecordEligible=%d currentRecordPresent=%d currentRecordEligible=%d targetContactPresent=%d currentContactPresent=%d targetReverseKeyMatches=%d currentReverseKeyMatches=%d targetResolutionApplied=%d currentResolutionApplied=%d targetLocalRetention=%d currentLocalRetention=%d targetNavigationPresent=%d currentNavigationPresent=%d enumeratedNavigationPresent=%d selectedNavigationPresent=%d targetManagerPresent=%d currentManagerPresent=%d enumeratedManagerPresent=%d selectedManagerPresent=%d contactResolutionManagerPresent=%d avatarPresent=%d activationContextComplete=%d listActivationContextMatches=%d targetAnchorsMatch=%d currentAnchorVerified=%d connectorInvoked=%d reason=%@ behaviorMutated=%d identityLogged=0 usernameLogged=0 nicknameLogged=0",
              activationAnchorSequence,
              currentKey != nil,
              currentKey != nil && [targetKey isEqual:currentKey],
              targetRecord != nil,
              targetRecordEligible,
              currentRecord != nil,
              currentRecordEligible,
              targetContact != nil,
              currentContact != nil,
              targetContact != nil &&
                  [[self.objectToKey objectForKey:targetContact]
                      isEqual:targetKey],
              currentContact != nil && currentKey != nil &&
                  [[self.objectToKey objectForKey:currentContact]
                      isEqual:currentKey],
              targetResolutionApplied,
              currentResolutionApplied,
              targetResolutionApplied,
              currentResolutionApplied,
              targetNavigationController != nil,
              currentNavigationController != nil,
              self.enumeratedNavigationContext != nil,
              navigationController != nil,
              targetManager != nil,
              currentManager != nil,
              self.enumeratedManagerProxy != nil,
              manager != nil,
              contactResolutionManagerProxy != nil,
              self.avatarDataByKey[targetKey].length > 0,
              self.enumeratedActivationContextComplete,
              listActivationContextMatches,
              targetAnchorsMatch,
              currentAnchorVerified,
              targetAnchorsMatch && currentAnchorVerified,
              targetAnchorsMatch && currentAnchorVerified ?
                  @"connector" : @"adapter-anchor-contract",
              targetResolutionApplied || currentResolutionApplied);
    }
    if (!targetAnchorsMatch || !currentAnchorVerified) {
        if (completion != nil) {
            completion(NO, @"adapter-anchor-contract");
        }
        return;
    }
    id activationTargetContact = targetContact;
    id activationCurrentContact = currentContact;
    __weak typeof(self) weakSelf = self;
    [globalCoordinator beginNavigationActivationForSurface:
        navigationController];
    [[MFWeChatExistingSurfaceConnector sharedConnector]
        activateTargetContact:targetContact
        currentContact:currentContact
        manager:manager
        listManagerProxy:listManagerProxy
        navigationController:navigationController
        identityMatcher:^BOOL(id leftContact,
                              id rightContact,
                              BOOL *contractMatched) {
            return MFWeChatAdapterStableIdentityMatches(
                leftContact, rightContact, contractMatched);
        }
        completion:^(BOOL accepted, NSString *reason) {
        [globalCoordinator completeNavigationActivationForSurface:
            navigationController accepted:accepted];
        typeof(self) strongSelf = weakSelf;
        if (strongSelf == nil) {
            if (completion != nil) {
                completion(NO, @"adapter-deallocated");
            }
            return;
        }
        if (accepted) {
            strongSelf.publishedActiveKey = targetKey;
            [strongSelf armListVisibilityObservationForActiveKey:targetKey
                                            navigationController:
                                                navigationController];
            [strongSelf publishQuickReplySnapshotIfConfigured];
        }
        uint64_t completionSequence = atomic_fetch_add_explicit(
            &MFWeChatActivationAnchorDiagnosticCount,
            1,
            memory_order_relaxed) + 1;
        if (completionSequence <= 128) {
            NSLog(@"[MeiFlow] quick-reply-activation-anchor event=completion sequence=%llu accepted=%d reason=%@ targetKeyStillPresent=%d publishedActiveKeyPresent=%d publishedActiveKeyIsTarget=%d targetContactStillPresent=%d currentContactStillPresent=%d targetResolutionApplied=%d currentResolutionApplied=%d activationTargetRetained=%d activationCurrentRetained=%d persistentAnchorMutated=0 activeKeyMutationIsExistingSuccessPath=1 diagnosticBehaviorMutation=%d identityLogged=0 usernameLogged=0 nicknameLogged=0",
                  completionSequence,
                  accepted,
                  reason ?: @"",
                  strongSelf.keyByHandle[opaqueSessionHandle] != nil,
                  strongSelf.publishedActiveKey != nil,
                  [strongSelf.publishedActiveKey isEqual:targetKey],
                  [strongSelf.keyToObject objectForKey:targetKey] != nil,
                  currentKey == nil ||
                      [strongSelf.keyToObject objectForKey:currentKey] != nil,
                  targetResolutionApplied,
                  currentResolutionApplied,
                  activationTargetContact != nil,
                  currentKey == nil || activationCurrentContact != nil,
                  targetResolutionApplied || currentResolutionApplied);
        }
        if (completion != nil) {
            completion(accepted, reason);
        }
    }];
}

- (BOOL)isVerifiedDockEligibleNativeConversationObject:
        (id)conversationObject {
    if (!NSThread.isMainThread || conversationObject == nil) {
        return NO;
    }
    MFQuickReplySessionKey *key =
        [self.objectToKey objectForKey:conversationObject];
    if (key == nil || [self.keyToObject objectForKey:key] != conversationObject) {
        return NO;
    }
    MFQuickReplySessionRecord *record = [self recordForKey:key
                                                  snapshot:
        self.conversationRegistry.snapshot];
    return record != nil &&
        record.dockEligibilityEvidenceState ==
            MFQuickReplyEvidenceStateVerified &&
        record.dockEligibility == MFQuickReplyDockEligibilityEligible;
}

@end
