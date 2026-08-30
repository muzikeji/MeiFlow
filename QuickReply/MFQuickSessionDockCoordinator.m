#import "MFQuickSessionDockCoordinator.h"

#import "MFQuickReplyDockPreferences.h"
#import "MFQuickReplyDockProjectionPolicy.h"
#import "MFQuickReplyLiveDisplayState.h"
#import "MFPlatformQuickReplyTransport.h"
#import "MFQuickReplyTransport.h"
#import "MFQuickSessionDockView.h"

#import <UIKit/UIKit.h>

static NSTimeInterval const MFQuickSessionActivationTimeToLive = 4.0;
static NSUInteger const MFQuickSessionMaximumItemCount =
    MFQuickReplySessionCountSafetyLimit;

@interface MFQuickSessionDockCoordinator (DockPreferences)
- (void)reloadDockPreferences;
@end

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
    dispatch_async(dispatch_get_main_queue(), ^{
        [[MFQuickSessionDockCoordinator sharedCoordinator]
            reloadDockPreferences];
    });
}

@interface MFQuickSessionDockCoordinator ()

@property (nonatomic, assign) BOOL started;
@property (nonatomic, copy) NSString *bundleIdentifier;
@property (nonatomic, weak, nullable) id<MFQuickSessionDockHosting> presenter;
@property (nonatomic, copy) NSString *processGeneration;
@property (nonatomic, copy) NSArray<NSDictionary<NSString *, id> *> *rawItems;
@property (nonatomic, assign) BOOL rebindingGeneration;
@property (nonatomic, copy, nullable) NSString *selectedHandle;
@property (nonatomic, copy, nullable) NSString *latestRemoteSelectedHandle;
@property (nonatomic, copy, nullable) NSString *pinnedHandle;
@property (nonatomic, assign) BOOL frequentSessionsEnabled;
@property (nonatomic, copy) NSSet<NSString *> *blacklistedHandles;
@property (nonatomic, copy, nullable) NSString *pendingHandle;
@property (nonatomic, copy, nullable) NSString *pendingRequestIdentifier;
@property (nonatomic, assign) uint64_t presentationRevision;
@property (nonatomic, assign) BOOL liveDisplayChannel;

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
        _frequentSessionsEnabled =
            MFQuickReplyDockLoadFrequentEnabledForBundleIdentifier(
                bundleIdentifier);
        _blacklistedHandles =
            MFQuickReplyDockLoadBlacklistedHandlesForBundleIdentifier(
                bundleIdentifier);
        if ([_blacklistedHandles containsObject:_pinnedHandle]) {
            _pinnedHandle = nil;
            MFQuickReplyDockSavePinnedHandleForBundleIdentifier(
                nil, bundleIdentifier);
        }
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
    [NSNotificationCenter.defaultCenter
        addObserver:self
           selector:@selector(handleTransportSnapshot:)
               name:MFQuickReplySnapshotDidChangeNotification
             object:MFQuickReplyTransport.class];
    [NSNotificationCenter.defaultCenter
        addObserver:self
           selector:@selector(handlePlatformTransportSnapshot:)
               name:MFPlatformQuickReplySnapshotDidChangeNotification
             object:MFPlatformQuickReplyTransport.class];
    CFNotificationCenterAddObserver(
        CFNotificationCenterGetDarwinNotifyCenter(),
        NULL,
        MFQuickSessionDockPreferencesDidChange,
        (__bridge CFStringRef)MFQuickReplyDockPreferencesChangedNotification,
        NULL,
        CFNotificationSuspensionBehaviorDeliverImmediately
    );
    NSDictionary<NSString *, id> *snapshot =
        [self.bundleIdentifier isEqualToString:@"com.tencent.xin"] ?
            [MFQuickReplyTransport latestSpringBoardSnapshotDictionary] :
            [MFPlatformQuickReplyTransport
                latestSpringBoardSnapshotForBundleIdentifier:
                    self.bundleIdentifier];
    if (snapshot != nil) {
        [self consumeTransportSnapshot:snapshot];
    }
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
    self.presenter.quickSessionSelectionRequestHandler = nil;
    self.presenter.quickSessionPinRequestHandler = nil;
    self.presenter.quickSessionBlacklistRequestHandler = nil;
    self.presenter = presenter;
    if (presenter == nil) {
        return;
    }
    __weak typeof(self) weakSelf = self;
    presenter.quickSessionSelectionRequestHandler = ^(NSString *handle) {
        [weakSelf requestSelectionForHandle:handle];
    };
    presenter.quickSessionPinRequestHandler = ^BOOL(NSString *handle) {
        return [weakSelf pinHandle:handle];
    };
    presenter.quickSessionBlacklistRequestHandler = ^(NSString *handle) {
        [weakSelf blacklistHandle:handle];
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
}

- (void)reloadDockPreferences {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self reloadDockPreferences];
        });
        return;
    }
    if (self.liveDisplayChannel) {
        [self publishPresentationAnimated:NO];
        return;
    }
    self.frequentSessionsEnabled =
        MFQuickReplyDockLoadFrequentEnabledForBundleIdentifier(
            self.bundleIdentifier);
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
    [self publishPresentationAnimated:YES];
}

- (void)handleTransportSnapshot:(NSNotification *)notification {
    if (![self.bundleIdentifier isEqualToString:@"com.tencent.xin"]) {
        return;
    }
    NSDictionary<NSString *, id> *snapshot =
        [notification.userInfo[MFQuickReplySnapshotUserInfoKey]
            isKindOfClass:NSDictionary.class] ?
        notification.userInfo[MFQuickReplySnapshotUserInfoKey] : nil;
    if (snapshot != nil) {
        [self consumeTransportSnapshot:snapshot];
    }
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
    BOOL generationChanged = self.processGeneration.length > 0 &&
        ![self.processGeneration isEqualToString:generation];
    self.processGeneration = generation;
    NSMutableArray<NSDictionary<NSString *, id> *> *accepted =
        [NSMutableArray arrayWithCapacity:MIN(
            incomingItems.count,
            MFQuickSessionMaximumItemCount)];
    NSMutableSet<NSString *> *seen = [NSMutableSet set];
    for (id candidate in incomingItems) {
        if (accepted.count == MFQuickSessionMaximumItemCount ||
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
        BOOL liveValuesValid = !liveDisplayChannel ||
            (selectedValue != nil && activationValue != nil &&
             ordinal != nil &&
             CFGetTypeID((__bridge CFTypeRef)selectedValue) ==
                 CFBooleanGetTypeID() &&
             CFGetTypeID((__bridge CFTypeRef)activationValue) ==
                 CFBooleanGetTypeID());
        if (handle.length == 0 || handle.length > 128 ||
            avatarData.length == 0 ||
            avatarData.length > MFQuickReplyMaximumAvatarBytes ||
            unreadValue == nil ||
            CFGetTypeID((__bridge CFTypeRef)unreadValue) !=
                CFBooleanGetTypeID() ||
            [seen containsObject:handle] || !liveValuesValid) {
            continue;
        }
        UIImage *image = [UIImage imageWithData:avatarData scale:1.0];
        if (image == nil || image.CGImage == NULL) {
            continue;
        }
        [seen addObject:handle];
        [accepted addObject:@{
            @"opaqueHandle": handle,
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
        incomingRebindComplete && accepted.count == incomingItems.count &&
        (liveDisplayChannel || incomingItems.count > 0);
    self.liveDisplayChannel = liveDisplayChannel &&
        hasCompletedObservationSnapshot;
    if (hasCompletedObservationSnapshot) {
        self.rawItems = [accepted copy];
        self.rebindingGeneration = NO;
        if (liveDisplayChannel) {
            self.pinnedHandle = nil;
            self.blacklistedHandles = [NSSet set];
            self.frequentSessionsEnabled = NO;
        }
    } else {
        // Fail visibly while the client is absent, rebinding, empty, or
        // malformed. Do not retain or bootstrap Store-backed avatar visuals.
        self.rawItems = @[];
        self.rebindingGeneration = YES;
        self.pendingHandle = nil;
        self.pendingRequestIdentifier = nil;
        self.latestRemoteSelectedHandle = nil;
        self.selectedHandle = nil;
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
    if (hasCompletedObservationSnapshot) {
        self.latestRemoteSelectedHandle = remoteSelected;
    }
    // A snapshot produced during a pending command must not move the blue
    // ring before that exact request receives a successful ACK.
    if (self.pendingHandle.length == 0) {
        self.selectedHandle = remoteSelected;
    }
    NSLog(@"[MeiFlow] quick-session-dock event=snapshot-consumed bundle=%@ revision=%llu incoming=%lu accepted=%lu authoritative=%d liveDisplay=%d generationChanged=%d rebindComplete=%d persistedInventoryComplete=%d pinRetirementEligible=%d raw=%lu projected=%lu rebinding=%d presenterAttached=%d identityLogged=0 avatarBytesLogged=0",
          self.bundleIdentifier,
          (unsigned long long)incomingRevision,
          (unsigned long)incomingItems.count,
          (unsigned long)accepted.count,
          hasCompletedObservationSnapshot,
          self.liveDisplayChannel,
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
        return self.rawItems ?: @[];
    }
    return MFQuickReplyProjectTransportDockItems(
        self.rawItems ?: @[],
        self.pinnedHandle,
        self.blacklistedHandles ?: [NSSet set],
        self.frequentSessionsEnabled
    );
}

- (void)publishPresentationAnimated:(BOOL)animated {
    id<MFQuickSessionDockHosting> presenter = self.presenter;
    if (presenter == nil) {
        return;
    }
    NSMutableArray<MFQuickSessionDockItem *> *items = [NSMutableArray array];
    for (NSDictionary<NSString *, id> *value in [self projectedItems]) {
        MFQuickSessionDockItem *item = [[MFQuickSessionDockItem alloc]
            initWithOpaqueSessionHandle:value[@"opaqueHandle"]
            avatarImage:value[@"avatarImage"]
            selected:[value[@"opaqueHandle"]
                isEqualToString:self.selectedHandle]
            pinned:[value[@"opaqueHandle"]
                isEqualToString:self.pinnedHandle]
            hasUnread:[value[@"hasUnread"] boolValue]
            activationAvailable:
                [value[@"activationAvailable"] boolValue]
            preferenceActionsAvailable:!self.liveDisplayChannel];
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
    if (self.liveDisplayChannel || !NSThread.isMainThread ||
        handle.length == 0 ||
        self.pendingHandle.length > 0 ||
        [self.blacklistedHandles containsObject:handle]) {
        return NO;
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
    if ([self.pinnedHandle isEqualToString:handle]) {
        return YES;
    }
    self.pinnedHandle = handle;
    MFQuickReplyDockSavePinnedHandleForBundleIdentifier(
        handle, self.bundleIdentifier);
    [self publishPresentationAnimated:YES];
    return YES;
}

- (void)blacklistHandle:(NSString *)handle {
    if (self.liveDisplayChannel || !NSThread.isMainThread ||
        !MFQuickReplyDockPersistentHandleIsValid(handle) ||
        self.pendingHandle.length > 0 ||
        [self.blacklistedHandles containsObject:handle]) {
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

- (void)requestSelectionForHandle:(NSString *)handle {
    if (!NSThread.isMainThread || handle.length == 0 ||
        self.pendingHandle.length > 0 ||
        [self.blacklistedHandles containsObject:handle] ||
        [handle isEqualToString:self.selectedHandle]) {
        return;
    }
    BOOL found = NO;
    BOOL activationAvailable = NO;
    for (NSDictionary<NSString *, id> *item in self.rawItems) {
        if ([item[@"opaqueHandle"] isEqualToString:handle]) {
            found = YES;
            activationAvailable = [item[@"activationAvailable"] boolValue];
            break;
        }
    }
    if (!found || !activationAvailable) {
        return;
    }
    self.pendingHandle = handle;
    [self publishPresentationAnimated:NO];
    __weak typeof(self) weakSelf = self;
    MFPlatformQuickReplyActivationCompletion platformCompletion =
        ^(NSString *completedRequestID,
                     BOOL acknowledged,
                     BOOL success,
                     NSString *reasonCode) {
        (void)reasonCode;
        typeof(self) strongSelf = weakSelf;
        if (strongSelf == nil ||
            ![strongSelf.pendingRequestIdentifier
                isEqualToString:completedRequestID]) {
            return;
        }
        NSString *target = strongSelf.pendingHandle;
        strongSelf.pendingHandle = nil;
        strongSelf.pendingRequestIdentifier = nil;
        if (acknowledged && success) {
            strongSelf.selectedHandle = target;
        } else {
            strongSelf.selectedHandle =
                strongSelf.latestRemoteSelectedHandle;
        }
        [strongSelf publishPresentationAnimated:YES];
    };
    NSString *requestID = nil;
    if ([self.bundleIdentifier isEqualToString:@"com.tencent.xin"]) {
        requestID = [MFQuickReplyTransport
            enqueueActivationForOpaqueSessionHandle:handle
            timeToLive:MFQuickSessionActivationTimeToLive
            completion:platformCompletion];
    } else {
        requestID = [MFPlatformQuickReplyTransport
            enqueueActivationForBundleIdentifier:self.bundleIdentifier
            opaqueHandle:handle
            timeToLive:MFQuickSessionActivationTimeToLive
            completion:platformCompletion];
    }
    if (requestID.length == 0) {
        self.pendingHandle = nil;
        [self publishPresentationAnimated:NO];
        return;
    }
    self.pendingRequestIdentifier = requestID;
}

@end
