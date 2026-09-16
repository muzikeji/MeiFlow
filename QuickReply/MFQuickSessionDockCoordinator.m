#import "MFQuickSessionDockCoordinator.h"

#import "MFQuickReplyDockPreferences.h"
#import "MFQuickReplyDockProjectionPolicy.h"
#import "MFQuickReplyLiveDisplayState.h"
#import "MFQuickReplyPseudonymPreferences.h"
#import "MFPlatformQuickReplyTransport.h"
#import "MFQuickReplyLimits.h"
#import "MFQuickSessionDockInteractionPolicy.h"
#import "MFQuickSessionDockPreferenceNotificationPolicy.h"
#import "MFQuickSessionDockView.h"

#import <UIKit/UIKit.h>

static NSTimeInterval const MFQuickSessionActivationTimeToLive = 4.0;
static NSUInteger const MFQuickSessionMaximumItemCount =
    MFQuickReplySessionCountSafetyLimit;

@interface MFQuickSessionDockCoordinator (DockPreferences)
- (void)reloadDockPreferences;
@end

static void MFQuickSessionDockReloadPreferenceTargets(
    MFQuickSessionDockPreferenceNotification notification
) {
    MFQuickSessionDockPreferenceReloadTargets targets =
        MFQuickSessionDockPreferenceReloadTargetsForNotification(notification);
    dispatch_async(dispatch_get_main_queue(), ^{
        if ((targets & MFQuickSessionDockPreferenceReloadQQ) != 0) {
            [[MFQuickSessionDockCoordinator
                coordinatorForBundleIdentifier:@"com.tencent.mqq"]
                    reloadDockPreferences];
        }
        if ((targets & MFQuickSessionDockPreferenceReloadWeChat) != 0) {
            [[MFQuickSessionDockCoordinator
                coordinatorForBundleIdentifier:@"com.tencent.xin"]
                    reloadDockPreferences];
        }
        if ((targets & MFQuickSessionDockPreferenceReloadDouyin) != 0) {
            [[MFQuickSessionDockCoordinator
                coordinatorForBundleIdentifier:
                    @"com.ss.iphone.ugc.Aweme"]
                        reloadDockPreferences];
        }
        NSLog(@"[MeiFlow] quick-session-dock event=preference-notification-reloaded kind=%u targets=%u qq=%d wechat=%d douyin=%d identityLogged=0",
              (unsigned int)notification,
              (unsigned int)targets,
              (targets & MFQuickSessionDockPreferenceReloadQQ) != 0,
              (targets & MFQuickSessionDockPreferenceReloadWeChat) != 0,
              (targets & MFQuickSessionDockPreferenceReloadDouyin) != 0);
    });
}

static void MFQuickSessionDockPreferencesDidChange(
    CFNotificationCenterRef center,
    void *observer,
    CFStringRef name,
    const void *object,
    CFDictionaryRef userInfo
) {
    (void)center;
    (void)observer;
    (void)name;
    (void)object;
    (void)userInfo;
    MFQuickSessionDockReloadPreferenceTargets(
        MFQuickSessionDockPreferenceNotificationLegacy);
}

static void MFQuickSessionDockPseudonymPreferencesDidChange(
    CFNotificationCenterRef center,
    void *observer,
    CFStringRef name,
    const void *object,
    CFDictionaryRef userInfo
) {
    (void)center;
    (void)observer;
    (void)name;
    (void)object;
    (void)userInfo;
    MFQuickSessionDockReloadPreferenceTargets(
        MFQuickSessionDockPreferenceNotificationPseudonym);
}

static void MFQuickSessionDockInstallPreferenceObservers(void) {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        static uint8_t observerToken;
        CFNotificationCenterRef center =
            CFNotificationCenterGetDarwinNotifyCenter();
        CFNotificationCenterAddObserver(
            center,
            &observerToken,
            MFQuickSessionDockPreferencesDidChange,
            (__bridge CFStringRef)
                MFQuickReplyDockPreferencesChangedNotification,
            NULL,
            CFNotificationSuspensionBehaviorDeliverImmediately);
        CFNotificationCenterAddObserver(
            center,
            &observerToken,
            MFQuickSessionDockPseudonymPreferencesDidChange,
            (__bridge CFStringRef)
                MFQuickReplyPseudonymPreferencesChangedNotification,
            NULL,
            CFNotificationSuspensionBehaviorDeliverImmediately);
        NSLog(@"[MeiFlow] quick-session-dock event=preference-observers-installed legacy=1 pseudonym=1 processGlobal=1 identityLogged=0");
    });
}

@interface MFQuickSessionDockCoordinator ()

@property (nonatomic, assign) BOOL started;
@property (nonatomic, copy) NSString *bundleIdentifier;
@property (nonatomic, weak, nullable) id<MFQuickSessionDockHosting> presenter;
@property (nonatomic, assign) NSUInteger presenterBindingGeneration;
@property (nonatomic, assign) NSUInteger selectionSubmissionGeneration;
@property (nonatomic, copy) NSString *processGeneration;
@property (nonatomic, copy) NSArray<NSDictionary<NSString *, id> *> *rawItems;
@property (nonatomic, assign) BOOL rebindingGeneration;
@property (nonatomic, copy, nullable) NSString *selectedHandle;
@property (nonatomic, copy, nullable) NSString *latestRemoteSelectedHandle;
@property (nonatomic, copy, nullable) NSString *pinnedHandle;
@property (nonatomic, copy) NSSet<NSString *> *blacklistedHandles;
@property (nonatomic, copy, nullable) NSString *pendingHandle;
@property (nonatomic, copy, nullable) NSString *pendingRequestIdentifier;
@property (nonatomic, assign) BOOL remoteSelectionObservedWhilePending;
@property (nonatomic, assign) uint64_t presentationRevision;
@property (nonatomic, assign) BOOL liveDisplayChannel;
@property (nonatomic, copy, nullable) NSString *pseudonymKeyID;
@property (nonatomic, copy, nullable) NSData *pinnedStableSessionPseudonym;
@property (nonatomic, copy) NSSet<NSData *>
    *blacklistedStableSessionPseudonyms;
@property (nonatomic, strong, nullable)
    MFQuickReplyPseudonymPreferences *pseudonymPreferences;
@property (nonatomic, assign) BOOL pseudonymPreferencesReady;

- (NSArray<NSDictionary<NSString *, id> *> *)projectedItems;

@end

@implementation MFQuickSessionDockCoordinator

+ (instancetype)sharedCoordinator {
    return [self coordinatorForBundleIdentifier:@"com.tencent.xin"];
}

+ (instancetype)coordinatorForBundleIdentifier:
        (NSString *)bundleIdentifier {
    if (![bundleIdentifier isEqualToString:@"com.tencent.xin"] &&
        ![bundleIdentifier isEqualToString:@"com.tencent.mqq"] &&
        ![bundleIdentifier isEqualToString:
            @"com.ss.iphone.ugc.Aweme"]) {
        return nil;
    }
    static NSMutableDictionary<NSString *, MFQuickSessionDockCoordinator *>
        *coordinators;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        coordinators = [NSMutableDictionary dictionary];
    });
    @synchronized (coordinators) {
        MFQuickSessionDockCoordinator *coordinator =
            coordinators[bundleIdentifier];
        if (coordinator == nil) {
            coordinator = [[MFQuickSessionDockCoordinator alloc]
                initWithBundleIdentifier:bundleIdentifier];
            coordinators[bundleIdentifier] = coordinator;
        }
        return coordinator;
    }
}

- (instancetype)initWithBundleIdentifier:(NSString *)bundleIdentifier {
    self = [super init];
    if (self != nil) {
        _bundleIdentifier = [bundleIdentifier copy];
        _processGeneration = @"";
        _rawItems = @[];
        _rebindingGeneration = NO;
        _pinnedHandle =
            MFQuickReplyDockLoadPinnedHandleForBundleIdentifier(
                bundleIdentifier);
        _blacklistedHandles =
            MFQuickReplyDockLoadBlacklistedHandlesForBundleIdentifier(
                bundleIdentifier);
        if ([_blacklistedHandles containsObject:_pinnedHandle]) {
            _pinnedHandle = nil;
            MFQuickReplyDockSavePinnedHandleForBundleIdentifier(
                nil, bundleIdentifier);
        }
        _blacklistedStableSessionPseudonyms = [NSSet set];
        _pseudonymPreferences =
            MFQuickReplyPseudonymPreferencesForBundleIdentifier(
                bundleIdentifier);
    }
    return self;
}

- (void)start {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self start];
        });
        return;
    }
    if (self.started) {
        return;
    }
    self.started = YES;
    MFQuickSessionDockInstallPreferenceObservers();
    [NSNotificationCenter.defaultCenter
        addObserver:self
           selector:@selector(handlePlatformTransportSnapshot:)
               name:MFPlatformQuickReplySnapshotDidChangeNotification
             object:MFPlatformQuickReplyTransport.class];
    NSDictionary<NSString *, id> *snapshot =
        [MFPlatformQuickReplyTransport
            latestSpringBoardSnapshotForBundleIdentifier:
                self.bundleIdentifier];
    if (snapshot != nil) {
        [self consumeTransportSnapshot:snapshot];
    }
}

- (BOOL)canUseHost:(id<MFQuickSessionDockHosting>)host
        bindingGeneration:(NSUInteger)generation {
    if (!NSThread.isMainThread || host == nil) return NO;
    BOOL available = ![host respondsToSelector:@selector(isQuickSessionDockInteractionAvailable)] ||
        [host isQuickSessionDockInteractionAvailable];
    return available && self.presenter == host && self.presenterBindingGeneration == generation;
}

- (void)attachPresenter:(id<MFQuickSessionDockHosting>)presenter {
    if (!NSThread.isMainThread) {
        __weak id<MFQuickSessionDockHosting> weakPresenter = presenter;
        dispatch_async(dispatch_get_main_queue(), ^{
            [self attachPresenter:weakPresenter];
        });
        return;
    }
    if (self.presenter == presenter) {
        [self publishPresentationAnimated:NO];
        return;
    }
    [self detachPresenterIfCurrent:self.presenter];
    self.presenter = presenter;
    self.presenterBindingGeneration += 1;
    NSUInteger bindingGeneration = self.presenterBindingGeneration;
    if (presenter == nil) {
        return;
    }
    __weak typeof(self) weakSelf = self;
    __weak id<MFQuickSessionDockHosting> weakHost = presenter;
    presenter.quickSessionSelectionRequestHandler = ^BOOL(NSString *handle) {
        typeof(self) owner = weakSelf;
        id<MFQuickSessionDockHosting> host = weakHost;
        if (![owner canUseHost:host bindingGeneration:bindingGeneration]) return NO;
        return [owner requestSelectionForHandle:handle];
    };
    presenter.quickSessionPinRequestHandler = ^BOOL(NSString *handle) {
        typeof(self) owner = weakSelf;
        id<MFQuickSessionDockHosting> host = weakHost;
        if (![owner canUseHost:host bindingGeneration:bindingGeneration]) return NO;
        return [owner pinHandle:handle];
    };
    presenter.quickSessionBlacklistRequestHandler = ^(NSString *handle) {
        typeof(self) owner = weakSelf;
        id<MFQuickSessionDockHosting> host = weakHost;
        if (![owner canUseHost:host bindingGeneration:bindingGeneration]) return;
        [owner blacklistHandle:handle];
    };
    [self publishPresentationAnimated:NO];
}

- (void)detachPresenterIfCurrent:(id<MFQuickSessionDockHosting>)presenter {
    if (!NSThread.isMainThread) {
        __weak id<MFQuickSessionDockHosting> weakPresenter = presenter;
        dispatch_async(dispatch_get_main_queue(), ^{
            id<MFQuickSessionDockHosting> strongPresenter = weakPresenter;
            if (strongPresenter != nil) {
                [self detachPresenterIfCurrent:strongPresenter];
            }
        });
        return;
    }
    if (presenter == nil || self.presenter != presenter) {
        return;
    }
    presenter.quickSessionSelectionRequestHandler = nil;
    presenter.quickSessionPinRequestHandler = nil;
    presenter.quickSessionBlacklistRequestHandler = nil;
    self.presenter = nil;
    self.presenterBindingGeneration += 1;
    // The departed host no longer owns an unissued navigation intent. Exact
    // cancellation leaves already-dispatched commands serialized until ACK/TTL.
    if (self.pendingRequestIdentifier.length > 0) {
        [MFPlatformQuickReplyTransport
            cancelPendingRequestForBundleIdentifier:self.bundleIdentifier
            requestIdentifier:self.pendingRequestIdentifier];
    }
}

- (void)reloadDockPreferences {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self reloadDockPreferences];
        });
        return;
    }
    if (self.liveDisplayChannel) {
        if (self.pseudonymPreferencesReady &&
            self.pseudonymKeyID.length == 36) {
            self.pinnedStableSessionPseudonym =
                [self.pseudonymPreferences
                    pinnedPseudonymForKeyID:self.pseudonymKeyID];
            self.blacklistedStableSessionPseudonyms =
                [self.pseudonymPreferences
                    blacklistedPseudonymsForKeyID:self.pseudonymKeyID];
            if ([self.blacklistedStableSessionPseudonyms
                    containsObject:self.pinnedStableSessionPseudonym]) {
                [self.pseudonymPreferences
                    clearPinnedPseudonymForKeyID:self.pseudonymKeyID];
                self.pinnedStableSessionPseudonym = nil;
            }
        }
    } else {
        self.blacklistedHandles =
            MFQuickReplyDockLoadBlacklistedHandlesForBundleIdentifier(
                self.bundleIdentifier);
        self.pinnedHandle =
            MFQuickReplyDockLoadPinnedHandleForBundleIdentifier(
                self.bundleIdentifier);
        if ([self.blacklistedHandles containsObject:self.pinnedHandle]) {
            self.pinnedHandle = nil;
            MFQuickReplyDockSavePinnedHandleForBundleIdentifier(
                nil, self.bundleIdentifier);
        }
    }
    if (self.pendingRequestIdentifier.length > 0 &&
        ![self isSelectionTargetAvailable:self.pendingHandle]) {
        [MFPlatformQuickReplyTransport
            cancelPendingRequestForBundleIdentifier:self.bundleIdentifier
            requestIdentifier:self.pendingRequestIdentifier];
    }
    [self publishPresentationAnimated:YES];
}

- (void)handlePlatformTransportSnapshot:(NSNotification *)notification {
    NSString *bundleIdentifier = notification.userInfo[
        MFPlatformQuickReplyBundleIdentifierUserInfoKey];
    if (![bundleIdentifier isEqualToString:self.bundleIdentifier]) {
        return;
    }
    NSDictionary<NSString *, id> *snapshot =
        [notification.userInfo[MFPlatformQuickReplySnapshotUserInfoKey]
            isKindOfClass:NSDictionary.class] ?
        notification.userInfo[MFPlatformQuickReplySnapshotUserInfoKey] : nil;
    if (snapshot != nil) {
        [self consumeTransportSnapshot:snapshot];
    }
}

- (nullable NSString *)selectedHandleInItems:
        (NSArray<NSDictionary<NSString *, id> *> *)items {
    NSString *selected = nil;
    for (NSDictionary<NSString *, id> *item in items) {
        if ([item[@"selected"] boolValue]) {
            if (selected != nil) {
                return nil;
            }
            selected = item[@"opaqueHandle"];
        }
    }
    return selected;
}

- (void)consumeTransportSnapshot:(NSDictionary<NSString *, id> *)snapshot {
    NSParameterAssert(NSThread.isMainThread);
    NSString *generation =
        [snapshot[@"processGeneration"] isKindOfClass:NSString.class] ?
        snapshot[@"processGeneration"] : @"";
    NSArray *incomingItems =
        [snapshot[@"items"] isKindOfClass:NSArray.class] ?
        snapshot[@"items"] : @[];
    uint64_t incomingRevision = [snapshot[@"revision"] unsignedLongLongValue];
    BOOL incomingRebindComplete =
        [snapshot[@"rebindComplete"] boolValue];
    BOOL persistedInventoryComplete =
        [snapshot[@"persistedInventoryComplete"] boolValue];
    BOOL liveDisplayChannel = [snapshot[@"channel"]
        isEqualToString:MFQuickReplyLiveDisplayChannelIdentifier];
    NSString *incomingPseudonymKeyID =
        [snapshot[@"pseudonymKeyID"] isKindOfClass:NSString.class] ?
            snapshot[@"pseudonymKeyID"] : @"";
    BOOL pseudonymKeyIDValid =
        [[NSUUID alloc] initWithUUIDString:incomingPseudonymKeyID] != nil;
    BOOL generationChanged = self.processGeneration.length > 0 &&
        ![self.processGeneration isEqualToString:generation];
    self.processGeneration = generation;
    NSMutableArray<NSDictionary<NSString *, id> *> *accepted =
        [NSMutableArray arrayWithCapacity:MIN(
            incomingItems.count,
            MFQuickSessionMaximumItemCount)];
    NSUInteger metadataOnlyCount = 0;
    NSMutableSet<NSString *> *seen = [NSMutableSet set];
    NSMutableSet<NSData *> *seenPseudonyms = [NSMutableSet set];
    for (id candidate in incomingItems) {
        if (seen.count == MFQuickSessionMaximumItemCount ||
            ![candidate isKindOfClass:NSDictionary.class]) {
            break;
        }
        NSDictionary<NSString *, id> *item = candidate;
        NSString *handle = [item[@"opaqueHandle"]
            isKindOfClass:NSString.class] ? item[@"opaqueHandle"] : @"";
        NSData *avatarData = [item[@"avatarData"]
            isKindOfClass:NSData.class] ? item[@"avatarData"] : nil;
        id unreadValue = item[@"hasUnread"];
        id selectedValue = item[@"selected"];
        id activationValue = item[@"activationAvailable"];
        NSNumber *ordinal = [item[@"ordinal"]
            isKindOfClass:NSNumber.class] ? item[@"ordinal"] : nil;
        NSData *stablePseudonym = [item[@"stableSessionPseudonym"]
            isKindOfClass:NSData.class] ?
                item[@"stableSessionPseudonym"] : nil;
        BOOL liveValuesValid = !liveDisplayChannel ||
            (selectedValue != nil && activationValue != nil &&
             ordinal != nil && stablePseudonym.length == 32 &&
             ![seenPseudonyms containsObject:stablePseudonym] &&
             CFGetTypeID((__bridge CFTypeRef)selectedValue) ==
                 CFBooleanGetTypeID() &&
             CFGetTypeID((__bridge CFTypeRef)activationValue) ==
                 CFBooleanGetTypeID());
        if (handle.length == 0 || handle.length > 128 ||
            avatarData == nil || (!liveDisplayChannel && avatarData.length == 0) ||
            avatarData.length > MFQuickReplyAvatarByteLimit ||
            unreadValue == nil ||
            CFGetTypeID((__bridge CFTypeRef)unreadValue) !=
                CFBooleanGetTypeID() ||
            [seen containsObject:handle] || !liveValuesValid) {
            continue;
        }
        [seen addObject:handle];
        if (liveDisplayChannel) {
            [seenPseudonyms addObject:stablePseudonym];
        }
        if (liveDisplayChannel && avatarData.length == 0) {
            // The server retains this current member for notification routing.
            // Only display assets decide which members occupy visible Dock slots.
            metadataOnlyCount += 1;
            continue;
        }
        UIImage *image = [UIImage imageWithData:avatarData scale:1.0];
        if (image == nil || image.CGImage == NULL) {
            continue;
        }
        [accepted addObject:@{
            @"opaqueHandle": handle,
            @"stableSessionPseudonym":
                stablePseudonym ?: [NSData data],
            @"avatarImage": image,
            @"activationCount": item[@"activationCount"] ?: @0,
            @"firstObservedSequence":
                item[@"firstObservedSequence"] ?: @0,
            @"ordinal": ordinal ?: @0,
            @"selected": @([selectedValue boolValue]),
            @"hasUnread": @([unreadValue boolValue]),
            @"activationAvailable": liveDisplayChannel ?
                @([activationValue boolValue]) : @YES
        }];
    }
    if (liveDisplayChannel) {
        [accepted sortUsingComparator:^NSComparisonResult(
            NSDictionary<NSString *, id> *left,
            NSDictionary<NSString *, id> *right) {
            return [left[@"ordinal"] compare:right[@"ordinal"]];
        }];
    }
    // Transport hello emits revision=0/items=[] as a generation reset. The
    // first client publication may also have a positive revision while only
    // one native observation has completed. `rebindComplete` is therefore
    // necessary but not sufficient for a Dock projection. This UI boundary
    // accepts only a fully decoded snapshot from the current client process;
    // a positive live empty snapshot is an authoritative clear. Persisted
    // Store values never stand in for a live projection.
    BOOL hasCompletedObservationSnapshot = incomingRevision > 0 &&
        incomingRebindComplete && accepted.count + metadataOnlyCount == incomingItems.count &&
        (liveDisplayChannel || incomingItems.count > 0) &&
        (!liveDisplayChannel || pseudonymKeyIDValid);
    self.liveDisplayChannel = liveDisplayChannel &&
        hasCompletedObservationSnapshot;
    if (hasCompletedObservationSnapshot) {
        self.rawItems = [accepted copy];
        self.rebindingGeneration = NO;
        if (liveDisplayChannel) {
            self.pseudonymKeyID = incomingPseudonymKeyID;
            self.pseudonymPreferencesReady =
                [self.pseudonymPreferences
                    bindPseudonymKeyID:incomingPseudonymKeyID];
            self.pinnedStableSessionPseudonym =
                self.pseudonymPreferencesReady ?
                    [self.pseudonymPreferences
                        pinnedPseudonymForKeyID:incomingPseudonymKeyID] : nil;
            self.blacklistedStableSessionPseudonyms =
                self.pseudonymPreferencesReady ?
                    [self.pseudonymPreferences
                        blacklistedPseudonymsForKeyID:
                            incomingPseudonymKeyID] : [NSSet set];
        }
    } else {
        // Fail visibly while the client is absent, rebinding, empty, or
        // malformed. Do not retain or bootstrap Store-backed avatar visuals.
        self.rawItems = @[];
        self.rebindingGeneration = YES;
        self.pendingHandle = nil;
        self.pendingRequestIdentifier = nil;
        self.remoteSelectionObservedWhilePending = NO;
        self.latestRemoteSelectedHandle = nil;
        self.selectedHandle = nil;
        if (liveDisplayChannel) {
            self.pseudonymKeyID = nil;
            self.pseudonymPreferencesReady = NO;
            self.pinnedStableSessionPseudonym = nil;
            self.blacklistedStableSessionPseudonyms = [NSSet set];
        }
    }
    // The complete persisted inventory may retire a pin that no longer exists,
    // but it is metadata evidence only and is never rendered by this class.
    BOOL pinRetirementEligible = persistedInventoryComplete &&
        incomingItems.count > 0 && accepted.count == incomingItems.count;
    if (pinRetirementEligible && self.pinnedHandle.length > 0 &&
        ![seen containsObject:self.pinnedHandle]) {
        self.pinnedHandle = nil;
        MFQuickReplyDockSavePinnedHandleForBundleIdentifier(
            nil, self.bundleIdentifier);
    }
    NSString *remoteSelected = hasCompletedObservationSnapshot
        ? [self selectedHandleInItems:accepted] : self.latestRemoteSelectedHandle;
    BOOL confirmedPendingSelection =
        MFQuickSessionDockShouldApplyConfirmedPendingSelection(
            self.liveDisplayChannel,
            hasCompletedObservationSnapshot,
            self.pendingHandle,
            remoteSelected);
    if (hasCompletedObservationSnapshot) {
        self.latestRemoteSelectedHandle = remoteSelected;
        if (self.liveDisplayChannel && self.pendingHandle.length > 0) {
            self.remoteSelectionObservedWhilePending = YES;
        }
    }
    // An exact authoritative observation proves the pending target is already
    // the visible conversation. Apply that state without waiting for the
    // activation ACK; mismatched or incomplete snapshots remain gated.
    if (self.pendingHandle.length == 0 || confirmedPendingSelection) {
        self.selectedHandle = remoteSelected;
    }
    if (confirmedPendingSelection) {
        NSLog(@"[MeiFlow] quick-session-dock event=pending-selection-confirmed earlyApplied=1 requestStillPending=1 identityLogged=0 contentCaptured=0");
    }
    NSLog(@"[MeiFlow] quick-session-dock event=snapshot-consumed bundle=%@ revision=%llu incoming=%lu accepted=%lu authoritative=%d liveDisplay=%d pseudonymKeyIDValid=%d pseudonymPreferencesReady=%d stablePseudonymCount=%lu pinnedStablePresent=%d blacklistedStableCount=%lu generationChanged=%d rebindComplete=%d persistedInventoryComplete=%d pinRetirementEligible=%d raw=%lu projected=%lu rebinding=%d presenterAttached=%d keyIDLogged=0 stablePseudonymLogged=0 identityLogged=0 avatarBytesLogged=0",
          self.bundleIdentifier,
          (unsigned long long)incomingRevision,
          (unsigned long)incomingItems.count,
          (unsigned long)accepted.count,
          hasCompletedObservationSnapshot,
          self.liveDisplayChannel,
          pseudonymKeyIDValid,
          self.pseudonymPreferencesReady,
          (unsigned long)seenPseudonyms.count,
          self.pinnedStableSessionPseudonym.length == 32,
          (unsigned long)self.blacklistedStableSessionPseudonyms.count,
          generationChanged,
          incomingRebindComplete,
          persistedInventoryComplete,
          pinRetirementEligible,
          (unsigned long)self.rawItems.count,
          (unsigned long)self.projectedItems.count,
          self.rebindingGeneration,
          self.presenter != nil);
    [self publishPresentationAnimated:generationChanged ||
        self.rebindingGeneration ? NO : YES];
}

- (NSArray<NSDictionary<NSString *, id> *> *)projectedItems {
    if (self.liveDisplayChannel) {
        return MFQuickReplyProjectPseudonymousLiveDockItems(
            self.rawItems ?: @[],
            self.pinnedStableSessionPseudonym,
            self.blacklistedStableSessionPseudonyms ?: [NSSet set]);
    }
    return MFQuickReplyProjectTransportDockItems(
        self.rawItems ?: @[],
        self.pinnedHandle,
        self.blacklistedHandles ?: [NSSet set]
    );
}

- (void)publishPresentationAnimated:(BOOL)animated {
    id<MFQuickSessionDockHosting> presenter = self.presenter;
    if (presenter == nil) {
        return;
    }
    NSMutableArray<MFQuickSessionDockItem *> *items = [NSMutableArray array];
    BOOL preferenceActionsAvailable = self.liveDisplayChannel ?
        self.pseudonymPreferencesReady : YES;
    for (NSDictionary<NSString *, id> *value in [self projectedItems]) {
        BOOL pinned = self.liveDisplayChannel ?
            [value[@"stableSessionPseudonym"]
                isEqual:self.pinnedStableSessionPseudonym] :
            [value[@"opaqueHandle"] isEqualToString:self.pinnedHandle];
        MFQuickSessionDockItem *item = [[MFQuickSessionDockItem alloc]
            initWithOpaqueSessionHandle:value[@"opaqueHandle"]
            avatarImage:value[@"avatarImage"]
            selected:[value[@"opaqueHandle"]
                isEqualToString:self.selectedHandle]
            pinned:pinned
            hasUnread:[value[@"hasUnread"] boolValue]
            activationAvailable:
                [value[@"activationAvailable"] boolValue]
            preferenceActionsAvailable:preferenceActionsAvailable];
        if (item != nil) {
            [items addObject:item];
        }
    }
    self.presentationRevision += 1;
    MFQuickSessionDockSnapshot *snapshot =
        [[MFQuickSessionDockSnapshot alloc]
            initWithRevision:self.presentationRevision
            items:items
            pendingOpaqueSessionHandle:self.pendingHandle
                 interactionEnabled:!self.rebindingGeneration];
    [presenter applyQuickSessionDockSnapshot:snapshot animated:animated];
}

- (BOOL)pinHandle:(NSString *)handle {
    if (!NSThread.isMainThread || handle.length == 0 ||
        self.pendingHandle.length > 0 ||
        (!self.liveDisplayChannel &&
         [self.blacklistedHandles containsObject:handle])) {
        return NO;
    }
    if (self.liveDisplayChannel) {
        if (!self.pseudonymPreferencesReady) {
            return NO;
        }
        NSData *stablePseudonym = nil;
        for (NSDictionary<NSString *, id> *item in self.rawItems) {
            if ([item[@"opaqueHandle"] isEqualToString:handle]) {
                stablePseudonym = item[@"stableSessionPseudonym"];
                break;
            }
        }
        if (stablePseudonym.length != 32 ||
            [self.blacklistedStableSessionPseudonyms
                containsObject:stablePseudonym]) {
            return NO;
        }
        BOOL pinnedAfter = NO;
        if (![self.pseudonymPreferences
                togglePinnedPseudonym:stablePseudonym
                keyID:self.pseudonymKeyID
                pinnedAfter:&pinnedAfter]) {
            return NO;
        }
        self.pinnedStableSessionPseudonym = pinnedAfter ?
            stablePseudonym : nil;
        [self publishPresentationAnimated:YES];
        NSLog(@"[MeiFlow] quick-session-dock event=pseudonymous-pin-mutated pinned=%d keyIDLogged=0 stablePseudonymLogged=0 identityLogged=0",
              pinnedAfter);
        return YES;
    }
    BOOL found = NO;
    for (NSDictionary<NSString *, id> *item in self.rawItems) {
        if ([item[@"opaqueHandle"] isEqualToString:handle]) {
            found = YES;
            break;
        }
    }
    if (!found) {
        return NO;
    }
    NSString *nextPinnedHandle = MFQuickSessionDockNextPinnedHandle(
        self.pinnedHandle, handle);
    if (!MFQuickReplyDockSavePinnedHandleForBundleIdentifier(
            nextPinnedHandle, self.bundleIdentifier)) return NO;
    self.pinnedHandle = nextPinnedHandle;
    [self publishPresentationAnimated:YES];
    return YES;
}

- (void)blacklistHandle:(NSString *)handle {
    if (!NSThread.isMainThread || handle.length == 0 ||
        self.pendingHandle.length > 0 ||
        (!self.liveDisplayChannel &&
         (!MFQuickReplyDockPersistentHandleIsValid(handle) ||
          [self.blacklistedHandles containsObject:handle]))) {
        return;
    }
    if (self.liveDisplayChannel) {
        if (!self.pseudonymPreferencesReady) {
            return;
        }
        NSData *stablePseudonym = nil;
        for (NSDictionary<NSString *, id> *item in self.rawItems) {
            if ([item[@"opaqueHandle"] isEqualToString:handle]) {
                stablePseudonym = item[@"stableSessionPseudonym"];
                break;
            }
        }
        if (stablePseudonym.length != 32 ||
            ![self.pseudonymPreferences
                addBlacklistedPseudonym:stablePseudonym
                keyID:self.pseudonymKeyID]) {
            return;
        }
        NSMutableSet<NSData *> *blacklist =
            [self.blacklistedStableSessionPseudonyms mutableCopy];
        [blacklist addObject:stablePseudonym];
        self.blacklistedStableSessionPseudonyms = [blacklist copy];
        if ([self.pinnedStableSessionPseudonym
                isEqualToData:stablePseudonym]) {
            [self.pseudonymPreferences
                clearPinnedPseudonymForKeyID:self.pseudonymKeyID];
            self.pinnedStableSessionPseudonym = nil;
        }
        [self publishPresentationAnimated:YES];
        NSLog(@"[MeiFlow] quick-session-dock event=pseudonymous-blacklist-mutated blacklisted=1 keyIDLogged=0 stablePseudonymLogged=0 identityLogged=0");
        return;
    }
    BOOL found = NO;
    for (NSDictionary<NSString *, id> *item in self.rawItems) {
        if ([item[@"opaqueHandle"] isEqualToString:handle]) {
            found = YES;
            break;
        }
    }
    if (!found ||
        !MFQuickReplyDockAddBlacklistedHandleForBundleIdentifier(
            handle, self.bundleIdentifier)) {
        return;
    }
    NSMutableSet<NSString *> *blacklisted =
        [self.blacklistedHandles mutableCopy];
    [blacklisted addObject:handle];
    self.blacklistedHandles = [blacklisted copy];
    if ([self.pinnedHandle isEqualToString:handle]) {
        self.pinnedHandle = nil;
        MFQuickReplyDockSavePinnedHandleForBundleIdentifier(
            nil, self.bundleIdentifier);
    }
    [self publishPresentationAnimated:YES];
}

- (BOOL)isSelectionTargetAvailable:(NSString *)handle {
    if (handle.length == 0 || (!self.liveDisplayChannel &&
        [self.blacklistedHandles containsObject:handle])) return NO;
    BOOL found = NO;
    BOOL activationAvailable = NO;
    BOOL pseudonymBlacklisted = NO;
    for (NSDictionary<NSString *, id> *item in self.rawItems) {
        if ([item[@"opaqueHandle"] isEqualToString:handle]) {
            found = YES;
            activationAvailable = [item[@"activationAvailable"] boolValue];
            pseudonymBlacklisted = self.liveDisplayChannel &&
                [self.blacklistedStableSessionPseudonyms
                    containsObject:item[@"stableSessionPseudonym"]];
            break;
        }
    }
    return found && activationAvailable && !pseudonymBlacklisted;
}

- (BOOL)requestSelectionForHandle:(NSString *)handle {
    if (!NSThread.isMainThread || handle.length == 0 ||
        self.pendingHandle.length > 0 ||
        [handle isEqualToString:self.selectedHandle]) {
        return NO;
    }
    id<MFQuickSessionDockHosting> host = self.presenter;
    NSUInteger bindingGeneration = self.presenterBindingGeneration;
    if (host == nil || ![self isSelectionTargetAvailable:handle]) return NO;
    NSString *processGeneration = self.processGeneration ?: @"";
    NSUInteger submissionGeneration = ++self.selectionSubmissionGeneration;
    self.pendingHandle = handle;
    self.remoteSelectionObservedWhilePending = NO;
    BOOL (^currentSubmission)(void) = ^BOOL{
        return [self canUseHost:host bindingGeneration:bindingGeneration] &&
            self.selectionSubmissionGeneration == submissionGeneration &&
            [(self.processGeneration ?: @"") isEqualToString:processGeneration] &&
            [self.pendingHandle isEqualToString:handle];
    };
    void (^abandonSubmission)(void) = ^{
        if (self.selectionSubmissionGeneration != submissionGeneration) return;
        self.pendingHandle = nil;
        self.pendingRequestIdentifier = nil;
        self.remoteSelectionObservedWhilePending = NO;
        [self publishPresentationAnimated:NO];
    };
    if (!currentSubmission()) {
        abandonSubmission();
        return NO;
    }
    if ([host respondsToSelector:@selector(prepareForUserConversationSelection)]) {
        [host prepareForUserConversationSelection];
    }
    if (!currentSubmission() || ![self isSelectionTargetAvailable:handle]) {
        abandonSubmission();
        return NO;
    }
    [self publishPresentationAnimated:NO];
    if (!currentSubmission() || ![self isSelectionTargetAvailable:handle]) {
        abandonSubmission();
        return NO;
    }
    __weak typeof(self) weakSelf = self;
    MFPlatformQuickReplyActivationCompletion platformCompletion =
        ^(NSString *completedRequestID,
                     BOOL acknowledged,
                     BOOL success,
                     NSString *reasonCode) {
        (void)reasonCode;
        typeof(self) strongSelf = weakSelf;
        if (strongSelf == nil ||
            strongSelf.selectionSubmissionGeneration != submissionGeneration ||
            ![strongSelf.pendingRequestIdentifier
                isEqualToString:completedRequestID]) {
            return;
        }
        NSString *target = strongSelf.pendingHandle;
        strongSelf.pendingHandle = nil;
        strongSelf.pendingRequestIdentifier = nil;
        strongSelf.selectedHandle =
            MFQuickSessionDockSelectionAfterCompletion(
                strongSelf.liveDisplayChannel,
                acknowledged,
                success,
                target,
                strongSelf.latestRemoteSelectedHandle,
                strongSelf.remoteSelectionObservedWhilePending);
        strongSelf.remoteSelectionObservedWhilePending = NO;
        [strongSelf publishPresentationAnimated:YES];
    };
    NSString *requestID = [MFPlatformQuickReplyTransport
        enqueueActivationForBundleIdentifier:self.bundleIdentifier
        opaqueHandle:handle timeToLive:MFQuickSessionActivationTimeToLive
        completion:platformCompletion];
    if (requestID.length == 0) {
        abandonSubmission();
        return NO;
    }
    if (!currentSubmission() || ![self isSelectionTargetAvailable:handle]) {
        [MFPlatformQuickReplyTransport cancelPendingRequestForBundleIdentifier:self.bundleIdentifier
            requestIdentifier:requestID];
        abandonSubmission();
        return NO;
    }
    self.pendingRequestIdentifier = requestID;
    return YES;
}

@end
