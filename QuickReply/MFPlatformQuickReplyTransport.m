#import "MFPlatformQuickReplyTransport.h"
#import "../Runtime/MFConstants.h"

#import "MFQuickReplyLimits.h"
#import "MFQuickReplyPlatform.h"
#import "MFQuickReplyLiveDisplayState.h"
#import "MFQQBlacklistLivePreview.h"
#import "MFQuickReplySpringBoardStore.h"
#import "../Runtime/MFSandboxProfile.h"

#import <CoreFoundation/CoreFoundation.h>
#include <math.h>

NSNotificationName const MFPlatformQuickReplySnapshotDidChangeNotification =
    @"com.xcode.meiflow.platform-quick-reply.snapshot.changed";
NSNotificationName const MFPlatformQuickReplyClientConnectionDidChangeNotification =
    @"com.xcode.meiflow.platform-quick-reply.client.connection-changed";
NSString * const MFPlatformQuickReplySnapshotUserInfoKey = @"snapshot";
NSString * const MFPlatformQuickReplyBundleIdentifierUserInfoKey =
    @"bundleIdentifier";
static CFStringRef const MFPlatformQuickReplyQQPortName =
    CFSTR(MF_PORT_QUICK_REPLY_QQ);
static CFStringRef const MFPlatformQuickReplyDouyinPortName =
    CFSTR(MF_PORT_QUICK_REPLY_DOUYIN);
static CFStringRef const MFPlatformQuickReplyWeChatPortName =
    CFSTR(MF_PORT_QUICK_REPLY_WECHAT);
static CFStringRef const MFPlatformQuickReplyCommandNotificationName =
    CFSTR("com.xcode.meiflow.platformquickreply.command");
static CFStringRef const MFPlatformQuickReplyServerReadyNotificationName =
    CFSTR("com.xcode.meiflow.platformquickreply.server-ready");
static SInt32 const MFPlatformQuickReplyHelloMessageID = 100;
static SInt32 const MFPlatformQuickReplyPublishMessageID = 101;
static SInt32 const MFPlatformQuickReplyFetchMessageID = 102;
static SInt32 const MFPlatformQuickReplyAckMessageID = 103;
static SInt32 const MFPlatformQuickReplyUnreadMessageID = 104;
static SInt32 const MFPlatformQuickReplyLiveDisplayMessageID = 105;
static SInt32 const MFPlatformQuickReplyBlacklistPreviewMessageID = 106;
static SInt32 const MFPlatformQuickReplyLiveSelectionMessageID = 107;
static SInt32 const MFPlatformQuickReplyNotificationLookupAckMessageID = 108;
static NSInteger const MFPlatformQuickReplyProtocolVersion = 1;
static CFIndex const MFPlatformQuickReplyMaximumControlBytes = 32 * 1024;
static CFIndex const MFPlatformQuickReplyMaximumWireBytes = 18 * 1024 * 1024;
static NSTimeInterval const MFPlatformQuickReplyMinimumTTL = 0.50;
static NSTimeInterval const MFPlatformQuickReplyMaximumTTL = 8.0;
static NSTimeInterval const MFPlatformQuickReplyMaximumChallengeTTL = 45.0;
static NSUInteger const MFPlatformQuickReplyMaximumClientAttempts = 4;
static NSUInteger const MFPlatformQuickReplyMaximumNotificationTokens = 24;
static NSUInteger const MFPlatformQuickReplyMaximumPreparedChallenges = 8;

static NSString * const MFPlatformCommandKindActivation = @"activation";
static NSString * const MFPlatformCommandKindNotificationLookup =
    @"notification-lookup";
static NSString * const MFPlatformNotificationActionActivate = @"activate";
static NSString * const MFPlatformNotificationActionUnread = @"mark-unread";

static NSString * const MFPlatformQQBundle = MF_NS(MF_BUNDLE_ID_QQ);
static NSString * const MFPlatformWeChatBundle = MF_NS(MF_BUNDLE_ID_WECHAT);
static NSString * const MFPlatformDouyinBundle =
    MF_NS(MF_BUNDLE_ID_DOUYIN);
static NSString * const MFPlatformQuickReplyQQProfileName =
    MF_NS(MF_SANDBOX_PROFILE_QUICK_REPLY_QQ);
static NSString * const MFPlatformQuickReplyDouyinProfileName =
    MF_NS(MF_SANDBOX_PROFILE_QUICK_REPLY_DOUYIN);
static NSString * const MFPlatformQuickReplyWeChatProfileName =
    MF_NS(MF_SANDBOX_PROFILE_QUICK_REPLY_WECHAT);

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
@property (nonatomic, strong, nullable) MFQuickReplySpringBoardStore *store;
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
@property (nonatomic, assign) uint64_t legacyPublicationRevision;
@property (nonatomic, copy) NSArray *legacyPublicationRecords;
@property (nonatomic, copy) NSArray *legacyPublicationMappings;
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
@end

@implementation MFPlatformQuickReplyServerState
@end

@interface MFPlatformQuickReplyTransport ()
+ (CFDataRef)handleSpringBoardMessageID:(SInt32)messageID
                                     data:(CFDataRef)data
                         expectedPlatform:(MFQuickReplyPlatform)expectedPlatform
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

static BOOL MFPlatformClientStarted;
static NSString *MFPlatformClientBundleIdentifier;
static NSString *MFPlatformClientIdentifier;
static NSString *MFPlatformClientGeneration;
static NSString *MFPlatformClientNonce;
static NSString *MFPlatformClientServerNonce;
static uint64_t MFPlatformClientLegacyPublicationRevision;
static NSString *MFPlatformClientLastEstablishedServerNonce;
static BOOL MFPlatformClientRevalidationInFlight;
static dispatch_queue_t MFPlatformClientQueue;
static MFPlatformQuickReplyClientCommandHandler
    MFPlatformClientCommandHandlerBlock;
static MFPlatformQuickReplyClientNotificationIdentityHandler
    MFPlatformClientNotificationIdentityHandlerBlock;
static NSString *MFPlatformClientActiveRequestIdentifier;
// Client-queue-owned wakeup, not a second native command queue.
static BOOL MFPlatformClientFetchDeferred;
static NSString *MFPlatformClientLastCompletedActivationIdentifier;
static NSString *MFPlatformClientLastCompletedActivationHandle;
static NSDictionary *MFPlatformClientLastCompletedActivationAcknowledgement;
static BOOL MFPlatformClientProfileApplied;
static BOOL MFPlatformClientProfileApplying;
static CFStringRef MFPlatformClientPortName;
static NSString *MFPlatformClientProfileName;

static void MFPlatformPostSnapshot(MFPlatformQuickReplyServerState *state);
static void MFPlatformClientPrepareHandshakeAttempt(NSUInteger attempt);
static void MFPlatformClientPublishRecordsAttempt(
    NSArray<NSDictionary<NSString *, id> *> *records,
    MFPlatformQuickReplyPublishCompletion completion,
    uint64_t publicationRevision,
    NSUInteger attempt,
    BOOL authoritativeEmpty
);
static void MFPlatformClientPublishLiveDisplayAttempt(
    NSArray<NSDictionary<NSString *, id> *> *items,
    NSString *pseudonymKeyID,
    uint64_t revision,
    BOOL inventoryAvailable,
    MFPlatformQuickReplyLiveDisplayCompletion completion,
    NSUInteger attempt
);
static NSDictionary *MFPlatformClientAuthenticatedRequest(
    NSString *operation,
    NSDictionary *extra
);

static BOOL MFPlatformIsUUID(id value) {
    return [value isKindOfClass:NSString.class] &&
        [(NSString *)value length] == 36 &&
        [[NSUUID alloc] initWithUUIDString:value] != nil;
}

static BOOL MFPlatformIsBoolean(id value) {
    return value != nil &&
        CFGetTypeID((__bridge CFTypeRef)value) == CFBooleanGetTypeID();
}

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

static BOOL MFPlatformBoundedString(id value,
                                    BOOL allowEmpty,
                                    NSUInteger maximumCharacters,
                                    NSUInteger maximumBytes) {
    if (![value isKindOfClass:NSString.class]) {
        return NO;
    }
    NSString *string = value;
    return (allowEmpty || string.length > 0) &&
        string.length <= maximumCharacters &&
        [string lengthOfBytesUsingEncoding:NSUTF8StringEncoding] <=
            maximumBytes &&
        [string rangeOfCharacterFromSet:
            NSCharacterSet.controlCharacterSet].location == NSNotFound;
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

BOOL MFPlatformQuickReplyNotificationThreadMatchesIdentity(
    NSString *threadIdentifier,
    NSString *storedIdentity,
    NSString *bundleIdentifier
) {
    if (!MFPlatformBoundedString(threadIdentifier, NO, 512, 1024) ||
        !MFPlatformBoundedString(storedIdentity, NO, 256, 512)) {
        return NO;
    }
    NSArray<NSString *> *parts = [storedIdentity
        componentsSeparatedByString:@"|"];
    BOOL qq = [bundleIdentifier isEqualToString:MFPlatformQQBundle] &&
        parts.count == 4 && [parts[0] isEqualToString:@"qq"];
    BOOL douyin = [bundleIdentifier isEqualToString:MFPlatformDouyinBundle] &&
        parts.count == 3 && [parts[0] isEqualToString:@"douyin"];
    if (!qq && !douyin) {
        return NO;
    }
    if ([threadIdentifier isEqualToString:storedIdentity]) {
        return YES;
    }
    // 77 established stable thread lengths and ruled out equality with the
    // aggregate business IDs. Match only the canonical compact ID observed on
    // the exact page: QQ peerUin (9/10 chars) inside a 19-char thread, or
    // Douyin conversationShortID (19 chars) inside a 22-char thread.
    NSString *canonicalComponent = qq ? parts[3] : parts[2];
    BOOL threadShape = qq ? threadIdentifier.length == 19 :
        threadIdentifier.length == 22;
    BOOL componentShape = qq ?
        (canonicalComponent.length == 9 ||
         canonicalComponent.length == 10) :
        canonicalComponent.length == 19;
    return threadShape && componentShape &&
        [threadIdentifier containsString:canonicalComponent];
}

BOOL MFPlatformQuickReplyNotificationCandidateMatchesStoredIdentity(
    NSString *candidate,
    NSString *storedIdentity,
    NSString *bundleIdentifier
) {
    if (!MFPlatformBoundedString(candidate, NO, 512, 1024) ||
        !MFPlatformBoundedString(storedIdentity, NO, 256, 512)) {
        return NO;
    }
    if ([bundleIdentifier isEqualToString:MFPlatformDouyinBundle]) {
        return MFPlatformQuickReplyNotificationThreadMatchesIdentity(
            candidate, storedIdentity, bundleIdentifier);
    }
    if (![bundleIdentifier isEqualToString:MFPlatformQQBundle]) {
        return NO;
    }
    NSArray<NSString *> *parts = [storedIdentity
        componentsSeparatedByString:@"|"];
    return parts.count == 4 && [parts[0] isEqualToString:@"qq"] &&
        ([candidate isEqualToString:parts[2]] ||
         [candidate isEqualToString:parts[3]]);
}

static NSDictionary<NSString *, NSString *> *MFPlatformConfigurationForBundle(
    NSString *bundleIdentifier
) {
    MFQuickReplyPlatform platform =
        MFQuickReplyPlatformFromBundleIdentifier(bundleIdentifier);
    if (platform == MFQuickReplyPlatformUnknown) {
        return nil;
    }
    return @{
        @"bundle": MFQuickReplyPlatformBundleIdentifier(platform),
        @"platform": MFQuickReplyPlatformIdentifier(platform),
        @"process": MFQuickReplyPlatformProcessName(platform)
    };
}

static NSDictionary<NSString *, NSString *> *
MFPlatformConfigurationForCurrentProcess(void) {
    NSString *bundleIdentifier = NSBundle.mainBundle.bundleIdentifier ?: @"";
    MFQuickReplyPlatform platform =
        MFQuickReplyPlatformFromBundleIdentifier(bundleIdentifier);
    if (!MFQuickReplyCurrentProcessMatchesPlatform(platform)) {
        return nil;
    }
    return MFPlatformConfigurationForBundle(bundleIdentifier);
}

static CFStringRef MFPlatformQuickReplyPortNameForPlatform(
    MFQuickReplyPlatform platform
) {
    switch (platform) {
        case MFQuickReplyPlatformWeChat:
            return MFPlatformQuickReplyWeChatPortName;
        case MFQuickReplyPlatformQQ:
            return MFPlatformQuickReplyQQPortName;
        case MFQuickReplyPlatformDouyin:
            return MFPlatformQuickReplyDouyinPortName;
        case MFQuickReplyPlatformUnknown:
            return NULL;
    }
    return NULL;
}

static NSString *MFPlatformQuickReplyProfileNameForPlatform(
    MFQuickReplyPlatform platform
) {
    switch (platform) {
        case MFQuickReplyPlatformWeChat:
            return MFPlatformQuickReplyWeChatProfileName;
        case MFQuickReplyPlatformQQ:
            return MFPlatformQuickReplyQQProfileName;
        case MFQuickReplyPlatformDouyin:
            return MFPlatformQuickReplyDouyinProfileName;
        case MFQuickReplyPlatformUnknown:
            return nil;
    }
    return nil;
}

static BOOL MFPlatformDictionaryHasExactlyKeys(NSDictionary *dictionary,
                                                NSArray<NSString *> *keys) {
    if (![dictionary isKindOfClass:NSDictionary.class] ||
        dictionary.count != keys.count) {
        return NO;
    }
    for (NSString *key in keys) {
        if (dictionary[key] == nil) {
            return NO;
        }
    }
    return YES;
}

static NSArray<NSDictionary<NSString *, id> *> *MFPlatformNormalizeRecords(
    id candidate,
    NSString **reasonOut
) {
    if (reasonOut != NULL) {
        *reasonOut = @"unknown";
    }
    if (![candidate isKindOfClass:NSArray.class] ||
        [(NSArray *)candidate count] == 0 ||
        [(NSArray *)candidate count] > MFQuickReplySessionCountSafetyLimit) {
        if (reasonOut != NULL) {
            *reasonOut = @"record-count";
        }
        return nil;
    }
    NSMutableArray *records = [NSMutableArray array];
    NSMutableSet *recordIDs = [NSMutableSet set];
    NSMutableSet *identities = [NSMutableSet set];
    NSUInteger selectedCount = 0;
    NSUInteger totalAvatarBytes = 0;
    for (id object in (NSArray *)candidate) {
        NSDictionary *record = [object isKindOfClass:NSDictionary.class] ?
            object : nil;
        if (!MFPlatformDictionaryHasExactlyKeys(record, @[
                @"clientRecordID", @"identity", @"nickname",
                @"avatarData", @"activationCount", @"selected",
                @"hasUnread", @"avatarIsPlaceholder"
            ])) {
            if (reasonOut != NULL) {
                *reasonOut = @"record-shape";
            }
            return nil;
        }
        NSString *recordID = record[@"clientRecordID"];
        NSString *identity = record[@"identity"];
        NSString *nickname = record[@"nickname"];
        NSData *avatarData = record[@"avatarData"];
        uint64_t activationCount = 0;
        NSString *normalizationReason = nil;
        if (!MFPlatformIsUUID(recordID)) {
            normalizationReason = @"record-id";
        } else if (!MFPlatformBoundedString(identity, NO, 256, 512)) {
            normalizationReason = @"identity";
        } else if (!MFPlatformBoundedString(nickname, YES, 256, 1024)) {
            normalizationReason = @"nickname";
        } else if (![avatarData isKindOfClass:NSData.class] ||
                   avatarData.length == 0 ||
                   avatarData.length > MFQuickReplyAvatarByteLimit) {
            normalizationReason = @"avatar";
        } else if (avatarData.length >
                   MFQuickReplyAggregateAvatarByteLimit - totalAvatarBytes) {
            normalizationReason = @"avatar-aggregate";
        } else if (!MFPlatformReadInteger(record[@"activationCount"],
                                          &activationCount)) {
            normalizationReason = @"activation-count";
        } else if (!MFPlatformIsBoolean(record[@"selected"]) ||
                   !MFPlatformIsBoolean(record[@"hasUnread"]) ||
                   !MFPlatformIsBoolean(record[@"avatarIsPlaceholder"])) {
            normalizationReason = @"boolean";
        } else if ([recordIDs containsObject:recordID]) {
            normalizationReason = @"duplicate-record-id";
        } else if ([identities containsObject:identity]) {
            normalizationReason = @"duplicate-identity";
        }
        if (normalizationReason != nil) {
            if (reasonOut != NULL) {
                *reasonOut = normalizationReason;
            }
            return nil;
        }
        totalAvatarBytes += avatarData.length;
        selectedCount += [record[@"selected"] boolValue] ? 1 : 0;
        if (selectedCount > 1) {
            if (reasonOut != NULL) {
                *reasonOut = @"multiple-selected";
            }
            return nil;
        }
        [recordIDs addObject:recordID];
        [identities addObject:identity];
        [records addObject:@{
            @"clientRecordID": [recordID copy],
            @"identity": [identity copy],
            @"nickname": [nickname copy],
            @"avatarData": [avatarData copy],
            @"activationCount": @(activationCount),
            @"selected": @([record[@"selected"] boolValue]),
            @"hasUnread": @([record[@"hasUnread"] boolValue]),
            @"avatarIsPlaceholder":
                @([record[@"avatarIsPlaceholder"] boolValue])
        }];
    }
    if (reasonOut != NULL) {
        *reasonOut = @"accepted";
    }
    return [records copy];
}

static NSArray<NSDictionary<NSString *, id> *> *
MFPlatformNormalizeUnreadChanges(id candidate) {
    if (![candidate isKindOfClass:NSArray.class] ||
        [(NSArray *)candidate count] == 0 ||
        [(NSArray *)candidate count] > MFQuickReplySessionCountSafetyLimit) {
        return nil;
    }
    NSMutableArray *changes = [NSMutableArray array];
    NSMutableSet<NSString *> *handles = [NSMutableSet set];
    for (id object in (NSArray *)candidate) {
        NSDictionary *change = [object isKindOfClass:NSDictionary.class] ?
            object : nil;
        NSString *handle = change[@"opaqueHandle"];
        id unread = change[@"hasUnread"];
        if (!MFPlatformDictionaryHasExactlyKeys(change, @[
                @"opaqueHandle", @"hasUnread"
            ]) || !MFPlatformIsUUID(handle) ||
            !MFPlatformIsBoolean(unread) ||
            [handles containsObject:handle]) {
            return nil;
        }
        [handles addObject:handle];
        [changes addObject:@{
            @"opaqueHandle": [handle copy],
            @"hasUnread": @([unread boolValue])
        }];
    }
    return [changes copy];
}

static BOOL MFPlatformNotificationChallengeValuesValid(
    NSData *challengeKey,
    NSArray<NSData *> *candidateTokens
) {
    if (![challengeKey isKindOfClass:NSData.class] ||
        challengeKey.length != 32 ||
        ![candidateTokens isKindOfClass:NSArray.class] ||
        candidateTokens.count == 0 ||
        candidateTokens.count > MFPlatformQuickReplyMaximumNotificationTokens) {
        return NO;
    }
    NSMutableSet<NSData *> *seen = [NSMutableSet set];
    for (id value in candidateTokens) {
        if (![value isKindOfClass:NSData.class] ||
            [(NSData *)value length] != 32 ||
            [seen containsObject:value]) {
            return NO;
        }
        [seen addObject:[value copy]];
    }
    return YES;
}

static BOOL MFPlatformNotificationLookupReasonValid(id value) {
    if (![value isKindOfClass:NSString.class]) {
        return NO;
    }
    static NSSet<NSString *> *reasons;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        reasons = [NSSet setWithArray:@[
            @"matched", @"not-found", @"ambiguous", @"not-ready",
            @"invalid-challenge", @"invalid-records"
        ]];
    });
    return [reasons containsObject:value];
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

static MFQuickReplySpringBoardStore *MFPlatformLegacyStoreForState(
    MFPlatformQuickReplyServerState *state
) {
    if (state == nil) {
        return nil;
    }
    if (state.store == nil) {
        state.store = [MFQuickReplySpringBoardStore
            storeForPlatformBundleIdentifier:state.bundleIdentifier];
    }
    return state.store;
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

static BOOL MFPlatformApplyUnreadChanges(
    MFPlatformQuickReplyServerState *state,
    NSArray<NSDictionary<NSString *, id> *> *changes
) {
    if (state == nil || changes.count == 0) {
        return NO;
    }
    if (MFPlatformStateUsesLiveDisplay(state)) {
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
        MFPlatformNoteUnreadEvidenceForPendingActivation(state, changes);
        if (!changed) {
            NSLog(@"[MeiFlow] platform-quick-reply-unread event=no-change platform=%@ requested=%lu snapshotRepublished=0 channel=live-v2 identityLogged=0 contentCaptured=0",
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
        NSLog(@"[MeiFlow] platform-quick-reply-unread event=accepted platform=%@ requested=%lu revision=%llu snapshotRepublished=1 channel=live-v2 identityLogged=0 contentCaptured=0",
              state.platformIdentifier,
              (unsigned long)changes.count,
              (unsigned long long)
                  [state.latestSnapshot[@"revision"] unsignedLongLongValue]);
        return YES;
    }
    MFQuickReplySpringBoardStore *store =
        MFPlatformLegacyStoreForState(state);
    if (store == nil) {
        return NO;
    }
    NSMutableDictionary<NSString *, NSNumber *> *states =
        [NSMutableDictionary dictionaryWithCapacity:changes.count];
    for (NSDictionary<NSString *, id> *change in changes) {
        NSString *handle = change[@"opaqueHandle"];
        MFQuickReplySpringBoardRecord *record =
            [store recordForOpaqueHandle:handle];
        if (record == nil) {
            return NO;
        }
        if (record.hasUnread != [change[@"hasUnread"] boolValue]) {
            states[handle] = change[@"hasUnread"];
        }
    }
    if (states.count == 0) {
        MFPlatformNoteUnreadEvidenceForPendingActivation(state, changes);
        NSLog(@"[MeiFlow] platform-quick-reply-unread event=no-change platform=%@ requested=%lu snapshotRepublished=0 identityLogged=0 contentCaptured=0",
              state.platformIdentifier,
              (unsigned long)changes.count);
        return YES;
    }
    NSError *error = nil;
    if (![store setUnreadStatesByOpaqueHandle:states error:&error]) {
        NSLog(@"[MeiFlow] platform-quick-reply-unread event=store-rejected platform=%@ requested=%lu reason=%ld identityLogged=0 contentCaptured=0",
              state.platformIdentifier,
              (unsigned long)changes.count,
              (long)error.code);
        return NO;
    }
    MFPlatformNoteUnreadEvidenceForPendingActivation(state, changes);
    NSArray *previousItems = state.latestSnapshot[@"items"];
    NSMutableArray *items = [NSMutableArray arrayWithCapacity:
        previousItems.count];
    for (NSDictionary *item in previousItems) {
        NSMutableDictionary *updated = [item mutableCopy];
        NSNumber *unread = states[item[@"opaqueHandle"]];
        if (unread != nil) {
            updated[@"hasUnread"] = unread;
        }
        [items addObject:updated];
    }
    uint64_t revision =
        [state.latestSnapshot[@"revision"] unsignedLongLongValue] + 1;
    state.latestSnapshot = @{
        @"processGeneration": state.generation ?: @"",
        @"revision": @(revision),
        @"rebindComplete": state.latestSnapshot[@"rebindComplete"] ?: @NO,
        @"persistedInventoryComplete":
            state.latestSnapshot[@"persistedInventoryComplete"] ?: @NO,
        @"items": items
    };
    MFPlatformPostSnapshot(state);
    NSLog(@"[MeiFlow] platform-quick-reply-unread event=accepted platform=%@ requested=%lu revision=%llu snapshotRepublished=1 identityLogged=0 contentCaptured=0",
          state.platformIdentifier,
          (unsigned long)changes.count,
          (unsigned long long)revision);
    return YES;
}

static NSData *MFPlatformEncode(id propertyList, CFIndex limit) {
    NSData *data = [NSPropertyListSerialization
        dataWithPropertyList:propertyList
                      format:NSPropertyListBinaryFormat_v1_0
                     options:0
                       error:NULL];
    return data.length > 0 && data.length <= (NSUInteger)limit ? data : nil;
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
        NSLog(@"[MeiFlow] platform-quick-reply event=notification-lookup-reissued platform=%@ attempt=%lu wasAwaitingRevision=%d remainingMs=%.0f currentGeneration=1 identityLogged=0 tokenLogged=0",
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
    NSLog(@"[MeiFlow] platform-quick-reply event=notification-lookup-resumed platform=%@ previousRevision=%llu currentRevision=%llu requestRetained=1 currentGeneration=1 identityLogged=0 tokenLogged=0",
          state.platformIdentifier,
          (unsigned long long)previousRevision,
          (unsigned long long)currentRevision);
    return YES;
}

static BOOL MFPlatformEnsureClientProfile(void) {
    BOOL shouldApply = NO;
    NSString *profileName = nil;
    @synchronized (MFPlatformQuickReplyTransport.class) {
        if (MFPlatformClientProfileApplied) {
            return YES;
        }
        if (MFPlatformClientProfileApplying) {
            return NO;
        }
        if (MFPlatformConfigurationForCurrentProcess() == nil ||
            MFPlatformClientProfileName.length == 0 ||
            MFPlatformClientPortName == NULL) {
            return NO;
        }
        MFPlatformClientProfileApplying = YES;
        profileName = MFPlatformClientProfileName;
        shouldApply = YES;
    }
    if (!shouldApply) {
        return NO;
    }

    // Shared RootHide-aware loader (Runtime/MFSandboxProfile.h); it resolves
    // the device-proven `libSandy_applyProfile` export. 78 looked up the
    // nonexistent `SandyApplyProfile`, so neither QQ nor Douyin could send hello.
    MFSandboxProfileAttempt attempt;
    BOOL success = MFSandboxApplyProfile(profileName.UTF8String, &attempt);
    @synchronized (MFPlatformQuickReplyTransport.class) {
        if (success) {
            MFPlatformClientProfileApplied = YES;
        }
        MFPlatformClientProfileApplying = NO;
    }
    NSLog(@"[MeiFlow] platform-quick-reply event=libsandy-profile platform=%@ result=%d loaded=%d symbolPresent=%d",
          MFPlatformClientIdentifier ?: @"", attempt.result,
          attempt.libraryLoaded, attempt.symbolPresent);
    return success;
}

static NSDictionary *MFPlatformClientSend(SInt32 messageID,
                                           NSDictionary *request,
                                           CFIndex requestLimit,
                                           CFIndex responseLimit) {
    NSData *data = MFPlatformEncode(request, requestLimit);
    if (data.length == 0 || !MFPlatformEnsureClientProfile()) {
        return nil;
    }
    CFStringRef portName = MFPlatformClientPortName;
    if (portName == NULL) {
        return nil;
    }
    CFMessagePortRef remote = CFMessagePortCreateRemote(
        kCFAllocatorDefault, portName);
    if (remote == NULL) {
        return nil;
    }
    CFDataRef replyData = NULL;
    CFTimeInterval sendTimeout = requestLimit >
        MFPlatformQuickReplyMaximumControlBytes ? 2.0 : 0.50;
    CFTimeInterval receiveTimeout = responseLimit >
        MFPlatformQuickReplyMaximumControlBytes ? 2.0 : 0.50;
    SInt32 status = CFMessagePortSendRequest(
        remote, messageID, (__bridge CFDataRef)data,
        sendTimeout, receiveTimeout, kCFRunLoopDefaultMode, &replyData);
    CFRelease(remote);
    if (status != kCFMessagePortSuccess || replyData == NULL ||
        CFDataGetLength(replyData) <= 0 ||
        CFDataGetLength(replyData) > responseLimit) {
        if (replyData != NULL) {
            CFRelease(replyData);
        }
        return nil;
    }
    NSData *reply = CFBridgingRelease(replyData);
    id decoded = [NSPropertyListSerialization
        propertyListWithData:reply
                     options:NSPropertyListImmutable
                      format:NULL
                       error:NULL];
    return [decoded isKindOfClass:NSDictionary.class] ? decoded : nil;
}

static BOOL MFPlatformClientHandshake(void) {
    @synchronized (MFPlatformQuickReplyTransport.class) {
        if (!MFPlatformClientRevalidationInFlight &&
            MFPlatformIsUUID(MFPlatformClientServerNonce)) {
            return YES;
        }
    }
    NSDictionary *configuration = MFPlatformConfigurationForCurrentProcess();
    if (configuration == nil) {
        return NO;
    }
    NSDictionary *request = @{
        @"protocolVersion": @(MFPlatformQuickReplyProtocolVersion),
        @"op": @"hello",
        @"platform": configuration[@"platform"],
        @"bundleIdentifier": configuration[@"bundle"],
        @"processName": configuration[@"process"],
        @"processGeneration": MFPlatformClientGeneration ?: @"",
        @"clientNonce": MFPlatformClientNonce ?: @""
    };
    NSDictionary *reply = MFPlatformClientSend(
        MFPlatformQuickReplyHelloMessageID, request,
        MFPlatformQuickReplyMaximumControlBytes,
        MFPlatformQuickReplyMaximumControlBytes);
    NSString *serverNonce = reply[@"serverNonce"];
    BOOL valid = [reply[@"status"] isEqualToString:@"ok"] &&
        [reply[@"platform"] isEqualToString:configuration[@"platform"]] &&
        [reply[@"processGeneration"]
            isEqualToString:MFPlatformClientGeneration] &&
        [reply[@"clientNonce"] isEqualToString:MFPlatformClientNonce] &&
        MFPlatformIsUUID(serverNonce);
    if (valid) {
        // First successful connection also wakes producers whose startup sends
        // may already have exhausted their retry budget while the server was down.
        BOOL initial = MFPlatformClientLastEstablishedServerNonce.length == 0;
        BOOL changed = ![MFPlatformClientLastEstablishedServerNonce isEqualToString:serverNonce];
        @synchronized (MFPlatformQuickReplyTransport.class) {
            MFPlatformClientServerNonce = [serverNonce copy];
            MFPlatformClientLastEstablishedServerNonce = [serverNonce copy];
        }
        if (changed) dispatch_async(dispatch_get_main_queue(), ^{
            [NSNotificationCenter.defaultCenter postNotificationName:
                MFPlatformQuickReplyClientConnectionDidChangeNotification object:nil
                userInfo:@{@"initialConnection": @(initial)}];
        });
    }
    return valid;
}

static NSTimeInterval MFPlatformClientRetryDelay(NSUInteger attempt) {
    switch (attempt) {
        case 0: return 0.15;
        case 1: return 0.35;
        case 2: return 0.70;
        default: return 1.20;
    }
}

static void MFPlatformClientFetchCommand(void);

static void MFPlatformClientPrepareHandshakeAttempt(NSUInteger attempt) {
    if (MFPlatformClientHandshake()) {
        MFPlatformClientRevalidationInFlight = NO;
        NSLog(@"[MeiFlow] platform-quick-reply event=handshake-ready platform=%@ attempt=%lu",
              MFPlatformClientIdentifier ?: @"", (unsigned long)attempt);
        return;
    }
    if (attempt + 1 >= MFPlatformQuickReplyMaximumClientAttempts) {
        MFPlatformClientRevalidationInFlight = NO;
        NSLog(@"[MeiFlow] platform-quick-reply event=handshake-failed platform=%@ attempts=%lu failClosed=1",
              MFPlatformClientIdentifier ?: @"",
              (unsigned long)(attempt + 1));
        return;
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
        (int64_t)(MFPlatformClientRetryDelay(attempt) * NSEC_PER_SEC)),
        MFPlatformClientQueue, ^{
        MFPlatformClientPrepareHandshakeAttempt(attempt + 1);
    });
}

static void MFPlatformClientPublishLiveDisplayAttempt(
    NSArray<NSDictionary<NSString *, id> *> *items,
    NSString *pseudonymKeyID,
    uint64_t revision,
    BOOL inventoryAvailable,
    MFPlatformQuickReplyLiveDisplayCompletion completion,
    NSUInteger attempt
) {
    BOOL accepted = NO;
    BOOL notificationLookupReady = NO;
    NSArray<NSDictionary<NSString *, NSString *> *> *acceptedMappings = @[];
    NSString *reason = @"transport-exhausted";
    if (MFPlatformClientHandshake()) {
        NSDictionary *reply = MFPlatformClientSend(
            MFPlatformQuickReplyLiveDisplayMessageID,
            MFPlatformClientAuthenticatedRequest(@"publish-live-display-v2", @{
                @"pseudonymKeyID": pseudonymKeyID,
                @"revision": @(revision),
                @"rebindComplete": @(inventoryAvailable),
                @"items": items
            }),
            MFPlatformQuickReplyMaximumWireBytes,
            MFPlatformQuickReplyMaximumWireBytes);
        NSArray *mappings = reply[@"mappings"];
        BOOL validMappings = [mappings isKindOfClass:NSArray.class] &&
            mappings.count == items.count;
        if (validMappings) {
            NSMutableSet<NSString *> *recordIDs = [NSMutableSet set];
            NSMutableSet<NSString *> *handles = [NSMutableSet set];
            for (id value in mappings) {
                NSDictionary *mapping =
                    [value isKindOfClass:NSDictionary.class] ? value : nil;
                NSString *recordID = mapping[@"clientRecordID"];
                NSString *handle = mapping[@"opaqueHandle"];
                if (!MFPlatformDictionaryHasExactlyKeys(mapping, @[
                        @"clientRecordID", @"opaqueHandle"
                    ]) || !MFPlatformIsUUID(recordID) ||
                    !MFPlatformIsUUID(handle) ||
                    [recordIDs containsObject:recordID] ||
                    [handles containsObject:handle]) {
                    validMappings = NO;
                    break;
                }
                [recordIDs addObject:recordID];
                [handles addObject:handle];
            }
        }
        if ([reply[@"status"] isEqualToString:@"ok"] && validMappings) {
            accepted = YES;
            acceptedMappings = mappings;
            notificationLookupReady =
                MFPlatformIsBoolean(reply[@"notificationLookupReady"]) &&
                [reply[@"notificationLookupReady"] boolValue];
            reason = @"accepted";
        } else if ([reply[@"status"] isEqualToString:@"session-invalid"]) {
            reason = @"session-invalid";
            @synchronized (MFPlatformQuickReplyTransport.class) {
                MFPlatformClientServerNonce = nil;
            }
        } else if (reply != nil) {
            reason = @"rejected";
        }
    }
    if (accepted || attempt + 1 >= MFPlatformQuickReplyMaximumClientAttempts) {
        // Install the producer's accepted mappings before any resumed lookup
        // handler enters the main queue. Darwin fetches queued during this
        // serial client attempt also run after this completion is enqueued.
        dispatch_async(dispatch_get_main_queue(), ^{
            completion(accepted, acceptedMappings, reason);
        });
        if (accepted && notificationLookupReady) {
            MFPlatformClientFetchCommand();
        }
        return;
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
        (int64_t)(MFPlatformClientRetryDelay(attempt) * NSEC_PER_SEC)),
        MFPlatformClientQueue, ^{
        MFPlatformClientPublishLiveDisplayAttempt(
            items, pseudonymKeyID, revision, inventoryAvailable, completion, attempt + 1);
    });
}

static void MFPlatformClientPublishRecordsAttempt(
    NSArray<NSDictionary<NSString *, id> *> *records,
    MFPlatformQuickReplyPublishCompletion completion,
    uint64_t publicationRevision,
    NSUInteger attempt,
    BOOL authoritativeEmpty
) {
    NSArray *acceptedMappings = nil;
    if (MFPlatformClientHandshake()) {
        NSDictionary *reply = MFPlatformClientSend(
            MFPlatformQuickReplyPublishMessageID,
            MFPlatformClientAuthenticatedRequest(@"publish", @{
                @"records": records,
                @"publicationRevision": @(publicationRevision),
                @"authoritativeEmpty": @(authoritativeEmpty)
            }),
            MFPlatformQuickReplyMaximumWireBytes,
            MFPlatformQuickReplyMaximumWireBytes);
        NSArray *mappings = reply[@"mappings"];
        if ([reply[@"status"] isEqualToString:@"ok"] &&
            [mappings isKindOfClass:NSArray.class] &&
            mappings.count == records.count) {
            acceptedMappings = mappings;
        } else if ([reply[@"status"]
                isEqualToString:@"session-invalid"]) {
            @synchronized (MFPlatformQuickReplyTransport.class) {
                MFPlatformClientServerNonce = nil;
            }
        }
    }
    if (acceptedMappings != nil) {
        dispatch_async(dispatch_get_main_queue(), ^{
            completion(acceptedMappings);
        });
        return;
    }
    if (attempt + 1 >= MFPlatformQuickReplyMaximumClientAttempts) {
        dispatch_async(dispatch_get_main_queue(), ^{
            completion(@[]);
        });
        return;
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
        (int64_t)(MFPlatformClientRetryDelay(attempt) * NSEC_PER_SEC)),
        MFPlatformClientQueue, ^{
        MFPlatformClientPublishRecordsAttempt(records, completion,
            publicationRevision, attempt + 1, authoritativeEmpty);
    });
}

static NSDictionary *MFPlatformClientAuthenticatedRequest(NSString *op,
                                                           NSDictionary *extra) {
    NSMutableDictionary *request = [@{
        @"protocolVersion": @(MFPlatformQuickReplyProtocolVersion),
        @"op": op,
        @"platform": MFPlatformClientIdentifier ?: @"",
        @"bundleIdentifier": MFPlatformClientBundleIdentifier ?: @"",
        @"processGeneration": MFPlatformClientGeneration ?: @"",
        @"clientNonce": MFPlatformClientNonce ?: @"",
        @"serverNonce": MFPlatformClientServerNonce ?: @""
    } mutableCopy];
    [request addEntriesFromDictionary:extra ?: @{}];
    return request;
}

static void MFPlatformClientFinishCommand(NSString *requestID,
                                          BOOL explicitNextCommandReady) {
    if (![MFPlatformClientActiveRequestIdentifier isEqualToString:requestID]) {
        return;
    }
    MFPlatformClientActiveRequestIdentifier = nil;
    BOOL shouldFetch = explicitNextCommandReady || MFPlatformClientFetchDeferred;
    MFPlatformClientFetchDeferred = NO;
    if (shouldFetch) {
        MFPlatformClientFetchCommand();
    }
}

static BOOL MFPlatformClientCommandCanExecute(NSString *serverNonce, NSDate *expiresAt) {
    @synchronized (MFPlatformQuickReplyTransport.class) {
        return [serverNonce isEqualToString:MFPlatformClientServerNonce] &&
            [expiresAt timeIntervalSinceNow] > 0.0;
    }
}

// The native handler runs once. Only its sealed acknowledgement is retried,
// on the serial client queue, within the server-issued command lifetime.
static void MFPlatformClientSendCommandAcknowledgement(
    SInt32 messageID, NSDictionary *request, NSDate *expiresAt,
    NSUInteger attempt, void (^completion)(NSDictionary *reply)
) {
    if (![MFPlatformClientActiveRequestIdentifier isEqualToString:request[@"requestID"]]) return;
    if (!MFPlatformClientCommandCanExecute(request[@"serverNonce"], expiresAt)) {
        completion(nil);
        return;
    }
    NSDictionary *reply = MFPlatformClientSend(messageID, request,
        MFPlatformQuickReplyMaximumControlBytes, MFPlatformQuickReplyMaximumControlBytes);
    if (reply == nil && attempt + 1 < 3 && [expiresAt timeIntervalSinceNow] > 0.10) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.10 * NSEC_PER_SEC)),
            MFPlatformClientQueue, ^{
                MFPlatformClientSendCommandAcknowledgement(messageID, request, expiresAt,
                    attempt + 1, completion);
            });
        return;
    }
    // A concrete rejection is authoritative; transport uncertainty alone retries.
    completion(reply);
}

static void MFPlatformClientFetchCommand(void) {
    static NSString *lookupRecoveryProbedIdentifier;
    // Fetch marks an activation as dispatched on the server. Do not claim it
    // until this serial client can actually hand it to the native handler.
    if (MFPlatformClientActiveRequestIdentifier.length > 0) {
        MFPlatformClientFetchDeferred = YES;
        return;
    }
    if (!MFPlatformClientHandshake()) {
        return;
    }
    NSString *commandServerNonce = [MFPlatformClientServerNonce copy];
    NSDictionary *reply = MFPlatformClientSend(
        MFPlatformQuickReplyFetchMessageID,
        MFPlatformClientAuthenticatedRequest(@"fetch", @{}),
        MFPlatformQuickReplyMaximumControlBytes,
        MFPlatformQuickReplyMaximumControlBytes);
    if ([reply[@"status"] isEqualToString:@"session-invalid"]) {
        [MFPlatformQuickReplyTransport revalidateClientConnection:nil];
        return;
    }
    if (![reply[@"status"] isEqualToString:@"ok"] ||
        ![reply[@"hasCommand"] boolValue]) {
        return;
    }
    NSString *requestID = reply[@"requestID"];
    NSString *commandKind = reply[@"commandKind"];
    NSDate *expiresAt = reply[@"expiresAt"];
    if (!MFPlatformIsUUID(requestID) ||
        ![expiresAt isKindOfClass:NSDate.class] ||
        [expiresAt timeIntervalSinceNow] <= 0.0) {
        return;
    }

    if ([commandKind isEqualToString:MFPlatformCommandKindActivation] &&
        [requestID isEqualToString:MFPlatformClientLastCompletedActivationIdentifier]) {
        // A still-valid server redelivery asks for the result, never another
        // native invocation. The cached payload retains its original auth tuple.
        if ([MFPlatformClientLastCompletedActivationHandle isEqual:reply[@"opaqueHandle"]] &&
            MFPlatformClientLastCompletedActivationAcknowledgement != nil) {
            MFPlatformClientActiveRequestIdentifier = requestID;
            MFPlatformClientSendCommandAcknowledgement(MFPlatformQuickReplyAckMessageID,
                MFPlatformClientLastCompletedActivationAcknowledgement, expiresAt, 0,
                ^(__unused NSDictionary *ackReply) {
                    MFPlatformClientFinishCommand(requestID, NO);
                });
        }
        return;
    }

    if ([commandKind isEqualToString:
            MFPlatformCommandKindNotificationLookup]) {
        NSData *challengeKey = reply[@"challengeKey"];
        NSArray<NSData *> *candidateTokens = reply[@"candidateTokens"];
        if (!MFPlatformNotificationChallengeValuesValid(
                challengeKey, candidateTokens)) {
            return;
        }
        MFPlatformClientActiveRequestIdentifier = requestID;
        MFPlatformQuickReplyClientNotificationIdentityHandler handler =
            MFPlatformClientNotificationIdentityHandlerBlock;
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!MFPlatformClientCommandCanExecute(commandServerNonce, expiresAt)) {
                dispatch_async(MFPlatformClientQueue, ^{ MFPlatformClientFinishCommand(requestID, NO); });
                return;
            }
            NSObject *lock = [NSObject new];
            __block BOOL consumed = NO;
            void (^completeLookup)(NSString *, NSString *) = ^(
                NSString *clientRecordID,
                NSString *reasonCode
            ) {
                @synchronized (lock) {
                    if (consumed) {
                        return;
                    }
                    consumed = YES;
                }
                BOOL matched = MFPlatformIsUUID(clientRecordID) &&
                    [reasonCode isEqualToString:@"matched"];
                NSString *normalizedRecordID = matched ?
                    clientRecordID : @"";
                NSString *normalizedReason = matched ? @"matched" :
                    (MFPlatformNotificationLookupReasonValid(reasonCode) &&
                     ![reasonCode isEqualToString:@"matched"] ?
                        reasonCode : @"not-ready");
                dispatch_async(MFPlatformClientQueue, ^{
                    if (!MFPlatformClientCommandCanExecute(commandServerNonce, expiresAt)) {
                        MFPlatformClientFinishCommand(requestID, NO);
                        return;
                    }
                    NSDictionary *ackRequest = [MFPlatformClientAuthenticatedRequest(
                        @"notification-lookup-ack", @{
                            @"requestID": requestID,
                            @"clientRecordID": normalizedRecordID,
                            @"reasonCode": normalizedReason
                        }) copy];
                    MFPlatformClientSendCommandAcknowledgement(
                        MFPlatformQuickReplyNotificationLookupAckMessageID, ackRequest,
                        expiresAt, 0, ^(NSDictionary *ackReply) {
                        BOOL accepted = [ackReply[@"status"]
                            isEqualToString:@"ok"];
                        BOOL notificationLookupReady = accepted &&
                            MFPlatformIsBoolean(
                                ackReply[@"notificationLookupReady"]) &&
                            [ackReply[@"notificationLookupReady"] boolValue];
                        BOOL activationCommandReady = accepted && matched &&
                            [ackReply[@"nextCommand"] isKindOfClass:
                                NSString.class] &&
                            [ackReply[@"nextCommand"] isEqualToString:
                                MFPlatformCommandKindActivation];
                        NSLog(@"[MeiFlow] platform-quick-reply event=client-notification-lookup-ack platform=%@ accepted=%d matched=%d reason=%@ notificationLookupReady=%d activationCommandReady=%d identityLogged=0 recordIDLogged=0 tokenLogged=0",
                              MFPlatformClientIdentifier ?: @"", accepted,
                              matched, normalizedReason,
                              notificationLookupReady,
                              activationCommandReady);
                        // A lost reply may hide a lookup -> activation transition
                        // already committed on the server. Re-read its authoritative
                        // command once; persistent failure must not hot-loop lookup.
                        BOOL recoverCommand = !accepted &&
                            ![lookupRecoveryProbedIdentifier isEqualToString:requestID];
                        if (accepted) lookupRecoveryProbedIdentifier = nil;
                        else if (recoverCommand) lookupRecoveryProbedIdentifier = [requestID copy];
                        MFPlatformClientFinishCommand(requestID,
                            notificationLookupReady || activationCommandReady || recoverCommand);
                    });
                });
            };
            if (handler == nil) {
                completeLookup(nil, @"not-ready");
                return;
            }
            handler(challengeKey, candidateTokens, completeLookup);
        });
        return;
    }

    NSString *handle = reply[@"opaqueHandle"];
    if (![commandKind isEqualToString:MFPlatformCommandKindActivation] ||
        !MFPlatformIsUUID(handle)) {
        return;
    }
    MFPlatformClientActiveRequestIdentifier = requestID;
    MFPlatformQuickReplyClientCommandHandler handler =
        MFPlatformClientCommandHandlerBlock;
    dispatch_async(dispatch_get_main_queue(), ^{
        if (handler == nil || !MFPlatformClientCommandCanExecute(commandServerNonce, expiresAt)) {
            dispatch_async(MFPlatformClientQueue, ^{
                MFPlatformClientFinishCommand(requestID, NO);
            });
            return;
        }
        NSObject *lock = [NSObject new];
        __block BOOL consumed = NO;
        handler(handle, ^(BOOL success, NSString *reasonCode) {
            @synchronized (lock) {
                if (consumed) {
                    return;
                }
                consumed = YES;
            }
            NSString *normalized = success ? @"completed" :
                (MFPlatformBoundedString(reasonCode, NO, 64, 128) ?
                    reasonCode : @"native-failed");
            dispatch_async(MFPlatformClientQueue, ^{
                if (![MFPlatformClientActiveRequestIdentifier isEqualToString:requestID]) return;
                if (!MFPlatformClientCommandCanExecute(commandServerNonce, expiresAt)) {
                    MFPlatformClientFinishCommand(requestID, NO);
                    return;
                }
                NSDictionary *ackRequest = [MFPlatformClientAuthenticatedRequest(@"ack", @{
                    @"requestID": requestID, @"success": @(success), @"reasonCode": normalized
                }) copy];
                MFPlatformClientLastCompletedActivationIdentifier = requestID;
                MFPlatformClientLastCompletedActivationHandle = [handle copy];
                MFPlatformClientLastCompletedActivationAcknowledgement = ackRequest;
                MFPlatformClientSendCommandAcknowledgement(MFPlatformQuickReplyAckMessageID,
                    ackRequest, expiresAt, 0, ^(NSDictionary *ackReply) {
                    BOOL accepted = [ackReply[@"status"]
                        isEqualToString:@"ok"];
                    NSLog(@"[MeiFlow] platform-quick-reply event=client-ack platform=%@ accepted=%d success=%d reason=%@ identityLogged=0",
                          MFPlatformClientIdentifier ?: @"", accepted, success,
                          normalized);
                    MFPlatformClientFinishCommand(requestID, NO);
                });
            });
        });
    });
}

static void MFPlatformCommandDarwinCallback(
    __unused CFNotificationCenterRef center,
    __unused void *observer,
    __unused CFStringRef name,
    __unused const void *object,
    __unused CFDictionaryRef userInfo
) {
    if (MFPlatformClientQueue != nil) {
        dispatch_async(MFPlatformClientQueue, ^{
            MFPlatformClientFetchCommand();
        });
    }
}

static void MFPlatformServerReadyDarwinCallback(
    __unused CFNotificationCenterRef center, __unused void *observer,
    __unused CFStringRef name, __unused const void *object,
    __unused CFDictionaryRef userInfo
) {
    [MFPlatformQuickReplyTransport revalidateClientConnection:nil];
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
            @"persistedInventoryComplete": @NO,
            @"items": @[]
        };
        state.notificationChallenges = [NSMutableDictionary dictionary];
        state.liveUnreadOverridesByHandle = [NSMutableDictionary dictionary];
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

+ (CFDataRef)handleSpringBoardMessageID:(SInt32)messageID
                                     data:(CFDataRef)data
                         expectedPlatform:(MFQuickReplyPlatform)expectedPlatform {
    if (messageID < MFPlatformQuickReplyHelloMessageID ||
        messageID > MFPlatformQuickReplyNotificationLookupAckMessageID) {
        return NULL;
    }
    [self startSpringBoardServerState];
    CFIndex limit = (messageID == MFPlatformQuickReplyPublishMessageID ||
                     messageID == MFPlatformQuickReplyLiveDisplayMessageID) ?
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

    if (messageID == MFPlatformQuickReplyHelloMessageID) {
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
        state.legacyPublicationRevision = 0;
        state.legacyPublicationRecords = nil;
        state.legacyPublicationMappings = nil;
        [state.liveUnreadOverridesByHandle removeAllObjects];
        MFPlatformPruneNotificationChallenges(state);
        [state.liveDisplayState resetForProcessGeneration:state.generation];
        state.latestSnapshot = @{
            @"processGeneration": state.generation,
            @"revision": @0,
            @"rebindComplete": @NO,
            @"persistedInventoryComplete": @NO,
            @"items": @[]
        };
        MFPlatformPostSnapshot(state);
        if (superseded != nil) {
            dispatch_async(dispatch_get_main_queue(), ^{
                superseded(supersededID ?: @"", NO, NO, @"superseded");
            });
        }
        NSLog(@"[MeiFlow] platform-quick-reply event=hello-accepted platform=%@ generationReady=1 legacyStoreInitialized=%d identityLogged=0",
              state.platformIdentifier, state.store != nil);
        return MFPlatformRetainedReply(
            MFPlatformResponse(@"ok", state, @{}),
            MFPlatformQuickReplyMaximumControlBytes);
    }

    if (messageID == MFPlatformQuickReplyLiveDisplayMessageID) {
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
        NSLog(@"[MeiFlow] live-display-server event=accepted platform=%@ revision=%llu incoming=%lu mapped=%lu available=%d clear=%d changed=%d idempotent=%d notificationLookupReady=%d storeRead=0 storeWrite=0 storeOverlay=0 identityLogged=0 avatarBytesLogged=0",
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

    if (messageID == MFPlatformQuickReplyLiveSelectionMessageID) {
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
        NSLog(@"[MeiFlow] live-selection-server event=%@ changed=%d revision=%llu reason=%ld recordIDLogged=0 identityLogged=0 avatarBytesLogged=0",
              accepted ? @"accepted" : @"rejected", changed,
              (unsigned long long)
                  [state.latestSnapshot[@"revision"] unsignedLongLongValue],
              (long)selectionError.code);
        return MFPlatformRetainedReply(
            MFPlatformResponse(accepted ? @"ok" : @"rejected", state, @{}),
            MFPlatformQuickReplyMaximumControlBytes);
    }

    if (messageID ==
            MFPlatformQuickReplyNotificationLookupAckMessageID) {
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
                NSLog(@"[MeiFlow] platform-quick-reply event=notification-lookup-deferred platform=%@ reason=%@ issuedRevision=%llu currentRevision=%llu waitingForNewerRevision=%d resumedImmediately=%d requestRetained=1 currentGeneration=1 identityLogged=0 tokenLogged=0",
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
            NSLog(@"[MeiFlow] platform-quick-reply event=notification-lookup-deferred platform=%@ reason=record-not-published issuedRevision=%llu currentRevision=%llu waitingForNewerRevision=%d resumedImmediately=%d requestRetained=1 currentGeneration=1 identityLogged=0 tokenLogged=0",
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
            BOOL applied = MFPlatformApplyUnreadChanges(state, @[@{
                @"opaqueHandle": handle,
                @"hasUnread": @(unread)
            }]);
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

    NSString *operation = messageID == MFPlatformQuickReplyPublishMessageID ?
        @"publish" : (messageID == MFPlatformQuickReplyFetchMessageID ?
            @"fetch" : (messageID == MFPlatformQuickReplyAckMessageID ?
                @"ack" : @"unread-update"));
    if (!MFPlatformAuthenticatedRequest(request, state, operation)) {
        return MFPlatformRetainedReply(
            MFPlatformResponse(@"session-invalid", state, @{}),
            MFPlatformQuickReplyMaximumControlBytes);
    }

    if (messageID == MFPlatformQuickReplyPublishMessageID) {
        BOOL authoritativeEmpty = MFPlatformIsBoolean(
            request[@"authoritativeEmpty"]) &&
            [request[@"authoritativeEmpty"] boolValue];
        if (authoritativeEmpty) {
            uint64_t publicationRevision = 0;
            BOOL revisionValid = MFPlatformReadInteger(
                request[@"publicationRevision"], &publicationRevision) &&
                publicationRevision > 0;
            MFQuickReplySpringBoardStore *store =
                MFPlatformLegacyStoreForState(state);
            if (![state.platformIdentifier isEqualToString:@"douyin"] ||
                !revisionValid || store == nil ||
                publicationRevision < state.legacyPublicationRevision) {
                return MFPlatformRetainedReply(
                    MFPlatformResponse(@"rejected", state, @{}),
                    MFPlatformQuickReplyMaximumControlBytes);
            }
            if (publicationRevision == state.legacyPublicationRevision &&
                state.legacyPublicationRecords.count == 0) {
                return MFPlatformRetainedReply(
                    MFPlatformResponse(@"ok", state, @{
                        @"mappings": state.legacyPublicationMappings ?: @[]
                    }), MFPlatformQuickReplyMaximumWireBytes);
            }
            NSError *clearError = nil;
            if (![store clearAllRecords:&clearError]) {
                NSLog(@"[MeiFlow] platform-quick-reply event=publish-rejected platform=douyin reason=%ld authoritativeEmpty=1 identityLogged=0",
                      (long)clearError.code);
                return MFPlatformRetainedReply(
                    MFPlatformResponse(@"rejected", state, @{}),
                    MFPlatformQuickReplyMaximumControlBytes);
            }
            uint64_t revision =
                [state.latestSnapshot[@"revision"] unsignedLongLongValue] + 1;
            state.legacyPublicationRevision = publicationRevision;
            state.legacyPublicationRecords = @[];
            state.legacyPublicationMappings = @[];
            state.latestSnapshot = @{
                @"processGeneration": state.generation ?: @"",
                @"revision": @(revision),
                @"rebindComplete": @YES,
                @"persistedInventoryComplete": @YES,
                @"items": @[]
            };
            MFPlatformReconcilePendingActivationWithSnapshot(state);
            MFPlatformPostSnapshot(state);
            NSLog(@"[MeiFlow] platform-quick-reply event=publish-accepted platform=douyin revision=%llu records=0 mapped=0 authoritativeEmpty=1 storePublishRequested=1 identityLogged=0 avatarBytesLogged=0",
                  (unsigned long long)revision);
            return MFPlatformRetainedReply(
                MFPlatformResponse(@"ok", state, @{@"mappings": @[]}),
                MFPlatformQuickReplyMaximumWireBytes);
        }
        NSArray<NSDictionary<NSString *, id> *> *records =
            MFPlatformNormalizeRecords(request[@"records"], NULL);
        MFQuickReplySpringBoardStore *store =
            MFPlatformLegacyStoreForState(state);
        uint64_t publicationRevision = 0;
        BOOL revisionValid = MFPlatformReadInteger(request[@"publicationRevision"], &publicationRevision) &&
            publicationRevision > 0;
        if (records == nil || store == nil || !revisionValid ||
            publicationRevision < state.legacyPublicationRevision) {
            return MFPlatformRetainedReply(
                MFPlatformResponse(@"rejected", state, @{}),
                MFPlatformQuickReplyMaximumControlBytes);
        }
        if (publicationRevision == state.legacyPublicationRevision) {
            BOOL same = [records isEqualToArray:state.legacyPublicationRecords];
            return MFPlatformRetainedReply(MFPlatformResponse(same ? @"ok" : @"rejected", state,
                same ? @{@"mappings": state.legacyPublicationMappings ?: @[]} : @{}),
                MFPlatformQuickReplyMaximumWireBytes);
        }
        NSMutableArray *storeValues = [NSMutableArray array];
        NSMutableArray<NSNumber *> *avatarCacheRealFlags =
            [NSMutableArray arrayWithCapacity:records.count];
        NSUInteger avatarCacheRealCount = 0;
        NSUInteger verifiedAvatarCount = 0;
        for (NSDictionary *record in records) {
            MFQuickReplySpringBoardRecord *existing = [store
                recordForInternalUsername:record[@"identity"]];
            BOOL incomingPlaceholder =
                [record[@"avatarIsPlaceholder"] boolValue];
            BOOL avatarCacheReal =
                incomingPlaceholder && existing.avatarVerified &&
                existing.avatarData.length > 0 &&
                ![existing.avatarData isEqualToData:record[@"avatarData"]];
            NSData *avatarData = avatarCacheReal ?
                existing.avatarData : record[@"avatarData"];
            BOOL avatarVerified = !incomingPlaceholder || avatarCacheReal;
            [avatarCacheRealFlags addObject:@(avatarCacheReal)];
            avatarCacheRealCount += avatarCacheReal;
            verifiedAvatarCount += avatarVerified;
            [storeValues addObject:@{
                @"internalUsername": record[@"identity"],
                @"nickname": record[@"nickname"],
                @"avatarData": avatarData,
                @"activationCount": record[@"activationCount"],
                @"avatarVerified": @(avatarVerified),
                @"hasUnread": record[@"hasUnread"],
                @"unreadStateKnown": @YES
            }];
        }
        NSError *storeError = nil;
        NSArray<MFQuickReplySpringBoardRecord *> *stored =
            [store upsertValues:storeValues error:&storeError];
        if (stored.count != records.count) {
            NSLog(@"[MeiFlow] platform-quick-reply event=publish-rejected platform=%@ reason=%ld incoming=%lu identityLogged=0",
                  state.platformIdentifier, (long)storeError.code,
                  (unsigned long)records.count);
            return MFPlatformRetainedReply(
                MFPlatformResponse(@"rejected", state, @{}),
                MFPlatformQuickReplyMaximumControlBytes);
        }
        NSMutableArray *items = [NSMutableArray array];
        NSMutableArray *mappings = [NSMutableArray array];
        for (NSUInteger index = 0; index < records.count; index += 1) {
            NSDictionary *record = records[index];
            MFQuickReplySpringBoardRecord *persisted = stored[index];
            [items addObject:@{
                @"opaqueHandle": persisted.opaqueHandle,
                @"avatarData": persisted.avatarData,
                @"activationCount": @(persisted.activationCount),
                @"firstObservedSequence": @(persisted.createdOrder),
                @"selected": record[@"selected"],
                @"hasUnread": @(persisted.hasUnread)
            }];
            [mappings addObject:@{
                @"clientRecordID": record[@"clientRecordID"],
                @"opaqueHandle": persisted.opaqueHandle,
                @"activationCount": @(persisted.activationCount),
                @"firstObservedSequence": @(persisted.createdOrder),
                @"avatarCacheReal": avatarCacheRealFlags[index]
            }];
        }
        uint64_t revision =
            [state.latestSnapshot[@"revision"] unsignedLongLongValue] + 1;
        state.latestSnapshot = @{
            @"processGeneration": state.generation,
            @"revision": @(revision),
            @"rebindComplete": @YES,
            @"persistedInventoryComplete": @NO,
            @"items": items
        };
        state.legacyPublicationRevision = publicationRevision;
        state.legacyPublicationRecords = records;
        state.legacyPublicationMappings = [mappings copy];
        MFPlatformNoteUnreadEvidenceForPendingActivation(state, items);
        MFPlatformReconcilePendingActivationWithSnapshot(state);
        MFPlatformPostSnapshot(state);
        NSLog(@"[MeiFlow] platform-quick-reply event=publish-accepted platform=%@ revision=%llu records=%lu mapped=%lu avatarCacheReal=%lu verifiedAvatarCount=%lu verificationLifetime=persistent-native-source identityLogged=0 avatarBytesLogged=0",
              state.platformIdentifier, revision,
              (unsigned long)records.count,
              (unsigned long)mappings.count,
              (unsigned long)avatarCacheRealCount,
              (unsigned long)verifiedAvatarCount);
        return MFPlatformRetainedReply(
            MFPlatformResponse(@"ok", state, @{@"mappings": mappings}),
            MFPlatformQuickReplyMaximumWireBytes);
    }

    if (messageID == MFPlatformQuickReplyUnreadMessageID) {
        NSArray<NSDictionary<NSString *, id> *> *changes =
            MFPlatformNormalizeUnreadChanges(request[@"changes"]);
        BOOL accepted = changes != nil &&
            MFPlatformApplyUnreadChanges(state, changes);
        return MFPlatformRetainedReply(
            MFPlatformResponse(accepted ? @"ok" : @"rejected", state, @{}),
            MFPlatformQuickReplyMaximumControlBytes);
    }

    MFPlatformExpirePending(state);
    if (messageID == MFPlatformQuickReplyFetchMessageID) {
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
                                     data:(CFDataRef)data {
    (void)messageID;
    (void)data;
    return NULL;
}

+ (void)observeClientConnectionChangesForObserver:(id)observer
    selector:(SEL)selector foregroundNotificationName:(NSNotificationName)name {
    [NSNotificationCenter.defaultCenter addObserver:observer selector:selector
        name:MFPlatformQuickReplyClientConnectionDidChangeNotification object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self
        selector:@selector(revalidateClientConnection:) name:name object:nil];
}

+ (void)revalidateClientConnection:(NSNotification *)notification {
    (void)notification;
    if (MFPlatformClientQueue == nil) return;
    dispatch_async(MFPlatformClientQueue, ^{
        if (MFPlatformClientRevalidationInFlight) return;
        // Bypass the handshake cache without erasing the established auth tuple.
        // A failed probe must not corrupt ACKs for an already-issued command.
        MFPlatformClientRevalidationInFlight = YES;
        MFPlatformClientPrepareHandshakeAttempt(0);
    });
}

+ (BOOL)startClientWithProcessGeneration:(NSString *)processGeneration
                           commandHandler:
        (MFPlatformQuickReplyClientCommandHandler)commandHandler {
    NSDictionary *configuration = MFPlatformConfigurationForCurrentProcess();
    MFQuickReplyPlatform platform = MFQuickReplyPlatformFromBundleIdentifier(
        configuration[@"bundle"]
    );
    CFStringRef portName = MFPlatformQuickReplyPortNameForPlatform(platform);
    NSString *profileName =
        MFPlatformQuickReplyProfileNameForPlatform(platform);
    if (configuration == nil || !MFPlatformIsUUID(processGeneration) ||
        commandHandler == nil || portName == NULL || profileName.length == 0) {
        return NO;
    }
    @synchronized (self) {
        if (MFPlatformClientStarted) {
            return [MFPlatformClientGeneration
                isEqualToString:processGeneration];
        }
        MFPlatformClientStarted = YES;
        MFPlatformClientBundleIdentifier = configuration[@"bundle"];
        MFPlatformClientIdentifier = configuration[@"platform"];
        MFPlatformClientGeneration = [processGeneration copy];
        MFPlatformClientNonce = NSUUID.UUID.UUIDString;
        MFPlatformClientPortName = portName;
        MFPlatformClientProfileName = profileName;
        MFPlatformClientCommandHandlerBlock = [commandHandler copy];
        MFPlatformClientQueue = dispatch_queue_create(
            "com.xcode.meiflow.platform-quick-reply.client",
            DISPATCH_QUEUE_SERIAL);
    }
    CFNotificationCenterAddObserver(
        CFNotificationCenterGetDarwinNotifyCenter(), NULL,
        MFPlatformCommandDarwinCallback,
        MFPlatformQuickReplyCommandNotificationName, NULL,
        CFNotificationSuspensionBehaviorDeliverImmediately);
    CFNotificationCenterAddObserver(
        CFNotificationCenterGetDarwinNotifyCenter(), NULL,
        MFPlatformServerReadyDarwinCallback,
        MFPlatformQuickReplyServerReadyNotificationName, NULL,
        CFNotificationSuspensionBehaviorDeliverImmediately);
    [self revalidateClientConnection:nil];
    NSLog(@"[MeiFlow] platform-quick-reply event=client-started platform=%@ protocol=1",
          MFPlatformClientIdentifier);
    return YES;
}

+ (BOOL)setClientNotificationIdentityHandler:
        (MFPlatformQuickReplyClientNotificationIdentityHandler)handler {
    if (handler == nil) {
        return NO;
    }
    @synchronized (self) {
        BOOL liveIdentityPlatform =
            [MFPlatformClientIdentifier isEqualToString:@"qq"] ||
            [MFPlatformClientIdentifier isEqualToString:@"wechat"] ||
            [MFPlatformClientIdentifier isEqualToString:@"douyin"];
        if (!MFPlatformClientStarted || !liveIdentityPlatform ||
            !MFPlatformIsUUID(MFPlatformClientGeneration)) {
            return NO;
        }
        MFPlatformClientNotificationIdentityHandlerBlock = [handler copy];
    }
    return YES;
}

+ (BOOL)publishClientRecords:
        (NSArray<NSDictionary<NSString *, id> *> *)records
                    completion:
        (MFPlatformQuickReplyPublishCompletion)completion {
    NSString *normalizationReason = nil;
    NSArray *normalized = MFPlatformNormalizeRecords(
        records, &normalizationReason);
    if (normalized == nil || completion == nil ||
        !MFPlatformClientStarted || MFPlatformClientQueue == nil) {
        if (normalized == nil) {
            NSLog(@"[MeiFlow] platform-quick-reply event=client-publish-normalize-rejected platform=%@ candidateCount=%lu reason=%@ valuesLogged=0",
                  MFPlatformClientIdentifier ?: @"",
                  (unsigned long)([records isKindOfClass:NSArray.class] ?
                      records.count : 0),
                  normalizationReason ?: @"unknown");
        }
        return NO;
    }
    MFPlatformQuickReplyPublishCompletion completionCopy = [completion copy];
    dispatch_async(MFPlatformClientQueue, ^{
        uint64_t publicationRevision = ++MFPlatformClientLegacyPublicationRevision;
        MFPlatformClientPublishRecordsAttempt(normalized, completionCopy,
            publicationRevision, 0, NO);
    });
    return YES;
}

+ (BOOL)clearLegacyPublicationForCurrentGenerationWithCompletion:
        (MFPlatformQuickReplyPublishCompletion)completion {
    if (completion == nil || !MFPlatformClientStarted ||
        MFPlatformClientQueue == nil ||
        ![MFPlatformClientIdentifier isEqualToString:@"douyin"]) {
        return NO;
    }
    MFPlatformQuickReplyPublishCompletion completionCopy = [completion copy];
    dispatch_async(MFPlatformClientQueue, ^{
        uint64_t publicationRevision = ++MFPlatformClientLegacyPublicationRevision;
        MFPlatformClientPublishRecordsAttempt(@[], completionCopy,
            publicationRevision, 0, YES);
    });
    return YES;
}

+ (BOOL)publishLiveDisplayItems:
        (NSArray<NSDictionary<NSString *, id> *> *)items
        pseudonymKeyID:(NSString *)pseudonymKeyID
        revision:(uint64_t)revision
        completion:(MFPlatformQuickReplyLiveDisplayCompletion)completion {
    return [self publishLiveDisplayItems:items pseudonymKeyID:pseudonymKeyID
        revision:revision inventoryAvailable:YES completion:completion];
}

+ (BOOL)publishLiveDisplayItems:
        (NSArray<NSDictionary<NSString *, id> *> *)items
        pseudonymKeyID:(NSString *)pseudonymKeyID
        revision:(uint64_t)revision
        inventoryAvailable:(BOOL)inventoryAvailable
        completion:(MFPlatformQuickReplyLiveDisplayCompletion)completion {
    NSError *error = nil;
    NSArray<NSDictionary<NSString *, id> *> *normalized =
        MFQuickReplyNormalizeLiveDisplayItems(items, &error);
    if (completion == nil) {
        return NO;
    }
    MFPlatformQuickReplyLiveDisplayCompletion completionCopy =
        [completion copy];
    if (normalized == nil || (!inventoryAvailable && normalized.count != 0) ||
        !MFPlatformIsUUID(pseudonymKeyID) || revision == 0 || !MFPlatformClientStarted ||
        MFPlatformClientQueue == nil ||
        (![MFPlatformClientIdentifier isEqualToString:@"wechat"] &&
         ![MFPlatformClientIdentifier isEqualToString:@"qq"] &&
         ![MFPlatformClientIdentifier isEqualToString:@"douyin"])) {
        NSString *reason = normalized == nil ? @"normalization" :
            @"not-started";
        dispatch_async(dispatch_get_main_queue(), ^{
            completionCopy(NO, @[], reason);
        });
        return NO;
    }
    dispatch_async(MFPlatformClientQueue, ^{
        MFPlatformClientPublishLiveDisplayAttempt(
            normalized, [pseudonymKeyID copy], revision, inventoryAvailable, completionCopy, 0);
    });
    return YES;
}

+ (BOOL)publishLiveSelectionForClientRecordID:(NSString *)clientRecordID
                              processGeneration:(NSString *)processGeneration
                                     completion:
        (MFPlatformQuickReplySelectionCompletion)completion {
    BOOL recordIDValid = clientRecordID == nil ||
        MFPlatformIsUUID(clientRecordID);
    if (!recordIDValid || !MFPlatformIsUUID(processGeneration) ||
        completion == nil || !MFPlatformClientStarted ||
        MFPlatformClientQueue == nil ||
        ![MFPlatformClientIdentifier isEqualToString:@"wechat"] ||
        ![MFPlatformClientGeneration isEqualToString:processGeneration]) {
        return NO;
    }
    NSString *selectedRecordID = clientRecordID ?: @"";
    MFPlatformQuickReplySelectionCompletion completionCopy =
        [completion copy];
    dispatch_async(MFPlatformClientQueue, ^{
        BOOL accepted = NO;
        NSString *reason = @"transport";
        if (MFPlatformClientHandshake()) {
            NSDictionary *reply = MFPlatformClientSend(
                MFPlatformQuickReplyLiveSelectionMessageID,
                MFPlatformClientAuthenticatedRequest(
                    @"publish-live-selection-v1", @{
                        @"selectedClientRecordID": selectedRecordID
                    }),
                MFPlatformQuickReplyMaximumControlBytes,
                MFPlatformQuickReplyMaximumControlBytes);
            accepted = [reply[@"status"] isEqualToString:@"ok"];
            reason = accepted ? @"completed" :
                (reply == nil ? @"transport" : @"rejected");
            if ([reply[@"status"] isEqualToString:@"session-invalid"]) {
                reason = @"session-invalid";
                @synchronized (MFPlatformQuickReplyTransport.class) {
                    MFPlatformClientServerNonce = nil;
                }
            }
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            completionCopy(accepted, reason);
        });
    });
    return YES;
}

+ (BOOL)publishClientUnreadStateChanges:
        (NSArray<NSDictionary<NSString *, id> *> *)changes
                              completion:
        (MFPlatformQuickReplyUnreadCompletion)completion {
    NSArray *normalized = MFPlatformNormalizeUnreadChanges(changes);
    if (normalized == nil || completion == nil ||
        !MFPlatformClientStarted || MFPlatformClientQueue == nil) {
        return NO;
    }
    MFPlatformQuickReplyUnreadCompletion completionCopy = [completion copy];
    dispatch_async(MFPlatformClientQueue, ^{
        BOOL accepted = NO;
        if (MFPlatformClientHandshake()) {
            NSDictionary *reply = MFPlatformClientSend(
                MFPlatformQuickReplyUnreadMessageID,
                MFPlatformClientAuthenticatedRequest(@"unread-update", @{
                    @"changes": normalized
                }),
                MFPlatformQuickReplyMaximumControlBytes,
                MFPlatformQuickReplyMaximumControlBytes);
            accepted = [reply[@"status"] isEqualToString:@"ok"];
            if ([reply[@"status"] isEqualToString:@"session-invalid"]) {
                @synchronized (MFPlatformQuickReplyTransport.class) {
                    MFPlatformClientServerNonce = nil;
                }
            }
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            completionCopy(accepted);
        });
    });
    return YES;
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
    NSLog(@"[MeiFlow] platform-quick-reply event=notification-challenge-registered platform=%@ tokens=%lu ttlMs=%ld identityLogged=0 tokenLogged=0",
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
    NSLog(@"[MeiFlow] platform-quick-reply event=notification-lookup-enqueued platform=%@ action=%@ tokens=%lu currentGeneration=1 identityLogged=0 tokenLogged=0",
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
    NSLog(@"[MeiFlow] platform-quick-reply event=activation-enqueued platform=%@ ttlMs=%ld identityLogged=0",
          state.platformIdentifier, (long)llround(timeToLive * 1000.0));
    return requestID;
}

+ (NSString *)opaqueHandleForNotificationThreadIdentifier:
        (NSString *)threadIdentifier
                                                   bundleIdentifier:
        (NSString *)bundleIdentifier {
    if (!MFPlatformBoundedString(threadIdentifier, NO, 512, 1024)) {
        return nil;
    }
    MFQuickReplySpringBoardStore *store = [MFQuickReplySpringBoardStore
        storeForPlatformBundleIdentifier:bundleIdentifier];
    NSMutableArray<MFQuickReplySpringBoardRecord *> *matches =
        [NSMutableArray array];
    for (MFQuickReplySpringBoardRecord *record in store.records) {
        if (MFPlatformQuickReplyNotificationThreadMatchesIdentity(
                threadIdentifier, record.internalUsername,
                bundleIdentifier)) {
            [matches addObject:record];
            if (matches.count > 1) {
                return nil;
            }
        }
    }
    return matches.count == 1 ? matches.firstObject.opaqueHandle : nil;
}

+ (NSString *)opaqueHandleForNotificationIdentityCandidate:
        (NSString *)candidate
                                                   bundleIdentifier:
        (NSString *)bundleIdentifier {
    if (![bundleIdentifier isEqualToString:MFPlatformDouyinBundle] ||
        !MFPlatformBoundedString(candidate, NO, 512, 1024)) {
        return nil;
    }
    MFQuickReplySpringBoardStore *store = [MFQuickReplySpringBoardStore
        storeForPlatformBundleIdentifier:bundleIdentifier];
    MFQuickReplySpringBoardRecord *match = nil;
    for (MFQuickReplySpringBoardRecord *record in store.records) {
        if (!MFPlatformQuickReplyNotificationCandidateMatchesStoredIdentity(
                candidate, record.internalUsername, bundleIdentifier)) {
            continue;
        }
        if (match != nil && ![match.opaqueHandle
                isEqualToString:record.opaqueHandle]) {
            return nil;
        }
        match = record;
    }
    return match.opaqueHandle;
}

+ (BOOL)recordExistsForOpaqueHandle:(NSString *)opaqueHandle
                   bundleIdentifier:(NSString *)bundleIdentifier {
    if (!MFPlatformIsUUID(opaqueHandle)) {
        return NO;
    }
    [self startSpringBoardServerState];
    MFPlatformQuickReplyServerState *state =
        MFPlatformServerStates[bundleIdentifier];
    if (MFPlatformStateUsesLiveDisplay(state)) {
        for (NSDictionary<NSString *, id> *item in
                state.latestSnapshot[@"items"]) {
            if ([item[@"opaqueHandle"] isEqualToString:opaqueHandle]) {
                return YES;
            }
        }
        return NO;
    }
    MFQuickReplySpringBoardStore *store = [MFQuickReplySpringBoardStore
        storeForPlatformBundleIdentifier:bundleIdentifier];
    return [store recordForOpaqueHandle:opaqueHandle] != nil;
}

+ (BOOL)setSpringBoardUnreadState:(BOOL)hasUnread
                  forOpaqueHandle:(NSString *)opaqueHandle
                 bundleIdentifier:(NSString *)bundleIdentifier {
    if (!NSThread.isMainThread) {
        __block BOOL accepted = NO;
        dispatch_sync(dispatch_get_main_queue(), ^{
            accepted = [self setSpringBoardUnreadState:hasUnread
                                       forOpaqueHandle:opaqueHandle
                                      bundleIdentifier:bundleIdentifier];
        });
        return accepted;
    }
    if (!MFPlatformIsUUID(opaqueHandle)) {
        return NO;
    }
    [self startSpringBoardServerState];
    MFPlatformQuickReplyServerState *state =
        MFPlatformServerStates[bundleIdentifier];
    if (state == nil || ![self recordExistsForOpaqueHandle:opaqueHandle
        bundleIdentifier:bundleIdentifier]) {
        return NO;
    }
    return MFPlatformApplyUnreadChanges(state, @[@{
        @"opaqueHandle": opaqueHandle,
        @"hasUnread": @(hasUnread)
    }]);
}

@end
