#import "MFQuickSessionDockCoordinator.h"

#import "MFQuickReplyTransport.h"
#import "MFQuickSessionDockView.h"
#import "SmallWindow/MFFlymeWindowShellPresenter.h"

#import <UIKit/UIKit.h>

static NSTimeInterval const MFQuickSessionActivationTimeToLive = 4.0;
static NSUInteger const MFQuickSessionMaximumItemCount =
    MFQuickReplySessionCountSafetyLimit;
static NSString * const MFQuickSessionPinnedHandlePreferenceKey =
    @"QuickReplyPinnedOpaqueHandle";
static NSString * const MFQuickSessionPreferenceDomain =
    @"com.xcode.meiflow";

static BOOL MFQuickSessionPersistentHandleIsValid(id value) {
    return [value isKindOfClass:NSString.class] &&
        [(NSString *)value length] == 36 &&
        [[NSUUID alloc] initWithUUIDString:value] != nil;
}

static NSString *MFQuickSessionLoadPinnedHandle(void) {
    CFPropertyListRef value = CFPreferencesCopyAppValue(
        (__bridge CFStringRef)MFQuickSessionPinnedHandlePreferenceKey,
        (__bridge CFStringRef)MFQuickSessionPreferenceDomain
    );
    id object = CFBridgingRelease(value);
    return MFQuickSessionPersistentHandleIsValid(object) ?
        [object copy] : nil;
}

static void MFQuickSessionSavePinnedHandle(NSString *handle) {
    CFPreferencesSetAppValue(
        (__bridge CFStringRef)MFQuickSessionPinnedHandlePreferenceKey,
        MFQuickSessionPersistentHandleIsValid(handle) ?
            (__bridge CFPropertyListRef)handle : NULL,
        (__bridge CFStringRef)MFQuickSessionPreferenceDomain
    );
    CFPreferencesAppSynchronize(
        (__bridge CFStringRef)MFQuickSessionPreferenceDomain
    );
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
@property (nonatomic, copy, nullable) NSString *pendingHandle;
@property (nonatomic, copy, nullable) NSString *pendingRequestIdentifier;
@property (nonatomic, assign) uint64_t presentationRevision;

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
        _pinnedHandle = MFQuickSessionLoadPinnedHandle();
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
    self.presenter = nil;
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
    if (generationChanged || !incomingRebindComplete) {
        // Keep the last decoded avatar values mounted while the new client
        // process performs its first native enumeration. Old handles are
        // intentionally non-interactive until a matching new-generation
        // snapshot arrives; no stale native pointer crosses this boundary.
        self.rebindingGeneration = YES;
        self.pendingHandle = nil;
        self.pendingRequestIdentifier = nil;
    }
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
        if (handle.length == 0 || handle.length > 128 ||
            avatarData.length == 0 ||
            avatarData.length > MFQuickReplyMaximumAvatarBytes ||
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
            @"selected": @([item[@"selected"] boolValue])
        }];
    }
    // Transport hello emits revision=0/items=[] as a generation reset. The
    // The first client publication may have a positive revision while only a
    // single native conversation has been observed. The explicit completion
    // marker is a rebind interaction gate, not proof of full conversation
    // enumeration; the adapter owns that narrower evidence contract.
    BOOL hasCompletedObservationSnapshot = incomingRevision > 0 &&
        incomingRebindComplete;
    BOOL shouldApplyPersistedVisuals = incomingRevision == 0 &&
        !incomingRebindComplete && persistedInventoryComplete;
    if (!self.rebindingGeneration || hasCompletedObservationSnapshot ||
        shouldApplyPersistedVisuals) {
        self.rawItems = [accepted copy];
    }
    if (hasCompletedObservationSnapshot) {
        self.rebindingGeneration = NO;
    }
    // The generation-reset hello intentionally carries no items. Retained
    // visual state must survive that empty handshake. Only the explicit
    // complete persisted inventory may remove a pin that is no longer
    // present; a partial native observation must never erase it.
    if (persistedInventoryComplete && self.pinnedHandle.length > 0 &&
        ![seen containsObject:self.pinnedHandle]) {
        self.pinnedHandle = nil;
        MFQuickSessionSavePinnedHandle(nil);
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
    [self publishPresentationAnimated:generationChanged ||
        self.rebindingGeneration ? NO : YES];
}

- (NSArray<NSDictionary<NSString *, id> *> *)projectedItems {
    NSArray<NSDictionary<NSString *, id> *> *base = self.rawItems ?: @[];
    NSDictionary<NSString *, id> *pinned = nil;
    NSMutableArray<NSDictionary<NSString *, id> *> *remaining =
        [NSMutableArray arrayWithCapacity:base.count];
    for (NSDictionary<NSString *, id> *item in base) {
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
    for (NSDictionary<NSString *, id> *item in frequent) {
        if (frequentAdded == 2) {
            break;
        }
        [result addObject:item];
        [seen addObject:item[@"opaqueHandle"]];
        frequentAdded += 1;
    }
    for (NSDictionary<NSString *, id> *item in base) {
        if ([seen containsObject:item[@"opaqueHandle"]]) {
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
                isEqualToString:self.pinnedHandle]];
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
        self.pendingHandle.length > 0) {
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
    MFQuickSessionSavePinnedHandle(handle);
    [self publishPresentationAnimated:YES];
    return YES;
}

- (void)requestSelectionForHandle:(NSString *)handle {
    if (!NSThread.isMainThread || handle.length == 0 ||
        self.pendingHandle.length > 0 ||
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
