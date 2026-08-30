#import "MFPlatformQuickReplyTransport.h"

#import "MFQuickReplyLimits.h"
#import "MFQuickReplyPlatform.h"
#import "MFQuickReplyLiveDisplayState.h"
#import "MFQuickReplySpringBoardStore.h"

#import <CoreFoundation/CoreFoundation.h>
#import <dlfcn.h>
#include <math.h>

NSNotificationName const MFPlatformQuickReplySnapshotDidChangeNotification =
    @"com.xcode.meiflow.platform-quick-reply.snapshot.changed";
NSString * const MFPlatformQuickReplySnapshotUserInfoKey = @"snapshot";
NSString * const MFPlatformQuickReplyBundleIdentifierUserInfoKey =
    @"bundleIdentifier";

static CFStringRef const MFPlatformQuickReplyQQPortName =
    CFSTR("com.xcode.meiflow.quickreply.qq.ipc");
static CFStringRef const MFPlatformQuickReplyDouyinPortName =
    CFSTR("com.xcode.meiflow.quickreply.douyin.ipc");
static CFStringRef const MFPlatformQuickReplyCommandNotificationName =
    CFSTR("com.xcode.meiflow.platformquickreply.command");
static SInt32 const MFPlatformQuickReplyHelloMessageID = 100;
static SInt32 const MFPlatformQuickReplyPublishMessageID = 101;
static SInt32 const MFPlatformQuickReplyFetchMessageID = 102;
static SInt32 const MFPlatformQuickReplyAckMessageID = 103;
static SInt32 const MFPlatformQuickReplyUnreadMessageID = 104;
static SInt32 const MFPlatformQuickReplyLiveDisplayMessageID = 105;
static NSInteger const MFPlatformQuickReplyProtocolVersion = 1;
static CFIndex const MFPlatformQuickReplyMaximumControlBytes = 32 * 1024;
static CFIndex const MFPlatformQuickReplyMaximumWireBytes = 18 * 1024 * 1024;
static NSTimeInterval const MFPlatformQuickReplyMinimumTTL = 0.50;
static NSTimeInterval const MFPlatformQuickReplyMaximumTTL = 8.0;
static NSUInteger const MFPlatformQuickReplyMaximumClientAttempts = 4;

static NSString * const MFPlatformQQBundle = @"com.tencent.mqq";
static NSString * const MFPlatformDouyinBundle =
    @"com.ss.iphone.ugc.Aweme";
static NSString * const MFPlatformQuickReplyQQProfileName =
    @"MeiFlowQuickReplyQQ";
static NSString * const MFPlatformQuickReplyDouyinProfileName =
    @"MeiFlowQuickReplyDouyin";

typedef struct {
    MFQuickReplyPlatform platform;
} MFPlatformQuickReplyServerEndpoint;

static const MFPlatformQuickReplyServerEndpoint
    MFPlatformQuickReplyQQEndpoint = { MFQuickReplyPlatformQQ };
static const MFPlatformQuickReplyServerEndpoint
    MFPlatformQuickReplyDouyinEndpoint = { MFQuickReplyPlatformDouyin };

typedef int (*MFPlatformLibSandyApplyProfileFunction)(const char *profileName);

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
@property (nonatomic, copy, nullable) NSDate *pendingExpiration;
@property (nonatomic, copy, nullable)
    MFPlatformQuickReplyActivationCompletion pendingCompletion;
@end

@implementation MFPlatformQuickReplyServerState
@end

@interface MFPlatformQuickReplyTransport ()
+ (CFDataRef)handleSpringBoardMessageID:(SInt32)messageID
                                     data:(CFDataRef)data
                         expectedPlatform:(MFQuickReplyPlatform)expectedPlatform
    CF_RETURNS_RETAINED;
@end

static NSMutableDictionary<NSString *, MFPlatformQuickReplyServerState *>
    *MFPlatformServerStates;
static CFMessagePortRef MFPlatformQuickReplyQQServerPort;
static CFRunLoopSourceRef MFPlatformQuickReplyQQServerSource;
static CFMessagePortRef MFPlatformQuickReplyDouyinServerPort;
static CFRunLoopSourceRef MFPlatformQuickReplyDouyinServerSource;

static BOOL MFPlatformClientStarted;
static NSString *MFPlatformClientBundleIdentifier;
static NSString *MFPlatformClientIdentifier;
static NSString *MFPlatformClientGeneration;
static NSString *MFPlatformClientNonce;
static NSString *MFPlatformClientServerNonce;
static dispatch_queue_t MFPlatformClientQueue;
static MFPlatformQuickReplyClientCommandHandler
    MFPlatformClientCommandHandlerBlock;
static NSString *MFPlatformClientActiveRequestIdentifier;
static BOOL MFPlatformClientProfileApplied;
static BOOL MFPlatformClientProfileApplying;
static void *MFPlatformLibSandyHandle;
static CFStringRef MFPlatformClientPortName;
static NSString *MFPlatformClientProfileName;

static void MFPlatformPostSnapshot(MFPlatformQuickReplyServerState *state);
static void MFPlatformClientPrepareHandshakeAttempt(NSUInteger attempt);
static void MFPlatformClientPublishRecordsAttempt(
    NSArray<NSDictionary<NSString *, id> *> *records,
    MFPlatformQuickReplyPublishCompletion completion,
    NSUInteger attempt
);
static void MFPlatformClientPublishLiveDisplayAttempt(
    NSArray<NSDictionary<NSString *, id> *> *items,
    uint64_t revision,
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
        case MFQuickReplyPlatformQQ:
            return MFPlatformQuickReplyQQPortName;
        case MFQuickReplyPlatformDouyin:
            return MFPlatformQuickReplyDouyinPortName;
        case MFQuickReplyPlatformUnknown:
        case MFQuickReplyPlatformWeChat:
            return NULL;
    }
    return NULL;
}

static NSString *MFPlatformQuickReplyProfileNameForPlatform(
    MFQuickReplyPlatform platform
) {
    switch (platform) {
        case MFQuickReplyPlatformQQ:
            return MFPlatformQuickReplyQQProfileName;
        case MFQuickReplyPlatformDouyin:
            return MFPlatformQuickReplyDouyinProfileName;
        case MFQuickReplyPlatformUnknown:
        case MFQuickReplyPlatformWeChat:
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

static BOOL MFPlatformApplyUnreadChanges(
    MFPlatformQuickReplyServerState *state,
    NSArray<NSDictionary<NSString *, id> *> *changes
) {
    if (state == nil || changes.count == 0) {
        return NO;
    }
    if ([state.latestSnapshot[@"channel"]
            isEqualToString:MFQuickReplyLiveDisplayChannelIdentifier]) {
        return NO;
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

static void MFPlatformExpirePending(MFPlatformQuickReplyServerState *state) {
    if (state.pendingRequestIdentifier.length == 0 ||
        [state.pendingExpiration timeIntervalSinceNow] > 0.0) {
        return;
    }
    NSString *requestID = state.pendingRequestIdentifier;
    MFPlatformQuickReplyActivationCompletion completion =
        state.pendingCompletion;
    state.pendingRequestIdentifier = nil;
    state.pendingOpaqueHandle = nil;
    state.pendingExpiration = nil;
    state.pendingCompletion = nil;
    if (completion != nil) {
        dispatch_async(dispatch_get_main_queue(), ^{
            completion(requestID, NO, NO, @"timed-out");
        });
    }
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

    // Use the same RootHide-aware loader and exported symbol as the tested
    // WeChat QuickReply transport. 78 incorrectly looked up the nonexistent
    // `SandyApplyProfile`, so neither QQ nor Douyin could send hello.
    void *handle = NULL;
    @synchronized (MFPlatformQuickReplyTransport.class) {
        handle = MFPlatformLibSandyHandle;
    }
    NSMutableArray<NSString *> *candidatePaths = [NSMutableArray array];
    if (handle == NULL) {
        Dl_info imageInfo = {0};
        if (dladdr((const void *)&MFPlatformEnsureClientProfile,
                   &imageInfo) != 0 && imageInfo.dli_fname != NULL) {
            NSString *imagePath = [NSString
                stringWithUTF8String:imageInfo.dli_fname];
            NSString *usrLibDirectory =
                [[imagePath stringByDeletingLastPathComponent]
                    stringByDeletingLastPathComponent];
            [candidatePaths addObject:[usrLibDirectory
                stringByAppendingPathComponent:@"libsandy.dylib"]];
        }
        [candidatePaths addObject:@"/usr/lib/libsandy.dylib"];
        for (NSString *path in candidatePaths) {
            handle = dlopen(path.fileSystemRepresentation,
                            RTLD_NOW | RTLD_LOCAL);
            if (handle != NULL) {
                break;
            }
        }
    }
    MFPlatformLibSandyApplyProfileFunction apply = handle == NULL ? NULL :
        (MFPlatformLibSandyApplyProfileFunction)dlsym(
            handle, "libSandy_applyProfile");
    int result = apply == NULL ? -1 :
        apply(profileName.UTF8String);
    BOOL success = apply != NULL && result == 0;
    @synchronized (MFPlatformQuickReplyTransport.class) {
        if (handle != NULL) {
            MFPlatformLibSandyHandle = handle;
        }
        if (success) {
            MFPlatformClientProfileApplied = YES;
        }
        MFPlatformClientProfileApplying = NO;
    }
    NSLog(@"[MeiFlow] platform-quick-reply event=libsandy-profile platform=%@ result=%d loaded=%d symbolPresent=%d",
          MFPlatformClientIdentifier ?: @"", result, handle != NULL,
          apply != NULL);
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
        if (MFPlatformIsUUID(MFPlatformClientServerNonce)) {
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
        @synchronized (MFPlatformQuickReplyTransport.class) {
            MFPlatformClientServerNonce = [serverNonce copy];
        }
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

static void MFPlatformClientPrepareHandshakeAttempt(NSUInteger attempt) {
    if (MFPlatformClientHandshake()) {
        NSLog(@"[MeiFlow] platform-quick-reply event=handshake-ready platform=%@ attempt=%lu",
              MFPlatformClientIdentifier ?: @"", (unsigned long)attempt);
        return;
    }
    if (attempt + 1 >= MFPlatformQuickReplyMaximumClientAttempts) {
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
    uint64_t revision,
    MFPlatformQuickReplyLiveDisplayCompletion completion,
    NSUInteger attempt
) {
    BOOL accepted = NO;
    NSArray<NSDictionary<NSString *, NSString *> *> *acceptedMappings = @[];
    NSString *reason = @"transport-exhausted";
    if (MFPlatformClientHandshake()) {
        NSDictionary *reply = MFPlatformClientSend(
            MFPlatformQuickReplyLiveDisplayMessageID,
            MFPlatformClientAuthenticatedRequest(@"publish-live-display-v1", @{
                @"revision": @(revision),
                @"rebindComplete": @YES,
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
        dispatch_async(dispatch_get_main_queue(), ^{
            completion(accepted, acceptedMappings, reason);
        });
        return;
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
        (int64_t)(MFPlatformClientRetryDelay(attempt) * NSEC_PER_SEC)),
        MFPlatformClientQueue, ^{
        MFPlatformClientPublishLiveDisplayAttempt(
            items, revision, completion, attempt + 1);
    });
}

static void MFPlatformClientPublishRecordsAttempt(
    NSArray<NSDictionary<NSString *, id> *> *records,
    MFPlatformQuickReplyPublishCompletion completion,
    NSUInteger attempt
) {
    NSArray *acceptedMappings = nil;
    if (MFPlatformClientHandshake()) {
        NSDictionary *reply = MFPlatformClientSend(
            MFPlatformQuickReplyPublishMessageID,
            MFPlatformClientAuthenticatedRequest(@"publish", @{
                @"records": records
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
                                              attempt + 1);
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

static void MFPlatformClientFetchCommand(void) {
    if (!MFPlatformClientHandshake()) {
        return;
    }
    NSDictionary *reply = MFPlatformClientSend(
        MFPlatformQuickReplyFetchMessageID,
        MFPlatformClientAuthenticatedRequest(@"fetch", @{}),
        MFPlatformQuickReplyMaximumControlBytes,
        MFPlatformQuickReplyMaximumControlBytes);
    if (![reply[@"status"] isEqualToString:@"ok"] ||
        ![reply[@"hasCommand"] boolValue]) {
        return;
    }
    NSString *requestID = reply[@"requestID"];
    NSString *handle = reply[@"opaqueHandle"];
    NSDate *expiresAt = reply[@"expiresAt"];
    if (!MFPlatformIsUUID(requestID) || !MFPlatformIsUUID(handle) ||
        ![expiresAt isKindOfClass:NSDate.class] ||
        [expiresAt timeIntervalSinceNow] <= 0.0 ||
        MFPlatformClientActiveRequestIdentifier.length > 0) {
        return;
    }
    MFPlatformClientActiveRequestIdentifier = requestID;
    MFPlatformQuickReplyClientCommandHandler handler =
        MFPlatformClientCommandHandlerBlock;
    dispatch_async(dispatch_get_main_queue(), ^{
        if (handler == nil || [expiresAt timeIntervalSinceNow] <= 0.0) {
            MFPlatformClientActiveRequestIdentifier = nil;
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
                NSDictionary *ackReply = MFPlatformClientSend(
                    MFPlatformQuickReplyAckMessageID,
                    MFPlatformClientAuthenticatedRequest(@"ack", @{
                        @"requestID": requestID,
                        @"success": @(success),
                        @"reasonCode": normalized
                    }),
                    MFPlatformQuickReplyMaximumControlBytes,
                    MFPlatformQuickReplyMaximumControlBytes);
                BOOL accepted = [ackReply[@"status"]
                    isEqualToString:@"ok"];
                NSLog(@"[MeiFlow] platform-quick-reply event=client-ack platform=%@ accepted=%d success=%d reason=%@ identityLogged=0",
                      MFPlatformClientIdentifier ?: @"", accepted, success,
                      normalized);
                if ([MFPlatformClientActiveRequestIdentifier
                        isEqualToString:requestID]) {
                    MFPlatformClientActiveRequestIdentifier = nil;
                }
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
            MFPlatformQQBundle, MFPlatformDouyinBundle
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
    if (!qqStarted || !douyinStarted) {
        MFPlatformStopSpringBoardServerEndpoint(
            &MFPlatformQuickReplyQQServerPort,
            &MFPlatformQuickReplyQQServerSource
        );
        MFPlatformStopSpringBoardServerEndpoint(
            &MFPlatformQuickReplyDouyinServerPort,
            &MFPlatformQuickReplyDouyinServerSource
        );
        MFPlatformServerStates = nil;
        NSLog(@"[MeiFlow] platform-quick-reply event=server-endpoint-start-failed qq=%d douyin=%d",
              qqStarted, douyinStarted);
    }
}

+ (CFDataRef)handleSpringBoardMessageID:(SInt32)messageID
                                     data:(CFDataRef)data
                         expectedPlatform:(MFQuickReplyPlatform)expectedPlatform {
    if (messageID < MFPlatformQuickReplyHelloMessageID ||
        messageID > MFPlatformQuickReplyLiveDisplayMessageID) {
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
        state.pendingRequestIdentifier = nil;
        state.pendingOpaqueHandle = nil;
        state.pendingExpiration = nil;
        state.pendingCompletion = nil;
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
            @"revision", @"rebindComplete", @"items"
        ]);
        uint64_t revision = 0;
        if (expectedPlatform != MFQuickReplyPlatformQQ || !exactRequest ||
            !MFPlatformAuthenticatedRequest(request, state,
                                            @"publish-live-display-v1") ||
            !MFPlatformIsBoolean(request[@"rebindComplete"]) ||
            ![request[@"rebindComplete"] boolValue] ||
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
                                             error:&liveError];
        if (result == nil) {
            NSLog(@"[MeiFlow] live-display-server event=rejected platform=%@ revision=%llu reason=%ld identityLogged=0 avatarBytesLogged=0",
                  state.platformIdentifier,
                  (unsigned long long)revision, (long)liveError.code);
            return MFPlatformRetainedReply(
                MFPlatformResponse(@"rejected", state, @{}),
                MFPlatformQuickReplyMaximumWireBytes);
        }
        state.latestSnapshot = result.snapshot;
        if (result.didChange) {
            MFPlatformPostSnapshot(state);
        }
        NSLog(@"[MeiFlow] live-display-server event=accepted platform=%@ revision=%llu incoming=%lu mapped=%lu clear=%d changed=%d idempotent=%d storeRead=0 storeWrite=0 storeOverlay=0 identityLogged=0 avatarBytesLogged=0",
              state.platformIdentifier, (unsigned long long)revision,
              (unsigned long)[request[@"items"] count],
              (unsigned long)result.mappings.count,
              [request[@"items"] count] == 0, result.didChange,
              result.idempotent);
        return MFPlatformRetainedReply(
            MFPlatformResponse(@"ok", state,
                @{@"mappings": result.mappings ?: @[]}),
            MFPlatformQuickReplyMaximumWireBytes);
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
        NSArray<NSDictionary<NSString *, id> *> *records =
            MFPlatformNormalizeRecords(request[@"records"], NULL);
        MFQuickReplySpringBoardStore *store =
            MFPlatformLegacyStoreForState(state);
        if (records == nil || store == nil) {
            return MFPlatformRetainedReply(
                MFPlatformResponse(@"rejected", state, @{}),
                MFPlatformQuickReplyMaximumControlBytes);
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
        NSDictionary *extra = hasCommand ? @{
            @"hasCommand": @YES,
            @"requestID": state.pendingRequestIdentifier,
            @"opaqueHandle": state.pendingOpaqueHandle,
            @"expiresAt": state.pendingExpiration
        } : @{@"hasCommand": @NO};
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
        [state.pendingExpiration timeIntervalSinceNow] > 0.0;
    if (!validAck) {
        return MFPlatformRetainedReply(
            MFPlatformResponse(@"rejected", state, @{}),
            MFPlatformQuickReplyMaximumControlBytes);
    }
    MFPlatformQuickReplyActivationCompletion completion =
        state.pendingCompletion;
    NSString *completedHandle = state.pendingOpaqueHandle;
    state.pendingRequestIdentifier = nil;
    state.pendingOpaqueHandle = nil;
    state.pendingExpiration = nil;
    state.pendingCompletion = nil;
    BOOL selectedUnreadCleared = !success ||
        MFPlatformApplyUnreadChanges(state, @[@{
            @"opaqueHandle": completedHandle ?: @"",
            @"hasUnread": @NO
        }]);
    NSLog(@"[MeiFlow] platform-quick-reply event=activation-ack platform=%@ success=%d selectedUnreadCleared=%d identityLogged=0 contentCaptured=0",
          state.platformIdentifier, success, selectedUnreadCleared);
    if (completion != nil) {
        dispatch_async(dispatch_get_main_queue(), ^{
            completion(requestID, YES, success, reasonCode);
        });
    }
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
    dispatch_async(MFPlatformClientQueue, ^{
        MFPlatformClientPrepareHandshakeAttempt(0);
    });
    NSLog(@"[MeiFlow] platform-quick-reply event=client-started platform=%@ protocol=1",
          MFPlatformClientIdentifier);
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
        MFPlatformClientPublishRecordsAttempt(normalized, completionCopy, 0);
    });
    return YES;
}

+ (BOOL)publishLiveDisplayItems:
        (NSArray<NSDictionary<NSString *, id> *> *)items
        revision:(uint64_t)revision
        completion:(MFPlatformQuickReplyLiveDisplayCompletion)completion {
    NSError *error = nil;
    NSArray<NSDictionary<NSString *, id> *> *normalized =
        MFQuickReplyNormalizeLiveDisplayItems(items, &error);
    if (completion == nil) {
        return NO;
    }
    MFPlatformQuickReplyLiveDisplayCompletion completionCopy =
        [completion copy];
    if (normalized == nil || revision == 0 || !MFPlatformClientStarted ||
        MFPlatformClientQueue == nil ||
        ![MFPlatformClientIdentifier isEqualToString:@"qq"]) {
        NSString *reason = normalized == nil ? @"normalization" :
            @"not-started";
        dispatch_async(dispatch_get_main_queue(), ^{
            completionCopy(NO, @[], reason);
        });
        return NO;
    }
    dispatch_async(MFPlatformClientQueue, ^{
        MFPlatformClientPublishLiveDisplayAttempt(
            normalized, revision, completionCopy, 0);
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
    if (state == nil || !MFPlatformIsUUID(state.generation) ||
        state.pendingRequestIdentifier.length > 0) {
        return nil;
    }
    BOOL found = NO;
    BOOL selected = NO;
    BOOL activationAvailable = YES;
    BOOL liveDisplay = [state.latestSnapshot[@"channel"]
        isEqualToString:MFQuickReplyLiveDisplayChannelIdentifier];
    for (NSDictionary *item in state.latestSnapshot[@"items"]) {
        if ([item[@"opaqueHandle"] isEqualToString:opaqueHandle]) {
            found = YES;
            selected = [item[@"selected"] boolValue];
            if (liveDisplay) {
                activationAvailable =
                    MFPlatformIsBoolean(item[@"activationAvailable"]) &&
                    [item[@"activationAvailable"] boolValue];
            }
            break;
        }
    }
    if (!found || selected || !activationAvailable) {
        return nil;
    }
    NSString *requestID = NSUUID.UUID.UUIDString;
    state.pendingRequestIdentifier = requestID;
    state.pendingOpaqueHandle = opaqueHandle;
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
    if ((! [bundleIdentifier isEqualToString:MFPlatformQQBundle] &&
         ![bundleIdentifier isEqualToString:MFPlatformDouyinBundle]) ||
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
    if ([state.latestSnapshot[@"channel"]
            isEqualToString:MFQuickReplyLiveDisplayChannelIdentifier]) {
        return NO;
    }
    MFQuickReplySpringBoardStore *store =
        MFPlatformLegacyStoreForState(state);
    if (state == nil || [store recordForOpaqueHandle:opaqueHandle] == nil) {
        return NO;
    }
    return MFPlatformApplyUnreadChanges(state, @[@{
        @"opaqueHandle": opaqueHandle,
        @"hasUnread": @(hasUnread)
    }]);
}

@end
