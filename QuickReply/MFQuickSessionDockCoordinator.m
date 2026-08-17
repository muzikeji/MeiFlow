#import "MFQuickSessionDockCoordinator.h"

#import "MFQuickReplyDockPreferences.h"
#import "MFQuickReplyTransport.h"
#import "MFQuickSessionDockView.h"
#import "SmallWindow/MFFlymeWindowShellPresenter.h"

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
@property (nonatomic, weak, nullable) MFFlymeWindowShellPresenter *presenter;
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

- (NSArray<NSDictionary<NSString *, id> *> *)projectedItems;

@end

@implementation MFQuickSessionDockCoordinator

+ (instancetype)sharedCoordinator {
    static MFQuickSessionDockCoordinator *coordinator;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        coordinator = [MFQuickSessionDockCoordinator new];
    });
    return coordinator;
}

- (instancetype)init {
    self = [super init];
    if (self != nil) {
        _processGeneration = @"";
        _rawItems = @[];
        _rebindingGeneration = NO;
        _pinnedHandle = MFQuickReplyDockLoadPinnedHandle();
        _frequentSessionsEnabled = MFQuickReplyDockLoadFrequentEnabled();
        _blacklistedHandles = MFQuickReplyDockLoadBlacklistedHandles();
        if ([_blacklistedHandles containsObject:_pinnedHandle]) {
            _pinnedHandle = nil;
            MFQuickReplyDockSavePinnedHandle(nil);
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
    CFNotificationCenterAddObserver(
        CFNotificationCenterGetDarwinNotifyCenter(),
        NULL,
        MFQuickSessionDockPreferencesDidChange,
        (__bridge CFStringRef)MFQuickReplyDockPreferencesChangedNotification,
        NULL,
        CFNotificationSuspensionBehaviorDeliverImmediately
    );
    NSDictionary<NSString *, id> *snapshot =
        [MFQuickReplyTransport latestSpringBoardSnapshotDictionary];
    if (snapshot != nil) {
        [self consumeTransportSnapshot:snapshot];
    }
}

- (void)attachPresenter:(MFFlymeWindowShellPresenter *)presenter {
    if (!NSThread.isMainThread) {
        __weak MFFlymeWindowShellPresenter *weakPresenter = presenter;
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

- (void)detachPresenterIfCurrent:(MFFlymeWindowShellPresenter *)presenter {
    if (!NSThread.isMainThread) {
        __weak MFFlymeWindowShellPresenter *weakPresenter = presenter;
        dispatch_async(dispatch_get_main_queue(), ^{
            MFFlymeWindowShellPresenter *strongPresenter = weakPresenter;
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
    self.frequentSessionsEnabled =
        MFQuickReplyDockLoadFrequentEnabled();
    self.blacklistedHandles =
        MFQuickReplyDockLoadBlacklistedHandles();
    self.pinnedHandle = MFQuickReplyDockLoadPinnedHandle();
    if ([self.blacklistedHandles containsObject:self.pinnedHandle]) {
        self.pinnedHandle = nil;
        MFQuickReplyDockSavePinnedHandle(nil);
    }
    [self publishPresentationAnimated:YES];
}

- (void)handleTransportSnapshot:(NSNotification *)notification {
    NSDictionary<NSString *, id> *snapshot =
        [notification.userInfo[MFQuickReplySnapshotUserInfoKey]
            isKindOfClass:NSDictionary.class] ?
        notification.userInfo[MFQuickReplySnapshotUserInfoKey] : nil;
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
        if (handle.length == 0 || handle.length > 128 ||
            avatarData.length == 0 ||
            avatarData.length > MFQuickReplyMaximumAvatarBytes ||
            unreadValue == nil ||
            CFGetTypeID((__bridge CFTypeRef)unreadValue) !=
                CFBooleanGetTypeID() ||
            [seen containsObject:handle]) {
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
            @"selected": @([item[@"selected"] boolValue]),
            @"hasUnread": @([unreadValue boolValue])
        }];
    }
    // Transport hello emits revision=0/items=[] as a generation reset. The
    // first client publication may also have a positive revision while only
    // one native observation has completed. `rebindComplete` is therefore
    // necessary but not sufficient for a Dock projection. This UI boundary
    // accepts only a nonempty, fully decoded snapshot from the current client
    // process; persisted Store values never stand in for a live projection.
    BOOL hasCompletedObservationSnapshot = incomingRevision > 0 &&
        incomingRebindComplete && incomingItems.count > 0 &&
        accepted.count == incomingItems.count;
    if (hasCompletedObservationSnapshot) {
        self.rawItems = [accepted copy];
        self.rebindingGeneration = NO;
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
    if (persistedInventoryComplete && self.pinnedHandle.length > 0 &&
        ![seen containsObject:self.pinnedHandle]) {
        self.pinnedHandle = nil;
        MFQuickReplyDockSavePinnedHandle(nil);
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
    NSLog(@"[MeiFlow] quick-session-dock event=snapshot-consumed revision=%llu incoming=%lu accepted=%lu authoritative=%d generationChanged=%d rebindComplete=%d persistedInventoryComplete=%d raw=%lu projected=%lu rebinding=%d presenterAttached=%d identityLogged=0 avatarBytesLogged=0",
          (unsigned long long)incomingRevision,
          (unsigned long)incomingItems.count,
          (unsigned long)accepted.count,
          hasCompletedObservationSnapshot,
          generationChanged,
          incomingRebindComplete,
          persistedInventoryComplete,
          (unsigned long)self.rawItems.count,
          (unsigned long)self.projectedItems.count,
          self.rebindingGeneration,
          self.presenter != nil);
    [self publishPresentationAnimated:generationChanged ||
        self.rebindingGeneration ? NO : YES];
}

- (NSArray<NSDictionary<NSString *, id> *> *)projectedItems {
    NSArray<NSDictionary<NSString *, id> *> *base = self.rawItems ?: @[];
    NSDictionary<NSString *, id> *pinned = nil;
    NSMutableArray<NSDictionary<NSString *, id> *> *remaining =
        [NSMutableArray arrayWithCapacity:base.count];
    for (NSDictionary<NSString *, id> *item in base) {
        if ([self.blacklistedHandles containsObject:item[@"opaqueHandle"]]) {
            continue;
        }
        if ([item[@"opaqueHandle"] isEqualToString:self.pinnedHandle]) {
            pinned = item;
        } else {
            [remaining addObject:item];
        }
    }
    NSArray<NSDictionary<NSString *, id> *> *frequent =
        [remaining sortedArrayUsingComparator:^NSComparisonResult(
            NSDictionary<NSString *, id> *left,
            NSDictionary<NSString *, id> *right
        ) {
            uint64_t leftCount =
                [left[@"activationCount"] unsignedLongLongValue];
            uint64_t rightCount =
                [right[@"activationCount"] unsignedLongLongValue];
            if (leftCount > rightCount) {
                return NSOrderedAscending;
            }
            if (leftCount < rightCount) {
                return NSOrderedDescending;
            }
            uint64_t leftFirst =
                [left[@"firstObservedSequence"] unsignedLongLongValue];
            uint64_t rightFirst =
                [right[@"firstObservedSequence"] unsignedLongLongValue];
            if (leftFirst < rightFirst) {
                return NSOrderedAscending;
            }
            if (leftFirst > rightFirst) {
                return NSOrderedDescending;
            }
            return [left[@"opaqueHandle"] compare:right[@"opaqueHandle"]];
        }];
    NSMutableArray<NSDictionary<NSString *, id> *> *result =
        [NSMutableArray arrayWithCapacity:base.count];
    NSMutableSet<NSString *> *seen = [NSMutableSet set];
    if (pinned != nil) {
        [result addObject:pinned];
        [seen addObject:self.pinnedHandle];
    }
    NSUInteger frequentAdded = 0;
    if (self.frequentSessionsEnabled) {
        for (NSDictionary<NSString *, id> *item in frequent) {
            if (frequentAdded == 2) {
                break;
            }
            [result addObject:item];
            [seen addObject:item[@"opaqueHandle"]];
            frequentAdded += 1;
        }
    }
    for (NSDictionary<NSString *, id> *item in base) {
        if ([seen containsObject:item[@"opaqueHandle"]] ||
            [self.blacklistedHandles containsObject:item[@"opaqueHandle"]]) {
            continue;
        }
        [seen addObject:item[@"opaqueHandle"]];
        [result addObject:item];
    }
    return [result copy];
}

- (void)publishPresentationAnimated:(BOOL)animated {
    MFFlymeWindowShellPresenter *presenter = self.presenter;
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
            hasUnread:[value[@"hasUnread"] boolValue]];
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
    MFQuickReplyDockSavePinnedHandle(handle);
    [self publishPresentationAnimated:YES];
    return YES;
}

- (void)blacklistHandle:(NSString *)handle {
    if (!NSThread.isMainThread ||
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
    if (!found || !MFQuickReplyDockAddBlacklistedHandle(handle)) {
        return;
    }
    NSMutableSet<NSString *> *blacklisted =
        [self.blacklistedHandles mutableCopy];
    [blacklisted addObject:handle];
    self.blacklistedHandles = [blacklisted copy];
    if ([self.pinnedHandle isEqualToString:handle]) {
        self.pinnedHandle = nil;
        MFQuickReplyDockSavePinnedHandle(nil);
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
    for (NSDictionary<NSString *, id> *item in self.rawItems) {
        if ([item[@"opaqueHandle"] isEqualToString:handle]) {
            found = YES;
            break;
        }
    }
    if (!found) {
        return;
    }
    self.pendingHandle = handle;
    [self publishPresentationAnimated:NO];
    __weak typeof(self) weakSelf = self;
    NSString *requestID = [MFQuickReplyTransport
        enqueueActivationForOpaqueSessionHandle:handle
        timeToLive:MFQuickSessionActivationTimeToLive
        completion:^(NSString *completedRequestID,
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
    }];
    if (requestID.length == 0) {
        self.pendingHandle = nil;
        [self publishPresentationAnimated:NO];
        return;
    }
    self.pendingRequestIdentifier = requestID;
}

@end
