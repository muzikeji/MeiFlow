// The SpringBoard half of the session transport: endpoints, per-platform
// server state, one handler per message, challenges and activation commands.
// The App half is MFPlatformQuickReplyTransportClient.m (audit D24).
#import "MFPlatformQuickReplyTransportWire.h"

NSNotificationName const MFPlatformQuickReplySnapshotDidChangeNotification =
    @"com.xcode.meiflow.platform-quick-reply.snapshot.changed";

NSString * const MFPlatformQuickReplySnapshotUserInfoKey = @"snapshot";

NSString * const MFPlatformQuickReplyBundleIdentifierUserInfoKey =
    @"bundleIdentifier";

static SInt32 const MFPlatformQuickReplyBlacklistPreviewMessageID = 106;

static NSTimeInterval const MFPlatformQuickReplyMinimumTTL = 0.50;

static NSTimeInterval const MFPlatformQuickReplyMaximumTTL = 8.0;

static NSTimeInterval const MFPlatformQuickReplyMaximumChallengeTTL = 45.0;

static NSUInteger const MFPlatformQuickReplyMaximumPreparedChallenges = 8;

// A notification only suggests that a conversation has unread messages; the
// App owns that state. SpringBoard shows the mark at once and withdraws it if
// the App has not confirmed it (its inventory or its own delta) by then.
#ifndef MF_NOTIFICATION_UNREAD_HINT_SECONDS
#define MF_NOTIFICATION_UNREAD_HINT_SECONDS 10.0
#endif

static NSString * const MFPlatformNotificationActionActivate = @"activate";

static NSString * const MFPlatformNotificationActionUnread = @"mark-unread";

static NSString * const MFPlatformQQBundle = MF_NS(MF_BUNDLE_ID_QQ);

static NSString * const MFPlatformWeChatBundle = MF_NS(MF_BUNDLE_ID_WECHAT);

static NSString * const MFPlatformDouyinBundle =
    MF_NS(MF_BUNDLE_ID_DOUYIN);

typedef struct {
    MFQuickReplyPlatform platform;
} MFPlatformQuickReplyServerEndpoint;

static const MFPlatformQuickReplyServerEndpoint
    MFPlatformQuickReplyQQEndpoint = { MFQuickReplyPlatformQQ };

static const MFPlatformQuickReplyServerEndpoint
    MFPlatformQuickReplyDouyinEndpoint = { MFQuickReplyPlatformDouyin };

static const MFPlatformQuickReplyServerEndpoint
    MFPlatformQuickReplyWeChatEndpoint = { MFQuickReplyPlatformWeChat };

@interface MFPlatformNotificationIdentityChallenge : NSObject
@property (nonatomic, copy) NSData *key;
@property (nonatomic, copy) NSArray<NSData *> *tokens;
@property (nonatomic, copy) NSDate *expiration;
@end

@implementation MFPlatformNotificationIdentityChallenge
@end

@interface MFPlatformQuickReplyServerState : NSObject
@property (nonatomic, copy) NSString *bundleIdentifier;
@property (nonatomic, copy) NSString *platformIdentifier;
@property (nonatomic, strong) MFQuickReplyLiveDisplayState *liveDisplayState;
@property (nonatomic, copy) NSString *generation;
@property (nonatomic, copy) NSString *clientNonce;
@property (nonatomic, copy) NSString *serverNonce;
@property (nonatomic, copy) NSDictionary<NSString *, id> *latestSnapshot;
@property (nonatomic, copy, nullable) NSString *pendingRequestIdentifier;
@property (nonatomic, copy, nullable) NSString *pendingOpaqueHandle;
@property (nonatomic, assign) BOOL pendingActivationDispatched;
@property (nonatomic, assign) BOOL pendingActivationInvalidated;
@property (nonatomic, assign) BOOL pendingActivationSawNewUnread;
@property (nonatomic, copy, nullable) NSDate *pendingExpiration;
@property (nonatomic, copy, nullable)
    MFPlatformQuickReplyActivationCompletion pendingCompletion;
@property (nonatomic, copy, nullable) NSString *pendingCommandKind;
@property (nonatomic, copy, nullable) NSString *pendingChallengeIdentifier;
@property (nonatomic, copy, nullable) NSData *pendingChallengeKey;
@property (nonatomic, copy, nullable) NSArray<NSData *> *pendingCandidateTokens;
@property (nonatomic, copy, nullable) NSString *pendingNotificationAction;
@property (nonatomic, strong, nullable) NSNumber *pendingNotificationUnread;
@property (nonatomic, assign) NSTimeInterval
    pendingPostLookupActivationTimeToLive;
@property (nonatomic, assign) BOOL pendingNotificationLookupAwaitingRevision;
@property (nonatomic, assign) uint64_t pendingNotificationLookupRevision;
@property (nonatomic, strong)
    NSMutableDictionary<NSString *, MFPlatformNotificationIdentityChallenge *>
        *notificationChallenges;
@property (nonatomic, strong)
    NSMutableDictionary<NSString *, NSNumber *> *liveUnreadOverridesByHandle;
// A notification's unread mark that still waits for the App, by handle. The
// number tells one mark from a later one on the same conversation.
@property (nonatomic, strong)
    NSMutableDictionary<NSString *, NSNumber *> *notificationUnreadHintsByHandle;
@property (nonatomic, assign) uint64_t notificationUnreadHintCount;
@end

@implementation MFPlatformQuickReplyServerState
@end

@interface MFPlatformQuickReplyTransport ()
+ (CFDataRef)handleSpringBoardMessageID:(SInt32)messageID
                                     data:(CFDataRef)data
                         expectedPlatform:(MFQuickReplyPlatform)expectedPlatform
    CF_RETURNS_RETAINED;
+ (CFDataRef)serveBlacklistPreviewRequest:(NSDictionary *)request
    state:(MFPlatformQuickReplyServerState *)state
    expectedPlatform:(MFQuickReplyPlatform)expectedPlatform
    CF_RETURNS_RETAINED;
+ (CFDataRef)serveHelloRequest:(NSDictionary *)request
    state:(MFPlatformQuickReplyServerState *)state
    configuration:(NSDictionary *)configuration
    CF_RETURNS_RETAINED;
+ (CFDataRef)serveLiveDisplayRequest:(NSDictionary *)request
    state:(MFPlatformQuickReplyServerState *)state
    expectedPlatform:(MFQuickReplyPlatform)expectedPlatform
    CF_RETURNS_RETAINED;
+ (CFDataRef)serveLiveSelectionRequest:(NSDictionary *)request
    state:(MFPlatformQuickReplyServerState *)state
    expectedPlatform:(MFQuickReplyPlatform)expectedPlatform
    CF_RETURNS_RETAINED;
+ (CFDataRef)serveNotificationLookupAckRequest:(NSDictionary *)request
    state:(MFPlatformQuickReplyServerState *)state
    CF_RETURNS_RETAINED;
+ (CFDataRef)serveUnreadUpdateRequest:(NSDictionary *)request
    state:(MFPlatformQuickReplyServerState *)state
    CF_RETURNS_RETAINED;
+ (CFDataRef)serveFetchRequest:(NSDictionary *)request
    state:(MFPlatformQuickReplyServerState *)state
    CF_RETURNS_RETAINED;
+ (CFDataRef)serveActivationAckRequest:(NSDictionary *)request
    state:(MFPlatformQuickReplyServerState *)state
    CF_RETURNS_RETAINED;
+ (nullable NSString *)enqueueNotificationChallengeForBundleIdentifier:
        (NSString *)bundleIdentifier
                                             challengeIdentifier:
        (NSString *)challengeIdentifier
                                                           action:
        (NSString *)action
                                                        hasUnread:(BOOL)hasUnread
                                                       timeToLive:
        (NSTimeInterval)timeToLive
                                                        completion:
        (MFPlatformQuickReplyActivationCompletion)completion;
@end

static NSMutableDictionary<NSString *, MFPlatformQuickReplyServerState *>
    *MFPlatformServerStates;

static CFMessagePortRef MFPlatformQuickReplyQQServerPort;

static CFRunLoopSourceRef MFPlatformQuickReplyQQServerSource;

static CFMessagePortRef MFPlatformQuickReplyDouyinServerPort;

static CFRunLoopSourceRef MFPlatformQuickReplyDouyinServerSource;

static CFMessagePortRef MFPlatformQuickReplyWeChatServerPort;

static CFRunLoopSourceRef MFPlatformQuickReplyWeChatServerSource;

static void MFPlatformPostSnapshot(MFPlatformQuickReplyServerState *state);

static BOOL MFPlatformReadInteger(id value, uint64_t *result) {
    if (![value isKindOfClass:NSNumber.class] ||
        MFPlatformIsBoolean(value) ||
        CFNumberIsFloatType((__bridge CFNumberRef)value)) {
        return NO;
    }
    int64_t integer = 0;
    if (!CFNumberGetValue((__bridge CFNumberRef)value,
                          kCFNumberSInt64Type,
                          &integer) || integer < 0) {
        return NO;
    }
    if (result != NULL) {
        *result = (uint64_t)integer;
    }
    return YES;
}

static BOOL MFPlatformProtocolStringMatches(
    id value,
    NSString *expected,
    NSUInteger maximumCharacters,
    NSUInteger maximumBytes
) {
    return MFPlatformBoundedString(value, NO, maximumCharacters, maximumBytes) &&
        [expected isEqualToString:(NSString *)value];
}

static BOOL MFPlatformStateUsesLiveDisplay(
    MFPlatformQuickReplyServerState *state
) {
    return [state.latestSnapshot[@"channel"]
        isEqualToString:MFQuickReplyLiveDisplayChannelIdentifier];
}

static NSDictionary<NSString *, id> *
MFPlatformSnapshotByApplyingLiveUnreadOverrides(
    MFPlatformQuickReplyServerState *state,
    NSDictionary<NSString *, id> *baseSnapshot,
    BOOL reconcileWithClient
) {
    if (!MFPlatformStateUsesLiveDisplay(state) ||
        ![baseSnapshot isKindOfClass:NSDictionary.class]) {
        return baseSnapshot;
    }
    NSArray<NSDictionary<NSString *, id> *> *baseItems =
        [baseSnapshot[@"items"] isKindOfClass:NSArray.class] ?
            baseSnapshot[@"items"] : @[];
    NSMutableDictionary<NSString *, NSDictionary<NSString *, id> *> *byHandle =
        [NSMutableDictionary dictionaryWithCapacity:baseItems.count];
    for (NSDictionary<NSString *, id> *item in baseItems) {
        NSString *handle = [item[@"opaqueHandle"] isKindOfClass:NSString.class] ?
            item[@"opaqueHandle"] : nil;
        if (handle.length > 0) {
            byHandle[handle] = item;
        }
    }
    if (reconcileWithClient) {
        for (NSString *handle in
                state.liveUnreadOverridesByHandle.allKeys.copy) {
            NSDictionary<NSString *, id> *item = byHandle[handle];
            NSNumber *override = state.liveUnreadOverridesByHandle[handle];
            // A newer native inventory can report new messages after a read ACK.
            if (item == nil ||
                [item[@"hasUnread"] boolValue] == override.boolValue ||
                (!override.boolValue && [item[@"hasUnread"] boolValue]) ||
                ([item[@"selected"] boolValue] &&
                 ![item[@"hasUnread"] boolValue])) {
                [state.liveUnreadOverridesByHandle removeObjectForKey:handle];
                [state.notificationUnreadHintsByHandle removeObjectForKey:handle];
            }
        }
    }
    if (state.liveUnreadOverridesByHandle.count == 0) {
        return baseSnapshot;
    }
    NSMutableArray<NSDictionary<NSString *, id> *> *items =
        [NSMutableArray arrayWithCapacity:baseItems.count];
    for (NSDictionary<NSString *, id> *item in baseItems) {
        NSNumber *override =
            state.liveUnreadOverridesByHandle[item[@"opaqueHandle"]];
        if (override == nil ||
            [item[@"hasUnread"] boolValue] == override.boolValue) {
            [items addObject:item];
            continue;
        }
        NSMutableDictionary<NSString *, id> *updated = [item mutableCopy];
        updated[@"hasUnread"] = @(override.boolValue);
        [items addObject:[updated copy]];
    }
    NSMutableDictionary<NSString *, id> *snapshot = [baseSnapshot mutableCopy];
    snapshot[@"items"] = [items copy];
    return [snapshot copy];
}

static void MFPlatformNoteUnreadEvidenceForPendingActivation(
    MFPlatformQuickReplyServerState *state, NSArray<NSDictionary *> *changes
) {
    if (!state.pendingActivationDispatched ||
        ![state.pendingCommandKind isEqualToString:MFPlatformCommandKindActivation]) return;
    for (NSDictionary *change in changes) {
        if ([change[@"hasUnread"] boolValue] &&
            [change[@"opaqueHandle"] isEqualToString:state.pendingOpaqueHandle]) {
            state.pendingActivationSawNewUnread = YES;
            return;
        }
    }
}

// Unread bits live only in the current live-v2 snapshot; there is no
// persistent Store to fall back to (429).
static BOOL MFPlatformApplyUnreadChanges(
    MFPlatformQuickReplyServerState *state,
    NSArray<NSDictionary<NSString *, id> *> *changes
) {
    if (state == nil || changes.count == 0 ||
        !MFPlatformStateUsesLiveDisplay(state)) {
        return NO;
    }
    NSArray<NSDictionary<NSString *, id> *> *items =
        [state.latestSnapshot[@"items"] isKindOfClass:NSArray.class] ?
            state.latestSnapshot[@"items"] : @[];
    NSMutableDictionary<NSString *, NSDictionary<NSString *, id> *>
        *itemsByHandle =
            [NSMutableDictionary dictionaryWithCapacity:items.count];
    for (NSDictionary<NSString *, id> *item in items) {
        NSString *handle = item[@"opaqueHandle"];
        if (MFPlatformIsUUID(handle)) {
            itemsByHandle[handle] = item;
        }
    }
    BOOL changed = NO;
    for (NSDictionary<NSString *, id> *change in changes) {
        NSString *handle = change[@"opaqueHandle"];
        NSDictionary<NSString *, id> *item = itemsByHandle[handle];
        if (item == nil) {
            return NO;
        }
        changed = changed ||
            [item[@"hasUnread"] boolValue] !=
                [change[@"hasUnread"] boolValue];
    }
    // Whoever writes a conversation's unread state settles a mark that was
    // waiting for the App; the notification path arms its own afterwards.
    for (NSDictionary<NSString *, id> *change in changes) {
        [state.notificationUnreadHintsByHandle
            removeObjectForKey:change[@"opaqueHandle"]];
    }
    MFPlatformNoteUnreadEvidenceForPendingActivation(state, changes);
    if (!changed) {
        MFVerboseLog(@"[MeiFlow] platform-quick-reply-unread event=no-change platform=%@ requested=%lu snapshotRepublished=0 channel=live-v2 identityLogged=0 contentCaptured=0",
              state.platformIdentifier,
              (unsigned long)changes.count);
        return YES;
    }
    for (NSDictionary<NSString *, id> *change in changes) {
        state.liveUnreadOverridesByHandle[change[@"opaqueHandle"]] =
            @([change[@"hasUnread"] boolValue]);
    }
    state.latestSnapshot =
        MFPlatformSnapshotByApplyingLiveUnreadOverrides(
            state, state.liveDisplayState.latestSnapshot, NO);
    MFPlatformPostSnapshot(state);
    MFVerboseLog(@"[MeiFlow] platform-quick-reply-unread event=accepted platform=%@ requested=%lu revision=%llu snapshotRepublished=1 channel=live-v2 identityLogged=0 contentCaptured=0",
          state.platformIdentifier,
          (unsigned long)changes.count,
          (unsigned long long)
              [state.latestSnapshot[@"revision"] unsignedLongLongValue]);
    return YES;
}

// Withdrawing a mark returns to what the App last said. The mark was only
// made over "no unread", so that is written back explicitly: the inventory
// underneath may be older than the App's own delta (Douyin).
static void MFPlatformWithdrawNotificationUnreadHint(
    MFPlatformQuickReplyServerState *state, NSString *handle, NSNumber *hint
) {
    // Settled by the App or by opening the conversation, or renewed by a
    // later notification, in the meantime.
    if (![state.notificationUnreadHintsByHandle[handle] isEqual:hint]) {
        return;
    }
    [state.notificationUnreadHintsByHandle removeObjectForKey:handle];
    if (![state.liveUnreadOverridesByHandle[handle] boolValue] ||
        !MFPlatformStateUsesLiveDisplay(state)) {
        return;
    }
    state.liveUnreadOverridesByHandle[handle] = @NO;
    state.latestSnapshot =
        MFPlatformSnapshotByApplyingLiveUnreadOverrides(
            state, state.liveDisplayState.latestSnapshot, NO);
    MFPlatformPostSnapshot(state);
    NSLog(@"[MeiFlow] platform-quick-reply-unread event=notification-mark-withdrawn platform=%@ reason=app-never-confirmed waitedSeconds=%.0f snapshotRepublished=1 channel=live-v2 identityLogged=0 contentCaptured=0",
          state.platformIdentifier,
          (double)MF_NOTIFICATION_UNREAD_HINT_SECONDS);
}

// The wait is this mark's own timer, not a deadline read off a clock: only
// the mark it was started for can be withdrawn by it.
static void MFPlatformArmNotificationUnreadHint(
    MFPlatformQuickReplyServerState *state, NSString *handle
) {
    state.notificationUnreadHintCount += 1;
    NSNumber *hint = @(state.notificationUnreadHintCount);
    state.notificationUnreadHintsByHandle[handle] = hint;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
        (int64_t)(MF_NOTIFICATION_UNREAD_HINT_SECONDS * NSEC_PER_SEC)),
        dispatch_get_main_queue(), ^{
            MFPlatformWithdrawNotificationUnreadHint(state, handle, hint);
        });
}

static NSDictionary *MFPlatformDecode(CFDataRef data, CFIndex limit) {
    if (data == NULL || CFDataGetLength(data) <= 0 ||
        CFDataGetLength(data) > limit) {
        return nil;
    }
    id decoded = [NSPropertyListSerialization
        propertyListWithData:(__bridge NSData *)data
                     options:NSPropertyListImmutable
                      format:NULL
                       error:NULL];
    return [decoded isKindOfClass:NSDictionary.class] ? decoded : nil;
}

static CFDataRef MFPlatformRetainedReply(id propertyList, CFIndex limit) {
    NSData *data = MFPlatformEncode(propertyList, limit);
    return data.length == 0 ? NULL : CFBridgingRetain(data);
}

static NSDictionary *MFPlatformResponse(NSString *status,
                                        MFPlatformQuickReplyServerState *state,
                                        NSDictionary *extra) {
    NSMutableDictionary *response = [@{
        @"protocolVersion": @(MFPlatformQuickReplyProtocolVersion),
        @"status": status ?: @"rejected",
        @"platform": state.platformIdentifier ?: @"",
        @"processGeneration": state.generation ?: @"",
        @"clientNonce": state.clientNonce ?: @"",
        @"serverNonce": state.serverNonce ?: @""
    } mutableCopy];
    [response addEntriesFromDictionary:extra ?: @{}];
    return response;
}

static BOOL MFPlatformAuthenticatedRequest(
    NSDictionary *request,
    MFPlatformQuickReplyServerState *state,
    NSString *operation
) {
    return state != nil &&
        MFPlatformProtocolStringMatches(request[@"op"], operation, 32, 64) &&
        MFPlatformProtocolStringMatches(request[@"bundleIdentifier"],
                                        state.bundleIdentifier, 255, 512) &&
        MFPlatformProtocolStringMatches(request[@"platform"],
                                        state.platformIdentifier, 32, 64) &&
        MFPlatformProtocolStringMatches(request[@"processGeneration"],
                                        state.generation, 36, 36) &&
        MFPlatformProtocolStringMatches(request[@"clientNonce"],
                                        state.clientNonce, 36, 36) &&
        MFPlatformProtocolStringMatches(request[@"serverNonce"],
                                        state.serverNonce, 36, 36) &&
        MFPlatformIsUUID(request[@"processGeneration"]) &&
        MFPlatformIsUUID(request[@"clientNonce"]) &&
        MFPlatformIsUUID(request[@"serverNonce"]) &&
        MFPlatformIsUUID(state.generation) &&
        MFPlatformIsUUID(state.clientNonce) &&
        MFPlatformIsUUID(state.serverNonce);
}

static void MFPlatformPostSnapshot(MFPlatformQuickReplyServerState *state) {
    if (state.bundleIdentifier.length == 0 || state.latestSnapshot == nil) {
        return;
    }
    [[NSNotificationCenter defaultCenter]
        postNotificationName:MFPlatformQuickReplySnapshotDidChangeNotification
                      object:MFPlatformQuickReplyTransport.class
                    userInfo:@{
        MFPlatformQuickReplyBundleIdentifierUserInfoKey:
            state.bundleIdentifier,
        MFPlatformQuickReplySnapshotUserInfoKey: state.latestSnapshot
    }];
}

static void MFPlatformPruneNotificationChallenges(
    MFPlatformQuickReplyServerState *state
) {
    NSDate *now = [NSDate date];
    for (NSString *identifier in state.notificationChallenges.allKeys.copy) {
        MFPlatformNotificationIdentityChallenge *challenge =
            state.notificationChallenges[identifier];
        if ([challenge.expiration compare:now] != NSOrderedDescending) {
            [state.notificationChallenges removeObjectForKey:identifier];
        }
    }
}

static void MFPlatformClearPendingCommand(
    MFPlatformQuickReplyServerState *state
) {
    state.pendingRequestIdentifier = nil;
    state.pendingOpaqueHandle = nil;
    state.pendingActivationDispatched = NO;
    state.pendingActivationInvalidated = NO;
    state.pendingActivationSawNewUnread = NO;
    state.pendingExpiration = nil;
    state.pendingCompletion = nil;
    state.pendingCommandKind = nil;
    state.pendingChallengeIdentifier = nil;
    state.pendingChallengeKey = nil;
    state.pendingCandidateTokens = nil;
    state.pendingNotificationAction = nil;
    state.pendingNotificationUnread = nil;
    state.pendingPostLookupActivationTimeToLive = 0.0;
    state.pendingNotificationLookupAwaitingRevision = NO;
    state.pendingNotificationLookupRevision = 0;
}

static void MFPlatformCompletePendingCommand(
    MFPlatformQuickReplyServerState *state,
    BOOL acknowledged,
    BOOL success,
    NSString *reasonCode
) {
    NSString *requestID = state.pendingRequestIdentifier;
    MFPlatformQuickReplyActivationCompletion completion =
        state.pendingCompletion;
    MFPlatformClearPendingCommand(state);
    if (completion != nil) {
        dispatch_async(dispatch_get_main_queue(), ^{
            completion(requestID ?: @"", acknowledged, success,
                       reasonCode ?: @"rejected");
        });
    }
}

// Every accepted inventory publication revokes removed activation targets.
// Issued work keeps its slot until ACK/TTL; reappearance cannot revive it.
static void MFPlatformReconcilePendingActivationWithSnapshot(
    MFPlatformQuickReplyServerState *state
) {
    if (![state.pendingCommandKind isEqualToString:MFPlatformCommandKindActivation])
        return;
    BOOL liveDisplay = [state.latestSnapshot[@"channel"]
        isEqualToString:MFQuickReplyLiveDisplayChannelIdentifier];
    BOOL stillActionable = NO;
    for (NSDictionary *item in state.latestSnapshot[@"items"]) {
        if ([item[@"opaqueHandle"] isEqual:state.pendingOpaqueHandle] &&
            (!liveDisplay || [item[@"activationAvailable"] boolValue])) {
            stillActionable = YES;
            break;
        }
    }
    if (!stillActionable) {
        if (state.pendingActivationDispatched) {
            state.pendingActivationInvalidated = YES;
        } else {
            MFPlatformCompletePendingCommand(state, NO, NO, @"inventory-unavailable");
        }
    }
}

static void MFPlatformSupersedeUnreadForUserActivation(
    MFPlatformQuickReplyServerState *state
) {
    if ([state.pendingCommandKind isEqualToString:MFPlatformCommandKindNotificationLookup] &&
        [state.pendingNotificationAction isEqualToString:MFPlatformNotificationActionUnread]) {
        MFPlatformCompletePendingCommand(state, NO, NO, @"superseded-by-user-activation");
    }
}

static void MFPlatformExpirePending(MFPlatformQuickReplyServerState *state) {
    if (state.pendingRequestIdentifier.length == 0 ||
        [state.pendingExpiration timeIntervalSinceNow] > 0.0) {
        return;
    }
    MFPlatformCompletePendingCommand(
        state, NO, NO, @"timed-out");
}

// A not-found lookup waits for a newer inventory revision, but an unchanged
// inventory never produces one, and a client that re-handshaked right then can
// drop the command without an acknowledgement (device, 401: both ended in
// "timed-out"). While the lookup is pending, re-issue it once a second, bounded
// by its own lifetime; a client whose records have not changed answers
// not-found again at little cost.
static NSTimeInterval const MFPlatformNotificationLookupReissueInterval = 1.0;

static NSUInteger const MFPlatformNotificationLookupMaximumReissues = 8;

static void MFPlatformScheduleNotificationLookupReissue(
    MFPlatformQuickReplyServerState *state, NSString *requestIdentifier, NSUInteger attempt
) {
    if (attempt >= MFPlatformNotificationLookupMaximumReissues) return;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
        (int64_t)(MFPlatformNotificationLookupReissueInterval * NSEC_PER_SEC)),
        dispatch_get_main_queue(), ^{
        MFPlatformExpirePending(state);
        if (![state.pendingRequestIdentifier isEqualToString:requestIdentifier] ||
            ![state.pendingCommandKind isEqualToString:MFPlatformCommandKindNotificationLookup] ||
            [state.pendingExpiration timeIntervalSinceNow] <= 0.0) {
            return;
        }
        BOOL wasAwaitingRevision = state.pendingNotificationLookupAwaitingRevision;
        state.pendingNotificationLookupAwaitingRevision = NO;
        state.pendingNotificationLookupRevision =
            [state.latestSnapshot[@"revision"] unsignedLongLongValue];
        CFNotificationCenterPostNotification(
            CFNotificationCenterGetDarwinNotifyCenter(),
            MFPlatformQuickReplyCommandNotificationName,
            NULL, NULL, true);
        MFVerboseLog(@"[MeiFlow] platform-quick-reply event=notification-lookup-reissued platform=%@ attempt=%lu wasAwaitingRevision=%d remainingMs=%.0f currentGeneration=1 identityLogged=0 tokenLogged=0",
              state.platformIdentifier, (unsigned long)(attempt + 1), wasAwaitingRevision,
              [state.pendingExpiration timeIntervalSinceNow] * 1000.0);
        MFPlatformScheduleNotificationLookupReissue(state, requestIdentifier, attempt + 1);
    });
}

static BOOL MFPlatformResumeNotificationLookupAfterRevisionAdvance(
    MFPlatformQuickReplyServerState *state
) {
    MFPlatformExpirePending(state);
    if (state.pendingRequestIdentifier.length == 0 ||
        ![state.pendingCommandKind isEqualToString:
            MFPlatformCommandKindNotificationLookup] ||
        !state.pendingNotificationLookupAwaitingRevision ||
        [state.pendingExpiration timeIntervalSinceNow] <= 0.0) {
        return NO;
    }
    uint64_t currentRevision =
        [state.latestSnapshot[@"revision"] unsignedLongLongValue];
    uint64_t previousRevision =
        state.pendingNotificationLookupRevision;
    if (currentRevision <= previousRevision) {
        return NO;
    }
    NSString *requestIdentifier =
        [state.pendingRequestIdentifier copy];
    state.pendingNotificationLookupRevision = currentRevision;
    state.pendingNotificationLookupAwaitingRevision = NO;
    dispatch_async(dispatch_get_main_queue(), ^{
        if (![state.pendingRequestIdentifier
                isEqualToString:requestIdentifier] ||
            ![state.pendingCommandKind isEqualToString:
                MFPlatformCommandKindNotificationLookup] ||
            state.pendingNotificationLookupAwaitingRevision ||
            [state.pendingExpiration timeIntervalSinceNow] <= 0.0) {
            return;
        }
        CFNotificationCenterPostNotification(
            CFNotificationCenterGetDarwinNotifyCenter(),
            MFPlatformQuickReplyCommandNotificationName,
            NULL, NULL, true);
    });
    MFVerboseLog(@"[MeiFlow] platform-quick-reply event=notification-lookup-resumed platform=%@ previousRevision=%llu currentRevision=%llu requestRetained=1 currentGeneration=1 identityLogged=0 tokenLogged=0",
          state.platformIdentifier,
          (unsigned long long)previousRevision,
          (unsigned long long)currentRevision);
    return YES;
}

static BOOL MFPlatformHelloRequestIsValid(
    NSDictionary *request,
    NSDictionary<NSString *, NSString *> *configuration
) {
    NSArray<NSString *> *keys = @[
        @"protocolVersion", @"op", @"platform", @"bundleIdentifier",
        @"processName", @"processGeneration", @"clientNonce"
    ];
    uint64_t protocolVersion = 0;
    return MFPlatformDictionaryHasExactlyKeys(request, keys) &&
        MFPlatformReadInteger(request[@"protocolVersion"], &protocolVersion) &&
        protocolVersion == (uint64_t)MFPlatformQuickReplyProtocolVersion &&
        MFPlatformProtocolStringMatches(request[@"op"], @"hello", 32, 64) &&
        MFPlatformProtocolStringMatches(request[@"platform"],
                                        configuration[@"platform"], 32, 64) &&
        MFPlatformProtocolStringMatches(request[@"bundleIdentifier"],
                                        configuration[@"bundle"], 255, 512) &&
        MFPlatformProtocolStringMatches(request[@"processName"],
                                        configuration[@"process"], 128, 256) &&
        MFPlatformIsUUID(request[@"processGeneration"]) &&
        MFPlatformIsUUID(request[@"clientNonce"]);
}

static BOOL MFPlatformRequestMatchesEndpoint(
    NSDictionary *request,
    NSString *expectedBundleIdentifier,
    NSDictionary<NSString *, NSString *> *configuration
) {
    uint64_t protocolVersion = 0;
    return request != nil && configuration != nil &&
        [expectedBundleIdentifier isEqualToString:configuration[@"bundle"]] &&
        MFPlatformReadInteger(request[@"protocolVersion"], &protocolVersion) &&
        protocolVersion == (uint64_t)MFPlatformQuickReplyProtocolVersion &&
        MFPlatformProtocolStringMatches(request[@"bundleIdentifier"],
                                        expectedBundleIdentifier, 255, 512) &&
        MFPlatformProtocolStringMatches(request[@"platform"],
                                        configuration[@"platform"], 32, 64);
}

static CFDataRef MFPlatformQuickReplyServerCallback(
    __unused CFMessagePortRef local,
    SInt32 messageID,
    CFDataRef data,
    void *info
) {
    const MFPlatformQuickReplyServerEndpoint *endpoint = info;
    if (endpoint == NULL) {
        return NULL;
    }
    return [MFPlatformQuickReplyTransport
        handleSpringBoardMessageID:messageID
                               data:data
                   expectedPlatform:endpoint->platform];
}

static void MFPlatformStopSpringBoardServerEndpoint(
    CFMessagePortRef *port,
    CFRunLoopSourceRef *source
) {
    if (*source != NULL) {
        CFRunLoopRemoveSource(CFRunLoopGetMain(), *source,
                              kCFRunLoopCommonModes);
        CFRelease(*source);
        *source = NULL;
    }
    if (*port != NULL) {
        CFMessagePortInvalidate(*port);
        CFRelease(*port);
        *port = NULL;
    }
}

static BOOL MFPlatformStartSpringBoardServerEndpoint(
    const MFPlatformQuickReplyServerEndpoint *endpoint,
    CFMessagePortRef *port,
    CFRunLoopSourceRef *source
) {
    if (endpoint == NULL || port == NULL || source == NULL) {
        return NO;
    }
    CFStringRef portName =
        MFPlatformQuickReplyPortNameForPlatform(endpoint->platform);
    if (portName == NULL || *port != NULL) {
        return *port != NULL;
    }
    Boolean shouldFreeInfo = false;
    CFMessagePortContext context = {
        0, (void *)endpoint, NULL, NULL, NULL
    };
    *port = CFMessagePortCreateLocal(
        kCFAllocatorDefault, portName, MFPlatformQuickReplyServerCallback,
        &context, &shouldFreeInfo
    );
    if (*port == NULL) {
        return NO;
    }
    *source = CFMessagePortCreateRunLoopSource(kCFAllocatorDefault, *port, 0);
    if (*source == NULL) {
        MFPlatformStopSpringBoardServerEndpoint(port, source);
        return NO;
    }
    CFRunLoopAddSource(CFRunLoopGetMain(), *source, kCFRunLoopCommonModes);
    return YES;
}

@implementation MFPlatformQuickReplyTransport

+ (void)startSpringBoardServerState {
    if (MFPlatformServerStates != nil) {
        return;
    }
    MFPlatformServerStates = [NSMutableDictionary dictionary];
    for (NSString *bundleIdentifier in @[
            MFPlatformWeChatBundle, MFPlatformQQBundle,
            MFPlatformDouyinBundle
        ]) {
        NSDictionary *configuration =
            MFPlatformConfigurationForBundle(bundleIdentifier);
        MFPlatformQuickReplyServerState *state =
            [MFPlatformQuickReplyServerState new];
        state.bundleIdentifier = bundleIdentifier;
        state.platformIdentifier = configuration[@"platform"];
        state.liveDisplayState = [MFQuickReplyLiveDisplayState new];
        state.generation = @"";
        state.clientNonce = @"";
        state.serverNonce = @"";
        state.latestSnapshot = @{
            @"processGeneration": @"",
            @"revision": @0,
            @"rebindComplete": @NO,
            @"items": @[]
        };
        state.notificationChallenges = [NSMutableDictionary dictionary];
        state.liveUnreadOverridesByHandle = [NSMutableDictionary dictionary];
        state.notificationUnreadHintsByHandle = [NSMutableDictionary dictionary];
        MFPlatformServerStates[bundleIdentifier] = state;
    }
    BOOL qqStarted = MFPlatformStartSpringBoardServerEndpoint(
        &MFPlatformQuickReplyQQEndpoint,
        &MFPlatformQuickReplyQQServerPort,
        &MFPlatformQuickReplyQQServerSource
    );
    BOOL douyinStarted = MFPlatformStartSpringBoardServerEndpoint(
        &MFPlatformQuickReplyDouyinEndpoint,
        &MFPlatformQuickReplyDouyinServerPort,
        &MFPlatformQuickReplyDouyinServerSource
    );
    BOOL wechatStarted = MFPlatformStartSpringBoardServerEndpoint(
        &MFPlatformQuickReplyWeChatEndpoint,
        &MFPlatformQuickReplyWeChatServerPort,
        &MFPlatformQuickReplyWeChatServerSource
    );
    if (!wechatStarted || !qqStarted || !douyinStarted) {
        MFPlatformStopSpringBoardServerEndpoint(
            &MFPlatformQuickReplyWeChatServerPort,
            &MFPlatformQuickReplyWeChatServerSource
        );
        MFPlatformStopSpringBoardServerEndpoint(
            &MFPlatformQuickReplyQQServerPort,
            &MFPlatformQuickReplyQQServerSource
        );
        MFPlatformStopSpringBoardServerEndpoint(
            &MFPlatformQuickReplyDouyinServerPort,
            &MFPlatformQuickReplyDouyinServerSource
        );
        MFPlatformServerStates = nil;
        NSLog(@"[MeiFlow] platform-quick-reply event=server-endpoint-start-failed wechat=%d qq=%d douyin=%d",
              wechatStarted, qqStarted, douyinStarted);
    } else {
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
            MFPlatformQuickReplyServerReadyNotificationName, NULL, NULL, true);
    }
}

// One method per message (2026-11-25 audit D24). The dispatcher below keeps
// the shared endpoint check, the order of the checks and, for the three
// authenticated control messages, the session check; each body is the branch
// it used to hold, unchanged.
+ (CFDataRef)serveBlacklistPreviewRequest:(NSDictionary *)request
    state:(MFPlatformQuickReplyServerState *)state
    expectedPlatform:(MFQuickReplyPlatform)expectedPlatform {
    BOOL exactRequest = MFPlatformDictionaryHasExactlyKeys(request, @[
        @"protocolVersion", @"op", @"platform", @"bundleIdentifier",
        @"pseudonymKeyID", @"blacklistedPseudonyms"
    ]);
    NSString *keyID = request[@"pseudonymKeyID"];
    NSArray *candidateBlacklist = request[@"blacklistedPseudonyms"];
    NSMutableSet<NSData *> *blacklist = [NSMutableSet set];
    BOOL blacklistValid =
        [candidateBlacklist isKindOfClass:NSArray.class] &&
        candidateBlacklist.count <= MFQuickReplySessionCountSafetyLimit;
    if (blacklistValid) {
        for (id value in candidateBlacklist) {
            if (![value isKindOfClass:NSData.class] ||
                [(NSData *)value length] != 32 ||
                [blacklist containsObject:value]) {
                blacklistValid = NO;
                break;
            }
            [blacklist addObject:[value copy]];
        }
    }
    BOOL accepted =
        (expectedPlatform == MFQuickReplyPlatformQQ ||
         expectedPlatform == MFQuickReplyPlatformWeChat ||
         expectedPlatform == MFQuickReplyPlatformDouyin) &&
        exactRequest &&
        [request[@"op"]
            isEqualToString:MFQQBlacklistLivePreviewOperation] &&
        MFPlatformIsUUID(keyID) && blacklistValid;
    NSArray<NSDictionary<NSString *, id> *> *items = accepted ?
        MFQQBlacklistLivePreviewItemsFromSnapshot(
            state.latestSnapshot, keyID, blacklist) : @[];
    NSDictionary *response = @{
        @"protocolVersion": @(MFPlatformQuickReplyProtocolVersion),
        @"op": MFQQBlacklistLivePreviewOperation,
        @"status": accepted ? @"ok" : @"rejected",
        @"pseudonymKeyID": accepted ? keyID : @"",
        @"items": items
    };
    NSLog(@"[MeiFlow] blacklist-preview-server event=%@ platform=%@ requested=%lu returned=%lu liveRevision=%llu nicknameLogged=0 avatarBytesLogged=0 stablePseudonymLogged=0",
          accepted ? @"accepted" : @"rejected",
          state.platformIdentifier,
          (unsigned long)([candidateBlacklist isKindOfClass:NSArray.class]
              ? candidateBlacklist.count : 0),
          (unsigned long)items.count,
          (unsigned long long)
              [state.latestSnapshot[@"revision"] unsignedLongLongValue]);
    return MFPlatformRetainedReply(
        response, MFPlatformQuickReplyMaximumWireBytes);
}

+ (CFDataRef)serveHelloRequest:(NSDictionary *)request
    state:(MFPlatformQuickReplyServerState *)state
    configuration:(NSDictionary *)configuration {
    if (!MFPlatformHelloRequestIsValid(request, configuration)) {
        return NULL;
    }
    BOOL sameSession =
        MFPlatformProtocolStringMatches(request[@"processGeneration"],
                                        state.generation, 36, 36) &&
        MFPlatformProtocolStringMatches(request[@"clientNonce"],
                                        state.clientNonce, 36, 36) &&
        MFPlatformIsUUID(state.serverNonce);
    if (sameSession) {
        return MFPlatformRetainedReply(
            MFPlatformResponse(@"ok", state, @{}),
            MFPlatformQuickReplyMaximumControlBytes);
    }
    MFPlatformQuickReplyActivationCompletion superseded =
        state.pendingCompletion;
    NSString *supersededID = state.pendingRequestIdentifier;
    state.generation = [request[@"processGeneration"] copy];
    state.clientNonce = [request[@"clientNonce"] copy];
    state.serverNonce = NSUUID.UUID.UUIDString;
    MFPlatformClearPendingCommand(state);
    [state.liveUnreadOverridesByHandle removeAllObjects];
    [state.notificationUnreadHintsByHandle removeAllObjects];
    MFPlatformPruneNotificationChallenges(state);
    [state.liveDisplayState resetForProcessGeneration:state.generation];
    state.latestSnapshot = @{
        @"processGeneration": state.generation,
        @"revision": @0,
        @"rebindComplete": @NO,
        @"items": @[]
    };
    MFPlatformPostSnapshot(state);
    if (superseded != nil) {
        dispatch_async(dispatch_get_main_queue(), ^{
            superseded(supersededID ?: @"", NO, NO, @"superseded");
        });
    }
    NSLog(@"[MeiFlow] platform-quick-reply event=hello-accepted platform=%@ generationReady=1 identityLogged=0",
          state.platformIdentifier);
    return MFPlatformRetainedReply(
        MFPlatformResponse(@"ok", state, @{}),
        MFPlatformQuickReplyMaximumControlBytes);
}

+ (CFDataRef)serveLiveDisplayRequest:(NSDictionary *)request
    state:(MFPlatformQuickReplyServerState *)state
    expectedPlatform:(MFQuickReplyPlatform)expectedPlatform {
    BOOL exactRequest = MFPlatformDictionaryHasExactlyKeys(request, @[
        @"protocolVersion", @"op", @"platform", @"bundleIdentifier",
        @"processGeneration", @"clientNonce", @"serverNonce",
        @"pseudonymKeyID", @"revision", @"rebindComplete", @"items"
    ]);
    uint64_t revision = 0;
    BOOL liveDisplayPlatform =
        expectedPlatform == MFQuickReplyPlatformWeChat ||
        expectedPlatform == MFQuickReplyPlatformQQ ||
        expectedPlatform == MFQuickReplyPlatformDouyin;
    if (!liveDisplayPlatform || !exactRequest ||
        !MFPlatformAuthenticatedRequest(request, state,
                                        @"publish-live-display-v2") ||
        !MFPlatformIsUUID(request[@"pseudonymKeyID"]) ||
        !MFPlatformIsBoolean(request[@"rebindComplete"]) ||
        !MFPlatformReadInteger(request[@"revision"], &revision) ||
        revision == 0) {
        return MFPlatformRetainedReply(
            MFPlatformResponse(@"rejected", state, @{}),
            MFPlatformQuickReplyMaximumWireBytes);
    }
    NSError *liveError = nil;
    MFQuickReplyLiveDisplayPublishResult *result =
        [state.liveDisplayState applyRevision:revision
                                         items:request[@"items"]
                                pseudonymKeyID:
                                    request[@"pseudonymKeyID"]
                            inventoryAvailable:[request[@"rebindComplete"] boolValue]
                                         error:&liveError];
    if (result == nil) {
        NSLog(@"[MeiFlow] live-display-server event=rejected platform=%@ revision=%llu reason=%ld identityLogged=0 avatarBytesLogged=0",
              state.platformIdentifier,
              (unsigned long long)revision, (long)liveError.code);
        return MFPlatformRetainedReply(
            MFPlatformResponse(@"rejected", state, @{}),
            MFPlatformQuickReplyMaximumWireBytes);
    }
    state.latestSnapshot =
        MFPlatformSnapshotByApplyingLiveUnreadOverrides(
            // A replay carries no new native unread observation.
            state, result.snapshot, result.didChange);
    if (result.didChange) MFPlatformNoteUnreadEvidenceForPendingActivation(
        state, result.snapshot[@"items"]);
    if (result.didChange) MFPlatformReconcilePendingActivationWithSnapshot(state);
    if (result.didChange) {
        MFPlatformPostSnapshot(state);
    }
    BOOL notificationLookupReady =
        [request[@"rebindComplete"] boolValue] &&
        MFPlatformResumeNotificationLookupAfterRevisionAdvance(state);
    MFVerboseLog(@"[MeiFlow] live-display-server event=accepted platform=%@ revision=%llu incoming=%lu mapped=%lu available=%d clear=%d changed=%d idempotent=%d notificationLookupReady=%d storeRead=0 storeWrite=0 storeOverlay=0 identityLogged=0 avatarBytesLogged=0",
          state.platformIdentifier, (unsigned long long)revision,
          (unsigned long)[request[@"items"] count],
          (unsigned long)result.mappings.count,
          [request[@"rebindComplete"] boolValue],
          [request[@"rebindComplete"] boolValue] && [request[@"items"] count] == 0,
          result.didChange, result.idempotent, notificationLookupReady);
    return MFPlatformRetainedReply(
        MFPlatformResponse(@"ok", state,
            @{
                @"mappings": result.mappings ?: @[],
                @"notificationLookupReady":
                    @(notificationLookupReady)
            }),
        MFPlatformQuickReplyMaximumWireBytes);
}

+ (CFDataRef)serveLiveSelectionRequest:(NSDictionary *)request
    state:(MFPlatformQuickReplyServerState *)state
    expectedPlatform:(MFQuickReplyPlatform)expectedPlatform {
    BOOL exactRequest = MFPlatformDictionaryHasExactlyKeys(request, @[
        @"protocolVersion", @"op", @"platform", @"bundleIdentifier",
        @"processGeneration", @"clientNonce", @"serverNonce",
        @"selectedClientRecordID"
    ]);
    NSString *selectedRecordID = request[@"selectedClientRecordID"];
    BOOL selectedRecordValid = MFPlatformBoundedString(
        selectedRecordID, YES, 36, 36) &&
        (selectedRecordID.length == 0 || MFPlatformIsUUID(selectedRecordID));
    BOOL changed = NO;
    NSError *selectionError = nil;
    BOOL accepted = expectedPlatform == MFQuickReplyPlatformWeChat &&
        exactRequest &&
        MFPlatformAuthenticatedRequest(
            request, state, @"publish-live-selection-v1") &&
        selectedRecordValid &&
        [state.latestSnapshot[@"channel"]
            isEqualToString:MFQuickReplyLiveDisplayChannelIdentifier] &&
        [state.liveDisplayState
            applySelectedClientRecordID:selectedRecordID.length > 0 ?
                selectedRecordID : nil
            didChange:&changed
            error:&selectionError];
    if (accepted) {
        state.latestSnapshot =
            MFPlatformSnapshotByApplyingLiveUnreadOverrides(
                // Selection-only deltas cannot confirm cached unread bits.
                state, state.liveDisplayState.latestSnapshot, NO);
        if (changed) {
            MFPlatformPostSnapshot(state);
        }
    }
    MFVerboseLog(@"[MeiFlow] live-selection-server event=%@ changed=%d revision=%llu reason=%ld recordIDLogged=0 identityLogged=0 avatarBytesLogged=0",
          accepted ? @"accepted" : @"rejected", changed,
          (unsigned long long)
              [state.latestSnapshot[@"revision"] unsignedLongLongValue],
          (long)selectionError.code);
    return MFPlatformRetainedReply(
        MFPlatformResponse(accepted ? @"ok" : @"rejected", state, @{}),
        MFPlatformQuickReplyMaximumControlBytes);
}

+ (CFDataRef)serveNotificationLookupAckRequest:(NSDictionary *)request
    state:(MFPlatformQuickReplyServerState *)state {
    BOOL exactRequest = MFPlatformDictionaryHasExactlyKeys(request, @[
        @"protocolVersion", @"op", @"platform", @"bundleIdentifier",
        @"processGeneration", @"clientNonce", @"serverNonce",
        @"requestID", @"clientRecordID", @"reasonCode"
    ]);
    if (!exactRequest ||
        !MFPlatformAuthenticatedRequest(
            request, state, @"notification-lookup-ack")) {
        return MFPlatformRetainedReply(
            MFPlatformResponse(@"session-invalid", state, @{}),
            MFPlatformQuickReplyMaximumControlBytes);
    }
    MFPlatformExpirePending(state);
    NSString *requestID = request[@"requestID"];
    NSString *clientRecordID = request[@"clientRecordID"];
    NSString *reasonCode = request[@"reasonCode"];
    BOOL recordValueValid = MFPlatformBoundedString(
        clientRecordID, YES, 36, 36) &&
        (clientRecordID.length == 0 ||
         MFPlatformIsUUID(clientRecordID));
    BOOL validPending = MFPlatformIsUUID(requestID) &&
        [requestID isEqualToString:state.pendingRequestIdentifier] &&
        [state.pendingCommandKind isEqualToString:
            MFPlatformCommandKindNotificationLookup] &&
        [state.pendingExpiration timeIntervalSinceNow] > 0.0;
    BOOL positive = clientRecordID.length > 0;
    BOOL resultShapeValid = recordValueValid &&
        MFPlatformNotificationLookupReasonValid(reasonCode) &&
        ((positive && [reasonCode isEqualToString:@"matched"]) ||
         (!positive && ![reasonCode isEqualToString:@"matched"]));
    if (!validPending || !resultShapeValid) {
        return MFPlatformRetainedReply(
            MFPlatformResponse(@"rejected", state, @{}),
            MFPlatformQuickReplyMaximumControlBytes);
    }
    if (!positive) {
        // "not-ready": the App is between inventory publications and
        // answers from an empty record set. Like "not-found", the answer
        // can change with the next revision, so wait for it.
        if ([reasonCode isEqualToString:@"not-found"] ||
            [reasonCode isEqualToString:@"not-ready"]) {
            uint64_t issuedRevision =
                state.pendingNotificationLookupRevision;
            state.pendingNotificationLookupAwaitingRevision = YES;
            BOOL resumedImmediately =
                MFPlatformResumeNotificationLookupAfterRevisionAdvance(
                    state);
            MFVerboseLog(@"[MeiFlow] platform-quick-reply event=notification-lookup-deferred platform=%@ reason=%@ issuedRevision=%llu currentRevision=%llu waitingForNewerRevision=%d resumedImmediately=%d requestRetained=1 currentGeneration=1 identityLogged=0 tokenLogged=0",
                  state.platformIdentifier, reasonCode,
                  (unsigned long long)
                      issuedRevision,
                  (unsigned long long)
                      [state.latestSnapshot[@"revision"]
                          unsignedLongLongValue],
                  state.pendingNotificationLookupAwaitingRevision,
                  resumedImmediately);
            return MFPlatformRetainedReply(
                MFPlatformResponse(@"ok", state, @{
                    @"notificationLookupReady":
                        @(resumedImmediately)
                }),
                MFPlatformQuickReplyMaximumControlBytes);
        }
        NSLog(@"[MeiFlow] platform-quick-reply event=notification-lookup-ack platform=%@ matched=0 reason=%@ currentGeneration=1 identityLogged=0 tokenLogged=0",
              state.platformIdentifier, reasonCode);
        MFPlatformCompletePendingCommand(
            state, YES, NO, reasonCode);
        return MFPlatformRetainedReply(
            MFPlatformResponse(@"ok", state, @{}),
            MFPlatformQuickReplyMaximumControlBytes);
    }

    NSString *handle = [state.liveDisplayState
        currentOpaqueHandleForClientRecordID:clientRecordID];
    NSDictionary<NSString *, id> *matchedItem = nil;
    for (NSDictionary<NSString *, id> *item in
            state.latestSnapshot[@"items"]) {
        if ([item[@"opaqueHandle"] isEqualToString:handle]) {
            matchedItem = item;
            break;
        }
    }
    if (handle.length == 0 || matchedItem == nil) {
        // The App matched a record SpringBoard has not received yet (its
        // publication is still in flight); wait for that revision instead
        // of failing a conversation the App already identified.
        uint64_t issuedRevision = state.pendingNotificationLookupRevision;
        state.pendingNotificationLookupAwaitingRevision = YES;
        BOOL resumedImmediately =
            MFPlatformResumeNotificationLookupAfterRevisionAdvance(state);
        MFVerboseLog(@"[MeiFlow] platform-quick-reply event=notification-lookup-deferred platform=%@ reason=record-not-published issuedRevision=%llu currentRevision=%llu waitingForNewerRevision=%d resumedImmediately=%d requestRetained=1 currentGeneration=1 identityLogged=0 tokenLogged=0",
              state.platformIdentifier,
              (unsigned long long)issuedRevision,
              (unsigned long long)
                  [state.latestSnapshot[@"revision"] unsignedLongLongValue],
              state.pendingNotificationLookupAwaitingRevision,
              resumedImmediately);
        return MFPlatformRetainedReply(
            MFPlatformResponse(@"ok", state, @{
                @"notificationLookupReady": @(resumedImmediately)
            }),
            MFPlatformQuickReplyMaximumControlBytes);
    }

    NSString *action = state.pendingNotificationAction;
    if ([action isEqualToString:MFPlatformNotificationActionUnread]) {
        BOOL unread = state.pendingNotificationUnread.boolValue;
        // The conversation that is open in the window is being read; the
        // App reports whatever stays unread once the user leaves it.
        if (unread && [matchedItem[@"selected"] boolValue]) {
            MFVerboseLog(@"[MeiFlow] platform-quick-reply-unread event=notification-mark-skipped platform=%@ reason=conversation-open snapshotRepublished=0 channel=live-v2 identityLogged=0 contentCaptured=0",
                  state.platformIdentifier);
            MFPlatformCompletePendingCommand(state, YES, YES, @"completed");
            return MFPlatformRetainedReply(
                MFPlatformResponse(@"ok", state, @{}),
                MFPlatformQuickReplyMaximumControlBytes);
        }
        // Only a mark made over "no unread" (or one still waiting) is the
        // notification's own; unread the App already reported is the App's.
        BOOL provisional = unread &&
            (![matchedItem[@"hasUnread"] boolValue] ||
             state.notificationUnreadHintsByHandle[handle] != nil);
        BOOL applied = MFPlatformApplyUnreadChanges(state, @[@{
            @"opaqueHandle": handle,
            @"hasUnread": @(unread)
        }]);
        if (applied && provisional) {
            MFPlatformArmNotificationUnreadHint(state, handle);
        }
        MFPlatformCompletePendingCommand(
            state, YES, applied, applied ? @"completed" : @"unread-failed");
        return MFPlatformRetainedReply(
            MFPlatformResponse(@"ok", state, @{}),
            MFPlatformQuickReplyMaximumControlBytes);
    }

    if (![action isEqualToString:MFPlatformNotificationActionActivate] ||
        ![matchedItem[@"activationAvailable"] boolValue]) {
        MFPlatformCompletePendingCommand(
            state, YES, NO, @"activation-unavailable");
        return MFPlatformRetainedReply(
            MFPlatformResponse(@"ok", state, @{}),
            MFPlatformQuickReplyMaximumControlBytes);
    }
    // Identity lookup proves which conversation was requested. A cached
    // selected flag is display state, not evidence that this request has
    // reached a currently visible native conversation. Always let the App
    // confirm through its normal activation/settle acknowledgement.
    state.pendingCommandKind = MFPlatformCommandKindActivation;
    state.pendingOpaqueHandle = handle;
    state.pendingActivationDispatched = NO;
    state.pendingActivationInvalidated = NO;
    state.pendingActivationSawNewUnread = NO;
    state.pendingChallengeIdentifier = nil;
    state.pendingChallengeKey = nil;
    state.pendingCandidateTokens = nil;
    state.pendingNotificationAction = nil;
    state.pendingNotificationUnread = nil;
    NSTimeInterval activationTimeToLive =
        state.pendingPostLookupActivationTimeToLive;
    state.pendingPostLookupActivationTimeToLive = 0.0;
    state.pendingNotificationLookupAwaitingRevision = NO;
    state.pendingNotificationLookupRevision = 0;
    state.pendingExpiration = [NSDate dateWithTimeIntervalSinceNow:
        activationTimeToLive];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
        (int64_t)(activationTimeToLive * NSEC_PER_SEC)),
        dispatch_get_main_queue(), ^{
            MFPlatformExpirePending(state);
        });
    CFNotificationCenterPostNotification(
        CFNotificationCenterGetDarwinNotifyCenter(),
        MFPlatformQuickReplyCommandNotificationName,
        NULL, NULL, true);
    NSLog(@"[MeiFlow] platform-quick-reply event=notification-lookup-ack platform=%@ matched=1 currentGeneration=1 activationQueued=1 identityLogged=0 recordIDLogged=0 opaqueHandleLogged=0 tokenLogged=0",
          state.platformIdentifier);
    return MFPlatformRetainedReply(
        MFPlatformResponse(@"ok", state,
            @{@"nextCommand": MFPlatformCommandKindActivation}),
        MFPlatformQuickReplyMaximumControlBytes);
}

+ (CFDataRef)serveUnreadUpdateRequest:(NSDictionary *)request
    state:(MFPlatformQuickReplyServerState *)state {
    NSArray<NSDictionary<NSString *, id> *> *changes =
        MFPlatformNormalizeUnreadChanges(request[@"changes"]);
    BOOL accepted = changes != nil &&
        MFPlatformApplyUnreadChanges(state, changes);
    return MFPlatformRetainedReply(
        MFPlatformResponse(accepted ? @"ok" : @"rejected", state, @{}),
        MFPlatformQuickReplyMaximumControlBytes);
}

+ (CFDataRef)serveFetchRequest:(NSDictionary *)request
    state:(MFPlatformQuickReplyServerState *)state {
    (void)request;
    BOOL hasCommand = state.pendingRequestIdentifier.length > 0 &&
        [state.pendingExpiration timeIntervalSinceNow] > 0.0;
    NSDictionary *extra = @{@"hasCommand": @NO};
    if (hasCommand && [state.pendingCommandKind isEqualToString:
            MFPlatformCommandKindNotificationLookup] &&
        !state.pendingNotificationLookupAwaitingRevision) {
        extra = @{
            @"hasCommand": @YES,
            @"commandKind": MFPlatformCommandKindNotificationLookup,
            @"requestID": state.pendingRequestIdentifier,
            @"challengeKey": state.pendingChallengeKey ?: [NSData data],
            @"candidateTokens": state.pendingCandidateTokens ?: @[],
            @"expiresAt": state.pendingExpiration
        };
    } else if (hasCommand && !state.pendingActivationInvalidated &&
        [state.pendingCommandKind isEqualToString:MFPlatformCommandKindActivation]) {
        state.pendingActivationDispatched = YES;
        extra = @{
            @"hasCommand": @YES,
            @"commandKind": MFPlatformCommandKindActivation,
            @"requestID": state.pendingRequestIdentifier,
            @"opaqueHandle": state.pendingOpaqueHandle ?: @"",
            @"expiresAt": state.pendingExpiration
        };
    }
    return MFPlatformRetainedReply(
        MFPlatformResponse(@"ok", state, extra),
        MFPlatformQuickReplyMaximumControlBytes);
}

+ (CFDataRef)serveActivationAckRequest:(NSDictionary *)request
    state:(MFPlatformQuickReplyServerState *)state {
    NSString *requestID = request[@"requestID"];
    BOOL success = [request[@"success"] boolValue];
    NSString *reasonCode = request[@"reasonCode"];
    BOOL validAck = MFPlatformIsUUID(requestID) &&
        MFPlatformIsBoolean(request[@"success"]) &&
        MFPlatformBoundedString(reasonCode, NO, 64, 128) &&
        [requestID isEqualToString:state.pendingRequestIdentifier] &&
        [state.pendingCommandKind isEqualToString:
            MFPlatformCommandKindActivation] &&
        [state.pendingExpiration timeIntervalSinceNow] > 0.0;
    if (!validAck) {
        return MFPlatformRetainedReply(
            MFPlatformResponse(@"rejected", state, @{}),
            MFPlatformQuickReplyMaximumControlBytes);
    }
    if (state.pendingActivationInvalidated) {
        success = NO;
        reasonCode = @"inventory-unavailable";
    }
    NSString *completedHandle = state.pendingOpaqueHandle;
    BOOL newerUnreadPreserved = success && state.pendingActivationSawNewUnread;
    BOOL selectedUnreadCleared = !success ||
        (!newerUnreadPreserved && MFPlatformApplyUnreadChanges(state, @[@{
            @"opaqueHandle": completedHandle ?: @"",
            @"hasUnread": @NO
        }]));
    NSLog(@"[MeiFlow] platform-quick-reply event=activation-ack platform=%@ success=%d selectedUnreadCleared=%d newerUnreadPreserved=%d identityLogged=0 contentCaptured=0",
          state.platformIdentifier, success, selectedUnreadCleared, newerUnreadPreserved);
    MFPlatformCompletePendingCommand(
        state, YES, success, reasonCode);
    return MFPlatformRetainedReply(
        MFPlatformResponse(@"ok", state, @{}),
        MFPlatformQuickReplyMaximumControlBytes);
}

+ (CFDataRef)handleSpringBoardMessageID:(SInt32)messageID
                                     data:(CFDataRef)data
                         expectedPlatform:(MFQuickReplyPlatform)expectedPlatform {
    if (messageID < MFPlatformQuickReplyHelloMessageID ||
        messageID > MFPlatformQuickReplyNotificationLookupAckMessageID) {
        return NULL;
    }
    CFAbsoluteTime receivedAt = CFAbsoluteTimeGetCurrent();
    [self startSpringBoardServerState];
    CFIndex limit = messageID == MFPlatformQuickReplyLiveDisplayMessageID ?
        MFPlatformQuickReplyMaximumWireBytes :
        MFPlatformQuickReplyMaximumControlBytes;
    NSDictionary *request = MFPlatformDecode(data, limit);
    NSString *expectedBundleIdentifier =
        MFQuickReplyPlatformBundleIdentifier(expectedPlatform);
    NSDictionary *configuration =
        MFPlatformConfigurationForBundle(expectedBundleIdentifier);
    MFPlatformQuickReplyServerState *state =
        MFPlatformServerStates[expectedBundleIdentifier];
    if (state == nil || !MFPlatformRequestMatchesEndpoint(
            request, expectedBundleIdentifier, configuration)) {
        return NULL;
    }

    if (messageID == MFPlatformQuickReplyBlacklistPreviewMessageID) {
        return [self serveBlacklistPreviewRequest:request state:state expectedPlatform:expectedPlatform];
    }
    if (messageID == MFPlatformQuickReplyHelloMessageID) {
        return [self serveHelloRequest:request state:state configuration:configuration];
    }
    if (messageID == MFPlatformQuickReplyLiveDisplayMessageID) {
        CFDataRef reply = [self serveLiveDisplayRequest:request state:state expectedPlatform:expectedPlatform];
        // 2026-11-25 audit B39, step 0: what one full publication costs
        // SpringBoard's main thread, decode included. Sizes only; verbose only.
        MFVerboseLog(@"[MeiFlow] live-display-server event=served platform=%@ wireBytes=%ld items=%lu elapsedMs=%.1f identityLogged=0 avatarBytesLogged=0",
              state.platformIdentifier,
              (long)(data != NULL ? CFDataGetLength(data) : 0),
              (unsigned long)([request[@"items"] isKindOfClass:NSArray.class] ? [request[@"items"] count] : 0),
              (CFAbsoluteTimeGetCurrent() - receivedAt) * 1000.0);
        return reply;
    }
    if (messageID == MFPlatformQuickReplyLiveSelectionMessageID) {
        return [self serveLiveSelectionRequest:request state:state expectedPlatform:expectedPlatform];
    }
    if (messageID ==
            MFPlatformQuickReplyNotificationLookupAckMessageID) {
        return [self serveNotificationLookupAckRequest:request state:state];
    }

    NSString *operation = messageID == MFPlatformQuickReplyFetchMessageID ?
        @"fetch" : (messageID == MFPlatformQuickReplyAckMessageID ? @"ack" :
            (messageID == MFPlatformQuickReplyUnreadMessageID ?
                @"unread-update" : nil));
    if (operation == nil) {
        return NULL;
    }
    if (!MFPlatformAuthenticatedRequest(request, state, operation)) {
        return MFPlatformRetainedReply(
            MFPlatformResponse(@"session-invalid", state, @{}),
            MFPlatformQuickReplyMaximumControlBytes);
    }

    if (messageID == MFPlatformQuickReplyUnreadMessageID) {
        return [self serveUnreadUpdateRequest:request state:state];
    }

    MFPlatformExpirePending(state);
    if (messageID == MFPlatformQuickReplyFetchMessageID) {
        return [self serveFetchRequest:request state:state];
    }
    return [self serveActivationAckRequest:request state:state];
}

+ (NSDictionary<NSString *, id> *)
        latestSpringBoardSnapshotForBundleIdentifier:
        (NSString *)bundleIdentifier {
    [self startSpringBoardServerState];
    return [MFPlatformServerStates[bundleIdentifier].latestSnapshot copy];
}

+ (BOOL)hasLiveClientGenerationForBundleIdentifier:(NSString *)bundleIdentifier {
    if (!NSThread.isMainThread) return NO;
    [self startSpringBoardServerState];
    MFPlatformQuickReplyServerState *state = MFPlatformServerStates[bundleIdentifier];
    return state != nil && MFPlatformIsUUID(state.generation);
}

+ (NSString *)registerNotificationIdentityChallengeForBundleIdentifier:
        (NSString *)bundleIdentifier
                                            challengeKey:(NSData *)challengeKey
                                         candidateTokens:
        (NSArray<NSData *> *)candidateTokens
                                              timeToLive:
        (NSTimeInterval)timeToLive {
    if (!NSThread.isMainThread) {
        __block NSString *identifier = nil;
        dispatch_sync(dispatch_get_main_queue(), ^{
            identifier = [self
                registerNotificationIdentityChallengeForBundleIdentifier:
                    bundleIdentifier
                challengeKey:challengeKey
                candidateTokens:candidateTokens
                timeToLive:timeToLive];
        });
        return identifier;
    }
    BOOL liveIdentityPlatform =
        [bundleIdentifier isEqualToString:MFPlatformQQBundle] ||
        [bundleIdentifier isEqualToString:MFPlatformWeChatBundle] ||
        [bundleIdentifier isEqualToString:MFPlatformDouyinBundle];
    if (!liveIdentityPlatform ||
        !MFPlatformNotificationChallengeValuesValid(
            challengeKey, candidateTokens) ||
        !isfinite(timeToLive) ||
        timeToLive < MFPlatformQuickReplyMinimumTTL ||
        timeToLive > MFPlatformQuickReplyMaximumChallengeTTL) {
        return nil;
    }
    [self startSpringBoardServerState];
    MFPlatformQuickReplyServerState *state =
        MFPlatformServerStates[bundleIdentifier];
    MFPlatformPruneNotificationChallenges(state);
    if (state == nil || state.notificationChallenges.count >=
            MFPlatformQuickReplyMaximumPreparedChallenges) {
        return nil;
    }
    NSString *identifier = NSUUID.UUID.UUIDString;
    MFPlatformNotificationIdentityChallenge *challenge =
        [MFPlatformNotificationIdentityChallenge new];
    challenge.key = [challengeKey copy];
    challenge.tokens = [[NSArray alloc] initWithArray:candidateTokens
                                            copyItems:YES];
    challenge.expiration = [NSDate dateWithTimeIntervalSinceNow:timeToLive];
    state.notificationChallenges[identifier] = challenge;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
        (int64_t)(timeToLive * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MFPlatformPruneNotificationChallenges(state);
    });
    MFVerboseLog(@"[MeiFlow] platform-quick-reply event=notification-challenge-registered platform=%@ tokens=%lu ttlMs=%ld identityLogged=0 tokenLogged=0",
          state.platformIdentifier,
          (unsigned long)candidateTokens.count,
          (long)llround(timeToLive * 1000.0));
    return identifier;
}

+ (BOOL)notificationIdentityChallengeExists:
        (NSString *)challengeIdentifier
                                  bundleIdentifier:
        (NSString *)bundleIdentifier {
    if (!NSThread.isMainThread) {
        __block BOOL exists = NO;
        dispatch_sync(dispatch_get_main_queue(), ^{
            exists = [self
                notificationIdentityChallengeExists:challengeIdentifier
                bundleIdentifier:bundleIdentifier];
        });
        return exists;
    }
    if (!MFPlatformIsUUID(challengeIdentifier)) {
        return NO;
    }
    [self startSpringBoardServerState];
    MFPlatformQuickReplyServerState *state =
        MFPlatformServerStates[bundleIdentifier];
    MFPlatformPruneNotificationChallenges(state);
    return state.notificationChallenges[challengeIdentifier] != nil;
}

+ (BOOL)discardNotificationIdentityChallenge:(NSString *)challengeIdentifier
    bundleIdentifier:(NSString *)bundleIdentifier {
    if (!NSThread.isMainThread) {
        __block BOOL removed = NO;
        dispatch_sync(dispatch_get_main_queue(), ^{
            removed = [self discardNotificationIdentityChallenge:challengeIdentifier
                bundleIdentifier:bundleIdentifier];
        });
        return removed;
    }
    if (!MFPlatformIsUUID(challengeIdentifier)) return NO;
    MFPlatformQuickReplyServerState *state = MFPlatformServerStates[bundleIdentifier];
    BOOL exists = state.notificationChallenges[challengeIdentifier] != nil;
    [state.notificationChallenges removeObjectForKey:challengeIdentifier];
    return exists;
}

+ (BOOL)notificationIdentityChallengeCanBeEnqueued:(NSString *)challengeIdentifier
                                bundleIdentifier:(NSString *)bundleIdentifier {
    if (!NSThread.isMainThread) {
        __block BOOL usable = NO;
        dispatch_sync(dispatch_get_main_queue(), ^{
            usable = [self notificationIdentityChallengeCanBeEnqueued:challengeIdentifier
                                                    bundleIdentifier:bundleIdentifier];
        });
        return usable;
    }
    if (![self notificationIdentityChallengeExists:challengeIdentifier
                                  bundleIdentifier:bundleIdentifier]) return NO;
    MFPlatformNotificationIdentityChallenge *challenge =
        MFPlatformServerStates[bundleIdentifier].notificationChallenges[challengeIdentifier];
    return [challenge.expiration timeIntervalSinceNow] >= MFPlatformQuickReplyMinimumTTL;
}

+ (NSString *)enqueueNotificationChallengeForBundleIdentifier:
        (NSString *)bundleIdentifier
                                             challengeIdentifier:
        (NSString *)challengeIdentifier
                                                           action:
        (NSString *)action
                                                        hasUnread:(BOOL)hasUnread
                                                       timeToLive:
        (NSTimeInterval)timeToLive
                                                        completion:
        (MFPlatformQuickReplyActivationCompletion)completion {
    if (!NSThread.isMainThread ||
        !MFPlatformIsUUID(challengeIdentifier) || completion == nil ||
        !isfinite(timeToLive) ||
        timeToLive < MFPlatformQuickReplyMinimumTTL ||
        timeToLive > MFPlatformQuickReplyMaximumTTL ||
        (![action isEqualToString:MFPlatformNotificationActionActivate] &&
         ![action isEqualToString:MFPlatformNotificationActionUnread])) {
        return nil;
    }
    [self startSpringBoardServerState];
    MFPlatformQuickReplyServerState *state =
        MFPlatformServerStates[bundleIdentifier];
    MFPlatformExpirePending(state);
    MFPlatformPruneNotificationChallenges(state);
    MFPlatformNotificationIdentityChallenge *challenge =
        state.notificationChallenges[challengeIdentifier];
    BOOL snapshotReady = MFPlatformStateUsesLiveDisplay(state) &&
        MFPlatformIsUUID(state.generation) &&
        [state.latestSnapshot[@"rebindComplete"] boolValue] &&
        [state.latestSnapshot[@"revision"] unsignedLongLongValue] > 0;
    if (state == nil || !snapshotReady || challenge == nil) {
        return nil;
    }
    NSDate *commandExpiration =
        [NSDate dateWithTimeIntervalSinceNow:timeToLive];
    if ([challenge.expiration compare:commandExpiration] == NSOrderedAscending) {
        commandExpiration = challenge.expiration;
    }
    if ([commandExpiration timeIntervalSinceNow] <
            MFPlatformQuickReplyMinimumTTL) {
        [state.notificationChallenges removeObjectForKey:challengeIdentifier];
        return nil;
    }

    // Only a fully admissible user action can displace accepted unread work.
    if ([action isEqualToString:MFPlatformNotificationActionActivate]) {
        MFPlatformSupersedeUnreadForUserActivation(state);
    }
    if (state.pendingRequestIdentifier.length > 0) return nil;
    NSString *requestID = NSUUID.UUID.UUIDString;
    state.pendingRequestIdentifier = requestID;
    state.pendingCommandKind = MFPlatformCommandKindNotificationLookup;
    state.pendingChallengeIdentifier = challengeIdentifier;
    state.pendingChallengeKey = challenge.key;
    state.pendingCandidateTokens = challenge.tokens;
    state.pendingNotificationAction = action;
    state.pendingNotificationUnread =
        [action isEqualToString:MFPlatformNotificationActionUnread] ?
            @(hasUnread) : nil;
    state.pendingPostLookupActivationTimeToLive =
        [action isEqualToString:MFPlatformNotificationActionActivate] ?
            timeToLive : 0.0;
    state.pendingNotificationLookupAwaitingRevision = NO;
    state.pendingNotificationLookupRevision =
        [state.latestSnapshot[@"revision"] unsignedLongLongValue];
    state.pendingExpiration = commandExpiration;
    state.pendingCompletion = [completion copy];
    [state.notificationChallenges removeObjectForKey:challengeIdentifier];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
        (int64_t)([commandExpiration timeIntervalSinceNow] * NSEC_PER_SEC)),
        dispatch_get_main_queue(), ^{
            MFPlatformExpirePending(state);
        });
    CFNotificationCenterPostNotification(
        CFNotificationCenterGetDarwinNotifyCenter(),
        MFPlatformQuickReplyCommandNotificationName,
        NULL, NULL, true);
    MFPlatformScheduleNotificationLookupReissue(state, requestID, 0);
    MFVerboseLog(@"[MeiFlow] platform-quick-reply event=notification-lookup-enqueued platform=%@ action=%@ tokens=%lu currentGeneration=1 identityLogged=0 tokenLogged=0",
          state.platformIdentifier, action,
          (unsigned long)challenge.tokens.count);
    return requestID;
}

+ (NSString *)enqueueNotificationActivationForBundleIdentifier:
        (NSString *)bundleIdentifier
                                             challengeIdentifier:
        (NSString *)challengeIdentifier
                                                       timeToLive:
        (NSTimeInterval)timeToLive
                                                        completion:
        (MFPlatformQuickReplyActivationCompletion)completion {
    return [self enqueueNotificationChallengeForBundleIdentifier:
        bundleIdentifier
        challengeIdentifier:challengeIdentifier
        action:MFPlatformNotificationActionActivate
        hasUnread:NO
        timeToLive:timeToLive
        completion:completion];
}

+ (NSString *)enqueueNotificationUnreadForBundleIdentifier:
        (NSString *)bundleIdentifier
                                         challengeIdentifier:
        (NSString *)challengeIdentifier
                                                    hasUnread:(BOOL)hasUnread
                                                   timeToLive:
        (NSTimeInterval)timeToLive
                                                    completion:
        (MFPlatformQuickReplyActivationCompletion)completion {
    return [self enqueueNotificationChallengeForBundleIdentifier:
        bundleIdentifier
        challengeIdentifier:challengeIdentifier
        action:MFPlatformNotificationActionUnread
        hasUnread:hasUnread
        timeToLive:timeToLive
        completion:completion];
}

+ (BOOL)cancelPendingRequestForBundleIdentifier:(NSString *)bundleIdentifier
                            requestIdentifier:(NSString *)requestIdentifier {
    if (!NSThread.isMainThread || !MFPlatformIsUUID(requestIdentifier)) {
        return NO;
    }
    MFPlatformQuickReplyServerState *state = MFPlatformServerStates[bundleIdentifier];
    if (state == nil) {
        return NO;
    }
    MFPlatformExpirePending(state);
    if (![state.pendingRequestIdentifier isEqualToString:requestIdentifier] ||
        ([state.pendingCommandKind isEqualToString:MFPlatformCommandKindActivation] &&
            state.pendingActivationDispatched)) {
        return NO;
    }
    BOOL cancellable = [state.pendingCommandKind isEqualToString:
        MFPlatformCommandKindNotificationLookup] ||
        [state.pendingCommandKind isEqualToString:MFPlatformCommandKindActivation];
    if (!cancellable) {
        return NO;
    }
    MFPlatformCompletePendingCommand(state, NO, NO, @"superseded-before-dispatch");
    return YES;
}

+ (NSString *)enqueueActivationForBundleIdentifier:
        (NSString *)bundleIdentifier
                                           opaqueHandle:
        (NSString *)opaqueHandle
                                             timeToLive:
        (NSTimeInterval)timeToLive
                                              completion:
        (MFPlatformQuickReplyActivationCompletion)completion {
    if (!NSThread.isMainThread || !MFPlatformIsUUID(opaqueHandle) ||
        !isfinite(timeToLive) ||
        timeToLive < MFPlatformQuickReplyMinimumTTL ||
        timeToLive > MFPlatformQuickReplyMaximumTTL || completion == nil) {
        return nil;
    }
    [self startSpringBoardServerState];
    MFPlatformQuickReplyServerState *state =
        MFPlatformServerStates[bundleIdentifier];
    MFPlatformExpirePending(state);
    if (state == nil || !MFPlatformIsUUID(state.generation)) {
        return nil;
    }
    BOOL found = NO;
    BOOL activationAvailable = YES;
    BOOL liveDisplay = [state.latestSnapshot[@"channel"]
        isEqualToString:MFQuickReplyLiveDisplayChannelIdentifier];
    for (NSDictionary *item in state.latestSnapshot[@"items"]) {
        if ([item[@"opaqueHandle"] isEqualToString:opaqueHandle]) {
            found = YES;
            if (liveDisplay) {
                activationAvailable =
                    MFPlatformIsBoolean(item[@"activationAvailable"]) &&
                    [item[@"activationAvailable"] boolValue];
            }
            break;
        }
    }
    // A cached display selection cannot decide whether a new native intent is
    // already satisfied. Dock duplicate-click filtering remains at its UI entry.
    if (!found || !activationAvailable) {
        return nil;
    }
    MFPlatformSupersedeUnreadForUserActivation(state);
    if (state.pendingRequestIdentifier.length > 0) return nil;
    NSString *requestID = NSUUID.UUID.UUIDString;
    state.pendingRequestIdentifier = requestID;
    state.pendingCommandKind = MFPlatformCommandKindActivation;
    state.pendingOpaqueHandle = opaqueHandle;
    state.pendingActivationDispatched = NO;
    state.pendingActivationInvalidated = NO;
    state.pendingActivationSawNewUnread = NO;
    state.pendingExpiration = [NSDate dateWithTimeIntervalSinceNow:timeToLive];
    state.pendingCompletion = [completion copy];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
        (int64_t)(timeToLive * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        MFPlatformExpirePending(state);
    });
    CFNotificationCenterPostNotification(
        CFNotificationCenterGetDarwinNotifyCenter(),
        MFPlatformQuickReplyCommandNotificationName,
        NULL, NULL, true);
    MFVerboseLog(@"[MeiFlow] platform-quick-reply event=activation-enqueued platform=%@ ttlMs=%ld identityLogged=0",
          state.platformIdentifier, (long)llround(timeToLive * 1000.0));
    return requestID;
}

@end
