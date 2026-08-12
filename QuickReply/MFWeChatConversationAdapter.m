#import "MFWeChatConversationAdapter.h"
#import "MFQuickReplyDockProjectionPolicy.h"
#import "MFWeChatAvatarProvider.h"
#import "MFWeChatConversationKindProbe.h"
#import "MFWeChatDockEligibilityProbe.h"
#import "MFWeChatExistingSurfaceConnector.h"
#import "MFQuickReplyTransport.h"

#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <stdatomic.h>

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

static _Atomic(uint64_t) MFWeChatRegistryDiagnosticSequence = 0;
static _Atomic(BOOL) MFWeChatRegistryDiagnosticSuppressionLogged = NO;
static _Atomic(uint64_t) MFWeChatAvatarDiagnosticCount = 0;
static _Atomic(BOOL) MFWeChatAvatarDiagnosticSuppressionLogged = NO;
static _Atomic(uint64_t) MFWeChatListVisibilityDiagnosticCount = 0;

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
@property (nonatomic, strong)
    NSMutableDictionary<NSString *, MFQuickReplySessionKey *> *keyByHandle;
@property (nonatomic, strong)
    NSMutableDictionary<MFQuickReplySessionKey *, NSData *> *avatarDataByKey;
@property (nonatomic, strong)
    NSMutableDictionary<MFQuickReplySessionKey *, NSNumber *>
        *avatarAttemptCountByKey;
@property (nonatomic, strong)
    NSMutableSet<MFQuickReplySessionKey *> *avatarRetryPendingKeys;
@property (nonatomic, copy, nullable) MFQuickReplySessionKey
    *publishedActiveKey;
@property (nonatomic, assign) uint64_t transportRevision;
@property (nonatomic, copy, nullable) void
    (^snapshotUpdateHandlerBlock)(NSDictionary<NSString *, id> *snapshot);
@property (nonatomic, assign) uint64_t listVisibilityObservationGeneration;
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
        _avatarDataByKey = [NSMutableDictionary dictionary];
        _avatarAttemptCountByKey = [NSMutableDictionary dictionary];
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
    [self.avatarDataByKey removeObjectForKey:key];
    [self.avatarAttemptCountByKey removeObjectForKey:key];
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
    NSArray<MFQuickReplySessionKey *> *orderedKeys =
        MFQuickReplyProjectLinearDockKeys(
            registrySnapshot.records,
            @[],
            nil
        );
    NSMutableArray<NSDictionary<NSString *, id> *> *items =
        [NSMutableArray arrayWithCapacity:orderedKeys.count];
    NSMutableSet<NSString *> *seenHandles = [NSMutableSet set];
    for (MFQuickReplySessionKey *key in orderedKeys) {
        NSData *avatarData = self.avatarDataByKey[key];
        MFQuickReplySessionRecord *record = [self recordForKey:key
                                                      snapshot:registrySnapshot];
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
    return @{
        @"platform": @"wechat",
        @"processGeneration": self.processGenerationIdentifier,
        @"revision": @(self.transportRevision),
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
    [self publishQuickReplySnapshotIfConfigured];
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
    BOOL keyCreated = key == nil;
    BOOL cleanupChanged = ![projectedHandlesBeforeCleanup
        isEqualToSet:[self projectedOpaqueHandles]];
    if (key == nil) {
        key = [[MFQuickReplySessionKey alloc]
            initWithPlatformIdentifier:self.platformIdentifier
                      adapterIdentifier:self.adapterIdentifier
             processGenerationIdentifier:self.processGenerationIdentifier
                     opaqueSessionToken:NSUUID.UUID.UUIDString];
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
        if (evicted) {
            cleanupChanged = ![projectedHandlesBeforeCleanup
                isEqualToSet:[self projectedOpaqueHandles]];
        }
    }
    [self.keyToObject setObject:conversationObject forKey:key];
    self.keyByHandle[key.opaqueSessionToken] = key;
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
    if (cleanupChanged || (finalRecordEligible && !deferSnapshotPublication)) {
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
    id navigationController = currentKey == nil ? nil :
        [self.keyToNavigationContext objectForKey:currentKey];
    navigationController = navigationController ?:
        [self.keyToNavigationContext objectForKey:targetKey];
    id manager = currentKey == nil ? nil :
        [self.keyToManager objectForKey:currentKey];
    manager = manager ?:
        [self.keyToManager objectForKey:targetKey];
    BOOL targetAnchorsMatch = targetRecordEligible &&
        opaqueSessionHandle.length > 0 &&
        self.avatarDataByKey[targetKey].length > 0 &&
        targetContact != nil && navigationController != nil && manager != nil;
    BOOL currentAnchorVerified = currentKey == nil ||
        (currentRecordEligible && currentContact != nil);
    if (!targetAnchorsMatch || !currentAnchorVerified) {
        if (completion != nil) {
            completion(NO, @"adapter-anchor-contract");
        }
        return;
    }
    __weak typeof(self) weakSelf = self;
    [[MFWeChatExistingSurfaceConnector sharedConnector]
        activateTargetContact:targetContact
        currentContact:currentContact
        manager:manager
        navigationController:navigationController
        completion:^(BOOL accepted, NSString *reason) {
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
