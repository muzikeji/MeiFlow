#import "MFQuickReplyTransport.h"
#import "MFQuickReplyDockPreferences.h"
#import "MFPlatformQuickReplyTransport.h"
#import "MFQuickReplySpringBoardStore.h"

#import <CoreFoundation/CoreFoundation.h>
#import <dlfcn.h>
#include <math.h>

NSNotificationName const MFQuickReplySnapshotDidChangeNotification =
    @"com.xcode.meiflow.quickreply.snapshot.changed";
NSString * const MFQuickReplySnapshotUserInfoKey = @"snapshot";

NSString * const MFQuickReplyActivationReasonCompleted = @"completed";
NSString * const MFQuickReplyActivationReasonRejected = @"rejected";
NSString * const MFQuickReplyActivationReasonNotReady = @"not-ready";
NSString * const MFQuickReplyActivationReasonNativeFailed = @"native-failed";
NSString * const MFQuickReplyActivationReasonSettleFailed = @"settle-failed";
NSString * const MFQuickReplyActivationReasonTimedOut = @"timed-out";
NSString * const MFQuickReplyActivationReasonSuperseded = @"superseded";

static CFStringRef const MFQuickReplyPortName =
    CFSTR("com.xcode.meiflow.quickreply.ipc");
static CFStringRef const MFQuickReplyCommandNotificationName =
    CFSTR("com.xcode.meiflow.quickreply.command-available");
static const SInt32 MFQuickReplyProtocolMessageID = 1;
static const NSInteger MFQuickReplyProtocolVersion = 1;

static NSString * const MFQuickReplyWeChatBundleIdentifier =
    @"com.tencent.xin";
static NSString * const MFQuickReplyWeChatVersion = @"8.0.75";
static NSString * const MFQuickReplyWeChatBuild = @"8.0.75.33";
static NSString * const MFQuickReplyWeChatProcessName = @"WeChat";
static NSString * const MFQuickReplySpringBoardBundleIdentifier =
    @"com.apple.springboard";
static NSString * const MFQuickReplySpringBoardProcessName = @"SpringBoard";

static const NSUInteger MFQuickReplyMaximumSnapshotItemCount =
    MFQuickReplySessionCountSafetyLimit;
NSUInteger const MFQuickReplyMaximumAvatarBytes = MFQuickReplyAvatarByteLimit;
static const NSUInteger MFQuickReplyMaximumSnapshotAvatarBytes =
    MFQuickReplyAggregateAvatarByteLimit;
static const CFIndex MFQuickReplyMaximumWireBytes = 18 * 1024 * 1024;
static const CFIndex MFQuickReplyMaximumControlWireBytes = 16 * 1024;
static const NSTimeInterval MFQuickReplyMinimumActivationTTL = 0.50;
static const NSTimeInterval MFQuickReplyMaximumActivationTTL = 8.0;

static CFMessagePortRef MFQuickReplyServerPort;
static CFRunLoopSourceRef MFQuickReplyServerSource;
static BOOL MFQuickReplyServerStarted;
static NSString *MFQuickReplyServerClientGeneration;
static NSString *MFQuickReplyServerClientNonce;
static NSString *MFQuickReplyServerNonce;
static NSDictionary<NSString *, id> *MFQuickReplyServerLatestSnapshot;
static uint64_t MFQuickReplyServerLatestRevision;
static NSString *MFQuickReplyServerPendingRequestIdentifier;
static NSString *MFQuickReplyServerPendingOpaqueHandle;
static NSDate *MFQuickReplyServerPendingExpiration;
static MFQuickReplyServerActivationCompletion
    MFQuickReplyServerPendingCompletion;
static NSString *MFQuickReplyServerTerminalRequestIdentifier;
static BOOL MFQuickReplyServerTerminalSuccess;
static NSString *MFQuickReplyServerTerminalReasonCode;
static NSDate *MFQuickReplyServerTerminalExpiration;

static BOOL MFQuickReplyClientStarted;
static NSString *MFQuickReplyClientGeneration;
static NSString *MFQuickReplyClientNonce;
static NSString *MFQuickReplyClientServerNonce;
static MFQuickReplyClientActivationCommandHandler
    MFQuickReplyClientCommandHandlerBlock;
static dispatch_queue_t MFQuickReplyClientQueue;
static NSDictionary<NSString *, id> *MFQuickReplyClientLatestSnapshot;
static NSString *MFQuickReplyClientActiveRequestIdentifier;
static NSString *MFQuickReplyClientTerminalRequestIdentifier;
static BOOL MFQuickReplyClientTerminalSuccess;
static NSString *MFQuickReplyClientTerminalReasonCode;
static NSDate *MFQuickReplyClientTerminalExpiration;
static void *MFQuickReplyLibSandyHandle;
static BOOL MFQuickReplyClientProfileApplied;
// Profile application is deliberately tracked separately from the transport
// state lock. Dynamic loader/profile code may execute constructors or call
// back into injected code; it must never run while MFQuickReplyTransport.class
// is synchronized.
static BOOL MFQuickReplyClientProfileApplying;
static NSUInteger MFQuickReplyClientTransportFailureCount;

typedef int (*MFQuickReplyLibSandyApplyProfileFunction)(const char *profileName);

#pragma mark - Strict value validation

static BOOL MFQuickReplyDictionaryHasExactlyKeys(
    NSDictionary<NSString *, id> *dictionary,
    NSArray<NSString *> *keys
) {
    if (![dictionary isKindOfClass:NSDictionary.class] ||
        dictionary.count != keys.count) {
        return NO;
    }
    for (id candidateKey in dictionary.allKeys) {
        if (![candidateKey isKindOfClass:NSString.class]) {
            return NO;
        }
    }
    for (NSString *key in keys) {
        if (dictionary[key] == nil) {
            return NO;
        }
    }
    return YES;
}

static BOOL MFQuickReplyIsBoolean(id value) {
    return value != nil &&
        CFGetTypeID((__bridge CFTypeRef)value) == CFBooleanGetTypeID();
}

static BOOL MFQuickReplyReadNonnegativeInteger(id value,
                                                uint64_t *result) {
    if (![value isKindOfClass:NSNumber.class] ||
        MFQuickReplyIsBoolean(value)) {
        return NO;
    }
    CFNumberRef number = (__bridge CFNumberRef)value;
    CFNumberType type = CFNumberGetType(number);
    if (type == kCFNumberFloat32Type || type == kCFNumberFloat64Type ||
        type == kCFNumberFloatType || type == kCFNumberDoubleType ||
        type == kCFNumberCGFloatType) {
        return NO;
    }
    int64_t signedValue = 0;
    if (!CFNumberGetValue(number, kCFNumberSInt64Type, &signedValue) ||
        signedValue < 0) {
        return NO;
    }
    if (result != NULL) {
        *result = (uint64_t)signedValue;
    }
    return YES;
}

static BOOL MFQuickReplyIsUUIDString(id value) {
    if (![value isKindOfClass:NSString.class] ||
        [(NSString *)value length] != 36) {
        return NO;
    }
    return [[NSUUID alloc] initWithUUIDString:value] != nil;
}

static BOOL MFQuickReplyIsOpaqueHandle(id value) {
    if (![value isKindOfClass:NSString.class]) {
        return NO;
    }
    NSString *string = value;
    if (string.length == 0 || string.length > 160 ||
        [string lengthOfBytesUsingEncoding:NSUTF8StringEncoding] > 192) {
        return NO;
    }
    NSData *ascii = [string dataUsingEncoding:NSASCIIStringEncoding];
    if (ascii.length != string.length) {
        return NO;
    }
    const unsigned char *bytes = ascii.bytes;
    for (NSUInteger index = 0; index < ascii.length; index += 1) {
        if (bytes[index] < 0x21 || bytes[index] > 0x7e) {
            return NO;
        }
    }
    return YES;
}

static BOOL MFQuickReplyIsAllowedReasonCode(id value) {
    if (![value isKindOfClass:NSString.class]) {
        return NO;
    }
    static NSSet<NSString *> *allowedCodes;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        allowedCodes = [NSSet setWithArray:@[
            MFQuickReplyActivationReasonCompleted,
            MFQuickReplyActivationReasonRejected,
            MFQuickReplyActivationReasonNotReady,
            MFQuickReplyActivationReasonNativeFailed,
            MFQuickReplyActivationReasonSettleFailed,
            MFQuickReplyActivationReasonTimedOut,
            MFQuickReplyActivationReasonSuperseded
        ]];
    });
    return [allowedCodes containsObject:value];
}

static BOOL MFQuickReplyIsProtocolVersion(id value) {
    uint64_t version = 0;
    return MFQuickReplyReadNonnegativeInteger(value, &version) &&
        version == (uint64_t)MFQuickReplyProtocolVersion;
}

static NSArray<NSDictionary<NSString *, id> *> *
MFQuickReplyNormalizedSnapshotItems(id candidate) {
    if (![candidate isKindOfClass:NSArray.class] ||
        [(NSArray *)candidate count] > MFQuickReplyMaximumSnapshotItemCount) {
        return nil;
    }

    NSMutableArray<NSDictionary<NSString *, id> *> *items =
        [NSMutableArray arrayWithCapacity:[(NSArray *)candidate count]];
    NSMutableSet<NSString *> *handles = [NSMutableSet set];
    NSUInteger selectedCount = 0;
    NSUInteger totalAvatarBytes = 0;
    for (id object in (NSArray *)candidate) {
        if (![object isKindOfClass:NSDictionary.class]) {
            return nil;
        }
        NSDictionary<NSString *, id> *item = object;
        if (!MFQuickReplyDictionaryHasExactlyKeys(item, @[
                @"opaqueHandle", @"avatarData", @"activationCount",
                @"firstObservedSequence", @"selected"
            ])) {
            return nil;
        }
        NSString *handle = item[@"opaqueHandle"];
        NSData *avatarData = item[@"avatarData"];
        uint64_t activationCount = 0;
        uint64_t firstObservedSequence = 0;
        if (!MFQuickReplyIsOpaqueHandle(handle) ||
            [handles containsObject:handle] ||
            ![avatarData isKindOfClass:NSData.class] ||
            avatarData.length == 0 ||
            avatarData.length > MFQuickReplyMaximumAvatarBytes ||
            !MFQuickReplyReadNonnegativeInteger(item[@"activationCount"],
                                                 &activationCount) ||
            !MFQuickReplyReadNonnegativeInteger(
                item[@"firstObservedSequence"],
                &firstObservedSequence
            ) ||
            !MFQuickReplyIsBoolean(item[@"selected"])) {
            return nil;
        }
        if (avatarData.length >
                MFQuickReplyMaximumSnapshotAvatarBytes - totalAvatarBytes) {
            return nil;
        }
        totalAvatarBytes += avatarData.length;
        BOOL selected = [item[@"selected"] boolValue];
        selectedCount += selected ? 1 : 0;
        if (selectedCount > 1) {
            return nil;
        }
        [handles addObject:handle];
        [items addObject:@{
            @"opaqueHandle": [handle copy],
            @"avatarData": [avatarData copy],
            @"activationCount": @(activationCount),
            @"firstObservedSequence": @(firstObservedSequence),
            @"selected": @(selected)
        }];
    }
    return [items copy];
}

static NSArray<NSDictionary<NSString *, id> *> *
MFQuickReplyNormalizedUnreadStateChanges(id candidate) {
    if (![candidate isKindOfClass:NSArray.class] ||
        [(NSArray *)candidate count] == 0 ||
        [(NSArray *)candidate count] > MFQuickReplyMaximumSnapshotItemCount) {
        return nil;
    }
    NSMutableArray<NSDictionary<NSString *, id> *> *changes =
        [NSMutableArray arrayWithCapacity:[(NSArray *)candidate count]];
    NSMutableSet<NSString *> *handles = [NSMutableSet set];
    for (id object in (NSArray *)candidate) {
        if (![object isKindOfClass:NSDictionary.class] ||
            !MFQuickReplyDictionaryHasExactlyKeys(object, @[
                @"opaqueHandle", @"hasUnread"
            ])) {
            return nil;
        }
        NSDictionary<NSString *, id> *change = object;
        NSString *handle = change[@"opaqueHandle"];
        id unreadValue = change[@"hasUnread"];
        if (!MFQuickReplyIsUUIDString(handle) ||
            [handles containsObject:handle] ||
            !MFQuickReplyIsBoolean(unreadValue)) {
            return nil;
        }
        [handles addObject:handle];
        BOOL hasUnread = [unreadValue boolValue];
        [changes addObject:@{
            @"opaqueHandle": [handle copy],
            @"hasUnread": @(hasUnread)
        }];
    }
    return [changes copy];
}

static BOOL MFQuickReplyIsBoundedText(
    id value,
    BOOL allowEmpty,
    NSUInteger maximumCharacters,
    NSUInteger maximumBytes
) {
    return [value isKindOfClass:NSString.class] &&
        (allowEmpty || [(NSString *)value length] > 0) &&
        [(NSString *)value length] <= maximumCharacters &&
        [(NSString *)value lengthOfBytesUsingEncoding:NSUTF8StringEncoding] <=
            maximumBytes &&
        [(NSString *)value rangeOfCharacterFromSet:
            NSCharacterSet.controlCharacterSet].location == NSNotFound;
}

static NSArray<NSDictionary<NSString *, id> *> *
MFQuickReplyNormalizedRebindRecords(id candidate) {
    if (![candidate isKindOfClass:NSArray.class] ||
        [(NSArray *)candidate count] == 0 ||
        [(NSArray *)candidate count] > MFQuickReplyMaximumSnapshotItemCount) {
        return nil;
    }
    NSMutableArray<NSDictionary<NSString *, id> *> *records =
        [NSMutableArray arrayWithCapacity:[(NSArray *)candidate count]];
    NSMutableSet<NSString *> *recordIDs = [NSMutableSet set];
    NSMutableSet<NSString *> *usernames = [NSMutableSet set];
    NSUInteger totalAvatarBytes = 0;
    for (id object in (NSArray *)candidate) {
        if (![object isKindOfClass:NSDictionary.class]) {
            return nil;
        }
        NSDictionary<NSString *, id> *record = object;
        if (!MFQuickReplyDictionaryHasExactlyKeys(record, @[
                @"clientRecordID", @"internalUsername", @"nickname",
                @"avatarData", @"activationCount", @"hasUnread",
                @"unreadStateKnown"
            ])) {
            return nil;
        }
        NSString *recordID = record[@"clientRecordID"];
        NSString *username = record[@"internalUsername"];
        NSString *nickname = record[@"nickname"];
        NSData *avatarData = record[@"avatarData"];
        uint64_t activationCount = 0;
        if (!MFQuickReplyIsUUIDString(recordID) ||
            [recordIDs containsObject:recordID] ||
            !MFQuickReplyIsBoundedText(username, NO, 256, 512) ||
            [usernames containsObject:username] ||
            !MFQuickReplyIsBoundedText(nickname, YES, 256, 1024) ||
            ![avatarData isKindOfClass:NSData.class] ||
            avatarData.length == 0 ||
            avatarData.length > MFQuickReplyMaximumAvatarBytes ||
            !MFQuickReplyReadNonnegativeInteger(
                record[@"activationCount"],
                &activationCount
            ) || !MFQuickReplyIsBoolean(record[@"hasUnread"]) ||
            !MFQuickReplyIsBoolean(record[@"unreadStateKnown"]) ||
            avatarData.length >
                MFQuickReplyMaximumSnapshotAvatarBytes - totalAvatarBytes) {
            return nil;
        }
        totalAvatarBytes += avatarData.length;
        [recordIDs addObject:recordID];
        [usernames addObject:username];
        [records addObject:@{
            @"clientRecordID": [recordID copy],
            @"internalUsername": [username copy],
            @"nickname": [nickname copy],
            @"avatarData": [avatarData copy],
            @"activationCount": @(activationCount),
            @"hasUnread": @([record[@"hasUnread"] boolValue]),
            @"unreadStateKnown": @([record[@"unreadStateKnown"] boolValue])
        }];
    }
    return [records copy];
}

static NSArray<NSDictionary<NSString *, id> *> *
MFQuickReplySnapshotItemsForSpringBoardRecords(
    NSArray<MFQuickReplySpringBoardRecord *> *records
) {
    NSMutableArray<NSDictionary<NSString *, id> *> *items =
        [NSMutableArray arrayWithCapacity:records.count];
    for (MFQuickReplySpringBoardRecord *record in records) {
        [items addObject:@{
            @"opaqueHandle": record.opaqueHandle,
            @"avatarData": record.avatarData,
            @"activationCount": @(record.activationCount),
            @"firstObservedSequence": @(record.createdOrder),
            @"selected": @NO,
            @"hasUnread": @(record.hasUnread)
        }];
    }
    return [items copy];
}

static NSArray<NSDictionary<NSString *, id> *> *
MFQuickReplySnapshotItemsOverlayingStoredUnread(
    NSArray<NSDictionary<NSString *, id> *> *items,
    MFQuickReplySpringBoardStore *store
) {
    NSMutableArray<NSDictionary<NSString *, id> *> *values =
        [NSMutableArray arrayWithCapacity:items.count];
    for (NSDictionary<NSString *, id> *item in items ?: @[]) {
        NSString *handle = [item[@"opaqueHandle"]
            isKindOfClass:NSString.class] ? item[@"opaqueHandle"] : @"";
        MFQuickReplySpringBoardRecord *record =
            [store recordForOpaqueHandle:handle];
        NSMutableDictionary<NSString *, id> *value = [item mutableCopy];
        // C logical operators yield `int`. Box a typed BOOL explicitly so the
        // authenticated UI boundary receives CFBoolean, not CFNumber.
        BOOL hasUnread = record != nil && record.hasUnread;
        value[@"hasUnread"] = @(hasUnread);
        [values addObject:[value copy]];
    }
    return [values copy];
}

static NSData *MFQuickReplyEncodePropertyList(NSDictionary<NSString *, id> *value,
                                               CFIndex maximumBytes) {
    NSError *error = nil;
    NSData *data = [NSPropertyListSerialization
        dataWithPropertyList:value
                      format:NSPropertyListBinaryFormat_v1_0
                     options:0
                       error:&error];
    if (error != nil || data.length == 0 || data.length > (NSUInteger)maximumBytes) {
        return nil;
    }
    return data;
}

static NSDictionary<NSString *, id> *MFQuickReplyDecodePropertyList(
    CFDataRef data,
    CFIndex maximumBytes
) {
    if (data == NULL || CFDataGetLength(data) <= 0 ||
        CFDataGetLength(data) > maximumBytes) {
        return nil;
    }
    NSError *error = nil;
    id value = [NSPropertyListSerialization
        propertyListWithData:(__bridge NSData *)data
                     options:NSPropertyListImmutable
                      format:NULL
                       error:&error];
    if (error != nil || ![value isKindOfClass:NSDictionary.class]) {
        return nil;
    }
    return value;
}

static CFDataRef MFQuickReplyCreateReplyWithLimit(
    NSDictionary<NSString *, id> *dictionary,
    CFIndex maximumBytes
) {
    NSData *data = MFQuickReplyEncodePropertyList(
        dictionary,
        maximumBytes
    );
    return data == nil ? NULL : CFBridgingRetain(data);
}

static CFDataRef MFQuickReplyCreateReply(
    NSDictionary<NSString *, id> *dictionary
) {
    return MFQuickReplyCreateReplyWithLimit(
        dictionary,
        MFQuickReplyMaximumControlWireBytes
    );
}

static NSDictionary<NSString *, id> *MFQuickReplyBasicResponse(
    NSString *status
) {
    return @{
        @"protocolVersion": @(MFQuickReplyProtocolVersion),
        @"status": status
    };
}

static NSDictionary<NSString *, id> *MFQuickReplyAuthenticatedResponse(
    NSString *status,
    NSDictionary<NSString *, id> *extras
) {
    NSMutableDictionary<NSString *, id> *response = [@{
        @"protocolVersion": @(MFQuickReplyProtocolVersion),
        @"status": status,
        @"processGeneration": MFQuickReplyServerClientGeneration ?: @"",
        @"clientNonce": MFQuickReplyServerClientNonce ?: @"",
        @"serverNonce": MFQuickReplyServerNonce ?: @""
    } mutableCopy];
    [response addEntriesFromDictionary:extras ?: @{}];
    return [response copy];
}

static BOOL MFQuickReplyServerAuthenticationMatches(
    NSDictionary<NSString *, id> *request
) {
    return MFQuickReplyServerClientGeneration.length > 0 &&
        MFQuickReplyServerClientNonce.length > 0 &&
        MFQuickReplyServerNonce.length > 0 &&
        [request[@"processGeneration"]
            isEqualToString:MFQuickReplyServerClientGeneration] &&
        [request[@"clientNonce"]
            isEqualToString:MFQuickReplyServerClientNonce] &&
        [request[@"serverNonce"]
            isEqualToString:MFQuickReplyServerNonce];
}

#pragma mark - SpringBoard server state

static void MFQuickReplyDeliverServerCompletion(
    MFQuickReplyServerActivationCompletion completion,
    NSString *requestIdentifier,
    BOOL acknowledged,
    BOOL success,
    NSString *reasonCode
) {
    if (completion == nil || requestIdentifier.length == 0) {
        return;
    }
    dispatch_async(dispatch_get_main_queue(), ^{
        completion(requestIdentifier, acknowledged, success, reasonCode);
    });
}

static void MFQuickReplyPostSnapshot(
    NSDictionary<NSString *, id> *snapshot
) {
    if (snapshot == nil) {
        return;
    }
    dispatch_async(dispatch_get_main_queue(), ^{
        [[NSNotificationCenter defaultCenter]
            postNotificationName:MFQuickReplySnapshotDidChangeNotification
                          object:MFQuickReplyTransport.class
                        userInfo:@{
                            MFQuickReplySnapshotUserInfoKey: snapshot
                        }];
    });
}

static void MFQuickReplyExpirePendingActivationIfNeeded(void) {
    MFQuickReplyServerActivationCompletion completion = nil;
    NSString *requestIdentifier = nil;
    @synchronized (MFQuickReplyTransport.class) {
        if (MFQuickReplyServerPendingRequestIdentifier.length == 0 ||
            [MFQuickReplyServerPendingExpiration
                timeIntervalSinceNow] > 0.0) {
            return;
        }
        completion = MFQuickReplyServerPendingCompletion;
        requestIdentifier = MFQuickReplyServerPendingRequestIdentifier;
        MFQuickReplyServerPendingCompletion = nil;
        MFQuickReplyServerPendingRequestIdentifier = nil;
        MFQuickReplyServerPendingOpaqueHandle = nil;
        MFQuickReplyServerPendingExpiration = nil;
    }
    NSLog(@"[MeiFlow] quick-reply-transport event=activation-expired");
    MFQuickReplyDeliverServerCompletion(
        completion,
        requestIdentifier,
        NO,
        NO,
        MFQuickReplyActivationReasonTimedOut
    );
}

static BOOL MFQuickReplyServerValidateAuthenticatedEnvelope(
    NSDictionary<NSString *, id> *request,
    NSArray<NSString *> *exactKeys,
    NSString *operation
) {
    if (!MFQuickReplyDictionaryHasExactlyKeys(request, exactKeys) ||
        !MFQuickReplyIsProtocolVersion(request[@"protocolVersion"]) ||
        ![request[@"operation"] isKindOfClass:NSString.class] ||
        ![request[@"operation"] isEqualToString:operation] ||
        !MFQuickReplyIsUUIDString(request[@"processGeneration"]) ||
        !MFQuickReplyIsUUIDString(request[@"clientNonce"]) ||
        !MFQuickReplyIsUUIDString(request[@"serverNonce"])) {
        return NO;
    }
    @synchronized (MFQuickReplyTransport.class) {
        return MFQuickReplyServerAuthenticationMatches(request);
    }
}

static CFDataRef MFQuickReplyHandleHello(
    NSDictionary<NSString *, id> *request
) {
    NSArray<NSString *> *keys = @[
        @"protocolVersion", @"operation", @"bundleIdentifier",
        @"bundleVersion", @"bundleBuild", @"processGeneration",
        @"clientNonce"
    ];
    if (!MFQuickReplyDictionaryHasExactlyKeys(request, keys) ||
        !MFQuickReplyIsProtocolVersion(request[@"protocolVersion"]) ||
        ![request[@"operation"] isEqualToString:@"hello"] ||
        ![request[@"bundleIdentifier"]
            isEqualToString:MFQuickReplyWeChatBundleIdentifier] ||
        ![request[@"bundleVersion"]
            isEqualToString:MFQuickReplyWeChatVersion] ||
        ![request[@"bundleBuild"]
            isEqualToString:MFQuickReplyWeChatBuild] ||
        !MFQuickReplyIsUUIDString(request[@"processGeneration"]) ||
        !MFQuickReplyIsUUIDString(request[@"clientNonce"])) {
        return MFQuickReplyCreateReply(MFQuickReplyBasicResponse(@"invalid"));
    }

    NSString *generation = request[@"processGeneration"];
    NSString *clientNonce = request[@"clientNonce"];
    MFQuickReplyServerActivationCompletion supersededCompletion = nil;
    NSString *supersededRequestIdentifier = nil;
    NSDictionary<NSString *, id> *clearedSnapshot = nil;
    BOOL replaced = NO;
    @synchronized (MFQuickReplyTransport.class) {
        BOOL sameSession =
            [generation isEqualToString:MFQuickReplyServerClientGeneration] &&
            [clientNonce isEqualToString:MFQuickReplyServerClientNonce] &&
            MFQuickReplyServerNonce.length > 0;
        if (!sameSession) {
            replaced = MFQuickReplyServerClientGeneration.length > 0;
            supersededCompletion = MFQuickReplyServerPendingCompletion;
            supersededRequestIdentifier =
                MFQuickReplyServerPendingRequestIdentifier;
            MFQuickReplyServerPendingCompletion = nil;
            MFQuickReplyServerPendingRequestIdentifier = nil;
            MFQuickReplyServerPendingOpaqueHandle = nil;
            MFQuickReplyServerPendingExpiration = nil;
            MFQuickReplyServerTerminalRequestIdentifier = nil;
            MFQuickReplyServerTerminalReasonCode = nil;
            MFQuickReplyServerTerminalExpiration = nil;
            MFQuickReplyServerClientGeneration = [generation copy];
            MFQuickReplyServerClientNonce = [clientNonce copy];
            MFQuickReplyServerNonce = NSUUID.UUID.UUIDString;
            MFQuickReplyServerLatestRevision = 0;
            clearedSnapshot = @{
                @"processGeneration": MFQuickReplyServerClientGeneration,
                @"revision": @0,
                @"rebindComplete": @NO,
                @"persistedInventoryComplete": @NO,
                @"items": @[]
            };
            MFQuickReplyServerLatestSnapshot = clearedSnapshot;
        }
    }
    if (supersededCompletion != nil) {
        MFQuickReplyDeliverServerCompletion(
            supersededCompletion,
            supersededRequestIdentifier,
            NO,
            NO,
            MFQuickReplyActivationReasonSuperseded
        );
    }
    if (clearedSnapshot != nil) {
        MFQuickReplyPostSnapshot(clearedSnapshot);
    }
    NSLog(@"[MeiFlow] quick-reply-transport event=hello-accepted replaced=%@",
          replaced ? @"yes" : @"no");
    @synchronized (MFQuickReplyTransport.class) {
        return MFQuickReplyCreateReply(@{
            @"protocolVersion": @(MFQuickReplyProtocolVersion),
            @"status": @"ok",
            @"processGeneration": MFQuickReplyServerClientGeneration,
            @"clientNonce": MFQuickReplyServerClientNonce,
            @"serverNonce": MFQuickReplyServerNonce
        });
    }
}

static CFDataRef MFQuickReplyHandleSnapshot(
    NSDictionary<NSString *, id> *request,
    CFIndex wireLength
) {
    NSArray<NSString *> *keys = @[
        @"protocolVersion", @"operation", @"processGeneration",
        @"clientNonce", @"serverNonce", @"revision", @"rebindComplete",
        @"items"
    ];
    if (wireLength > MFQuickReplyMaximumWireBytes ||
        !MFQuickReplyServerValidateAuthenticatedEnvelope(
            request,
            keys,
            @"snapshot"
        )) {
        return MFQuickReplyCreateReply(MFQuickReplyBasicResponse(@"session"));
    }
    uint64_t revision = 0;
    id rebindComplete = request[@"rebindComplete"];
    BOOL rebindCompleteValid =
        MFQuickReplyIsBoolean(rebindComplete);
    NSArray<NSDictionary<NSString *, id> *> *items =
        MFQuickReplyNormalizedSnapshotItems(request[@"items"]);
    if (!MFQuickReplyReadNonnegativeInteger(request[@"revision"], &revision) ||
        revision == 0 || items == nil || !rebindCompleteValid) {
        return MFQuickReplyCreateReply(MFQuickReplyBasicResponse(@"invalid"));
    }

    NSString *selectedHandle = nil;
    for (NSDictionary<NSString *, id> *item in items) {
        if ([item[@"selected"] boolValue]) {
            selectedHandle = item[@"opaqueHandle"];
            break;
        }
    }

    MFQuickReplySpringBoardStore *store =
        [MFQuickReplySpringBoardStore sharedStore];
    NSArray<NSDictionary<NSString *, id> *> *serverItems =
        MFQuickReplySnapshotItemsOverlayingStoredUnread(items, store);
    NSDictionary<NSString *, id> *acceptedSnapshot = nil;
    BOOL selectedHandleChanged = NO;
    @synchronized (MFQuickReplyTransport.class) {
        if (revision <= MFQuickReplyServerLatestRevision) {
            return MFQuickReplyCreateReply(
                MFQuickReplyAuthenticatedResponse(@"stale", @{})
            );
        }
        NSString *previousSelectedHandle = nil;
        NSArray *previousItems =
            [MFQuickReplyServerLatestSnapshot[@"items"]
                isKindOfClass:NSArray.class] ?
                MFQuickReplyServerLatestSnapshot[@"items"] : @[];
        for (NSDictionary<NSString *, id> *item in previousItems) {
            if ([item[@"selected"] boolValue]) {
                previousSelectedHandle = item[@"opaqueHandle"];
                break;
            }
        }
        selectedHandleChanged = selectedHandle.length > 0 &&
            ![selectedHandle isEqualToString:previousSelectedHandle];
        acceptedSnapshot = @{
            @"processGeneration": MFQuickReplyServerClientGeneration,
            @"revision": @(revision),
            @"rebindComplete": rebindComplete,
            @"items": serverItems
        };
        MFQuickReplyServerLatestRevision = revision;
        MFQuickReplyServerLatestSnapshot = acceptedSnapshot;
    }
    NSMutableDictionary<NSString *, NSNumber *> *activationCounts =
        [NSMutableDictionary dictionaryWithCapacity:items.count];
    for (NSDictionary<NSString *, id> *item in items) {
        activationCounts[item[@"opaqueHandle"]] = item[@"activationCount"];
    }
    NSError *activityStoreError = nil;
    BOOL activityPersisted = [store
        mergeActivationCountsByOpaqueHandle:activationCounts
        error:&activityStoreError];
    NSError *unreadStoreError = nil;
    BOOL unreadCleared = !selectedHandleChanged ||
        [store setUnreadState:NO
             forOpaqueHandle:selectedHandle
                       error:&unreadStoreError];
    if (selectedHandleChanged && unreadCleared) {
        serverItems = MFQuickReplySnapshotItemsOverlayingStoredUnread(
            items,
            store
        );
        acceptedSnapshot = @{
            @"processGeneration": request[@"processGeneration"],
            @"revision": @(revision),
            @"rebindComplete": rebindComplete,
            @"items": serverItems
        };
        @synchronized (MFQuickReplyTransport.class) {
            if (revision == MFQuickReplyServerLatestRevision &&
                [request[@"processGeneration"] isEqualToString:
                    MFQuickReplyServerClientGeneration]) {
                MFQuickReplyServerLatestSnapshot = acceptedSnapshot;
            }
        }
    }
    MFQuickReplyPostSnapshot(acceptedSnapshot);
    NSLog(@"[MeiFlow] quick-reply-transport event=snapshot-accepted revision=%llu items=%lu bytes=%ld activityPersisted=%d activityStoreReason=%ld selectedUnreadCleared=%d unreadStoreReason=%ld",
          (unsigned long long)revision,
          (unsigned long)items.count,
          (long)wireLength,
          activityPersisted,
          (long)activityStoreError.code,
          selectedHandleChanged && unreadCleared,
          (long)unreadStoreError.code);
    @synchronized (MFQuickReplyTransport.class) {
        return MFQuickReplyCreateReply(
            MFQuickReplyAuthenticatedResponse(@"ok", @{
                @"acceptedRevision": @(revision)
            })
        );
    }
}

static CFDataRef MFQuickReplyHandleRebind(
    NSDictionary<NSString *, id> *request,
    CFIndex wireLength
) {
    NSArray<NSString *> *keys = @[
        @"protocolVersion", @"operation", @"processGeneration",
        @"clientNonce", @"serverNonce", @"records"
    ];
    if (wireLength > MFQuickReplyMaximumWireBytes ||
        !MFQuickReplyServerValidateAuthenticatedEnvelope(
            request,
            keys,
            @"rebind"
        )) {
        return MFQuickReplyCreateReply(MFQuickReplyBasicResponse(@"session"));
    }
    NSArray<NSDictionary<NSString *, id> *> *records =
        MFQuickReplyNormalizedRebindRecords(request[@"records"]);
    if (records == nil) {
        return MFQuickReplyCreateReply(MFQuickReplyBasicResponse(@"invalid"));
    }
    NSMutableArray<NSDictionary<NSString *, id> *> *storeValues =
        [NSMutableArray arrayWithCapacity:records.count];
    NSMutableDictionary<NSString *, NSString *> *recordIDByUsername =
        [NSMutableDictionary dictionaryWithCapacity:records.count];
    for (NSDictionary<NSString *, id> *record in records) {
        NSString *username = record[@"internalUsername"];
        recordIDByUsername[username] = record[@"clientRecordID"];
        [storeValues addObject:@{
            @"internalUsername": username,
            @"nickname": record[@"nickname"],
            @"avatarData": record[@"avatarData"],
            @"activationCount": record[@"activationCount"],
            @"hasUnread": record[@"hasUnread"],
            @"unreadStateKnown": record[@"unreadStateKnown"]
        }];
    }
    NSError *storeError = nil;
    MFQuickReplySpringBoardStore *store =
        [MFQuickReplySpringBoardStore sharedStore];
    NSSet<NSString *> *blacklistedHandles =
        MFQuickReplyDockLoadBlacklistedHandles();
    NSArray<MFQuickReplySpringBoardRecord *> *accepted =
        [store replaceValues:storeValues
     preservingOpaqueHandles:blacklistedHandles
                       error:&storeError];
    if (accepted == nil || storeError != nil) {
        NSLog(@"[MeiFlow] quick-reply-transport event=rebind-store-rejected count=%lu reason=%ld identityLogged=0 nicknameLogged=0 avatarBytesLogged=0",
              (unsigned long)records.count, (long)storeError.code);
        return MFQuickReplyCreateReply(
            MFQuickReplyAuthenticatedResponse(@"rejected", @{})
        );
    }
    NSMutableArray<NSDictionary<NSString *, id> *> *mappings =
        [NSMutableArray arrayWithCapacity:accepted.count];
    for (MFQuickReplySpringBoardRecord *record in accepted) {
        NSString *recordID = recordIDByUsername[record.internalUsername];
        if (recordID.length == 0) {
            continue;
        }
        [mappings addObject:@{
            @"clientRecordID": recordID,
            @"opaqueHandle": record.opaqueHandle,
            @"activationCount": @(record.activationCount),
            @"firstObservedSequence": @(record.createdOrder)
        }];
    }
    NSDictionary<NSString *, id> *persistedSnapshot = nil;
    @synchronized (MFQuickReplyTransport.class) {
        persistedSnapshot = @{
            @"processGeneration": MFQuickReplyServerClientGeneration ?: @"",
            @"revision": @0,
            @"rebindComplete": @NO,
            @"persistedInventoryComplete": @YES,
            @"items": MFQuickReplySnapshotItemsForSpringBoardRecords(
                store.records
            )
        };
        MFQuickReplyServerLatestSnapshot = persistedSnapshot;
    }
    MFQuickReplyPostSnapshot(persistedSnapshot);
    NSLog(@"[MeiFlow] quick-reply-transport event=rebind-accepted requested=%lu mapped=%lu persisted=%lu identityLogged=0 nicknameLogged=0 avatarBytesLogged=0",
          (unsigned long)records.count, (unsigned long)mappings.count,
          (unsigned long)store.records.count);
    @synchronized (MFQuickReplyTransport.class) {
        return MFQuickReplyCreateReplyWithLimit(
            MFQuickReplyAuthenticatedResponse(@"ok", @{
                @"mappings": [mappings copy]
            }),
            MFQuickReplyMaximumWireBytes
        );
    }
}

static CFDataRef MFQuickReplyHandleUnreadStateUpdate(
    NSDictionary<NSString *, id> *request,
    CFIndex wireLength
) {
    NSArray<NSString *> *keys = @[
        @"protocolVersion", @"operation", @"processGeneration",
        @"clientNonce", @"serverNonce", @"changes"
    ];
    if (wireLength > MFQuickReplyMaximumWireBytes ||
        !MFQuickReplyServerValidateAuthenticatedEnvelope(
            request,
            keys,
            @"unread-update"
        )) {
        return MFQuickReplyCreateReply(MFQuickReplyBasicResponse(@"session"));
    }
    NSArray<NSDictionary<NSString *, id> *> *changes =
        MFQuickReplyNormalizedUnreadStateChanges(request[@"changes"]);
    if (changes == nil) {
        return MFQuickReplyCreateReply(
            MFQuickReplyAuthenticatedResponse(@"rejected", @{})
        );
    }

    NSMutableSet<NSString *> *currentHandles = [NSMutableSet set];
    @synchronized (MFQuickReplyTransport.class) {
        NSDictionary<NSString *, id> *current =
            MFQuickReplyServerLatestSnapshot;
        NSArray *items = [current[@"items"] isKindOfClass:NSArray.class] ?
            current[@"items"] : nil;
        if (![current[@"rebindComplete"] boolValue] || items == nil) {
            return MFQuickReplyCreateReply(
                MFQuickReplyAuthenticatedResponse(@"rejected", @{})
            );
        }
        for (NSDictionary<NSString *, id> *item in items) {
            NSString *handle = [item[@"opaqueHandle"]
                isKindOfClass:NSString.class] ?
                    item[@"opaqueHandle"] : @"";
            if (handle.length > 0) {
                [currentHandles addObject:handle];
            }
        }
    }

    NSMutableDictionary<NSString *, NSNumber *> *unreadStates =
        [NSMutableDictionary dictionaryWithCapacity:changes.count];
    for (NSDictionary<NSString *, id> *change in changes) {
        NSString *handle = change[@"opaqueHandle"];
        if (![currentHandles containsObject:handle]) {
            return MFQuickReplyCreateReply(
                MFQuickReplyAuthenticatedResponse(@"rejected", @{})
            );
        }
        unreadStates[handle] = change[@"hasUnread"];
    }

    MFQuickReplySpringBoardStore *store =
        [MFQuickReplySpringBoardStore sharedStore];
    NSError *storeError = nil;
    if (![store setUnreadStatesByOpaqueHandle:unreadStates
                                         error:&storeError]) {
        NSLog(@"[MeiFlow] quick-reply-unread-delta event=store-rejected requested=%lu reason=%ld identityLogged=0 contentCaptured=0",
              (unsigned long)changes.count,
              (long)storeError.code);
        return MFQuickReplyCreateReply(
            MFQuickReplyAuthenticatedResponse(@"rejected", @{})
        );
    }

    NSDictionary<NSString *, id> *updatedSnapshot = nil;
    @synchronized (MFQuickReplyTransport.class) {
        NSDictionary<NSString *, id> *current =
            MFQuickReplyServerLatestSnapshot;
        NSArray<NSDictionary<NSString *, id> *> *items =
            [current[@"items"] isKindOfClass:NSArray.class] ?
                current[@"items"] : nil;
        if (current != nil && items != nil &&
            [current[@"rebindComplete"] boolValue]) {
            NSMutableDictionary<NSString *, id> *value =
                [current mutableCopy];
            value[@"items"] =
                MFQuickReplySnapshotItemsOverlayingStoredUnread(items, store);
            updatedSnapshot = [value copy];
            MFQuickReplyServerLatestSnapshot = updatedSnapshot;
        }
    }
    if (updatedSnapshot == nil) {
        return MFQuickReplyCreateReply(
            MFQuickReplyAuthenticatedResponse(@"rejected", @{})
        );
    }
    MFQuickReplyPostSnapshot(updatedSnapshot);
    NSLog(@"[MeiFlow] quick-reply-unread-delta event=accepted requested=%lu snapshotRepublished=1 identityLogged=0 contentCaptured=0",
          (unsigned long)changes.count);
    @synchronized (MFQuickReplyTransport.class) {
        return MFQuickReplyCreateReply(
            MFQuickReplyAuthenticatedResponse(@"ok", @{
                @"acceptedCount": @(changes.count)
            })
        );
    }
}

static CFDataRef MFQuickReplyHandleFetchCommand(
    NSDictionary<NSString *, id> *request
) {
    NSArray<NSString *> *keys = @[
        @"protocolVersion", @"operation", @"processGeneration",
        @"clientNonce", @"serverNonce"
    ];
    if (!MFQuickReplyServerValidateAuthenticatedEnvelope(
            request,
            keys,
            @"fetch-command"
        )) {
        return MFQuickReplyCreateReply(MFQuickReplyBasicResponse(@"session"));
    }
    MFQuickReplyExpirePendingActivationIfNeeded();
    @synchronized (MFQuickReplyTransport.class) {
        if (MFQuickReplyServerPendingRequestIdentifier.length == 0) {
            return MFQuickReplyCreateReply(
                MFQuickReplyAuthenticatedResponse(@"ok", @{
                    @"hasCommand": @NO
                })
            );
        }
        return MFQuickReplyCreateReply(
            MFQuickReplyAuthenticatedResponse(@"ok", @{
                @"hasCommand": @YES,
                @"requestID": MFQuickReplyServerPendingRequestIdentifier,
                @"opaqueHandle": MFQuickReplyServerPendingOpaqueHandle,
                @"expiresAt": MFQuickReplyServerPendingExpiration
            })
        );
    }
}

static CFDataRef MFQuickReplyHandleAcknowledgement(
    NSDictionary<NSString *, id> *request
) {
    NSArray<NSString *> *keys = @[
        @"protocolVersion", @"operation", @"processGeneration",
        @"clientNonce", @"serverNonce", @"requestID", @"success",
        @"reasonCode"
    ];
    if (!MFQuickReplyServerValidateAuthenticatedEnvelope(
            request,
            keys,
            @"ack"
        ) ||
        !MFQuickReplyIsUUIDString(request[@"requestID"]) ||
        !MFQuickReplyIsBoolean(request[@"success"]) ||
        !MFQuickReplyIsAllowedReasonCode(request[@"reasonCode"])) {
        return MFQuickReplyCreateReply(MFQuickReplyBasicResponse(@"session"));
    }
    BOOL success = [request[@"success"] boolValue];
    NSString *reasonCode = request[@"reasonCode"];
    if ((success && ![reasonCode
            isEqualToString:MFQuickReplyActivationReasonCompleted]) ||
        (!success && [reasonCode
            isEqualToString:MFQuickReplyActivationReasonCompleted])) {
        return MFQuickReplyCreateReply(MFQuickReplyBasicResponse(@"invalid"));
    }

    MFQuickReplyExpirePendingActivationIfNeeded();
    MFQuickReplyServerActivationCompletion completion = nil;
    NSString *requestIdentifier = nil;
    NSString *acknowledgedOpaqueHandle = nil;
    BOOL duplicateTerminalAcknowledgement = NO;
    @synchronized (MFQuickReplyTransport.class) {
        BOOL terminalFresh =
            MFQuickReplyServerTerminalRequestIdentifier.length > 0 &&
            [MFQuickReplyServerTerminalExpiration timeIntervalSinceNow] > 0.0;
        if (terminalFresh &&
            [request[@"requestID"] isEqualToString:
                MFQuickReplyServerTerminalRequestIdentifier] &&
            success == MFQuickReplyServerTerminalSuccess &&
            [reasonCode isEqualToString:
                MFQuickReplyServerTerminalReasonCode]) {
            duplicateTerminalAcknowledgement = YES;
        }
        if (duplicateTerminalAcknowledgement) {
            return MFQuickReplyCreateReply(
                MFQuickReplyAuthenticatedResponse(@"ok", @{
                    @"acknowledged": @YES
                })
            );
        }
        if (![request[@"requestID"]
                isEqualToString:MFQuickReplyServerPendingRequestIdentifier]) {
            return MFQuickReplyCreateReply(
                MFQuickReplyAuthenticatedResponse(@"stale", @{})
            );
        }
        completion = MFQuickReplyServerPendingCompletion;
        requestIdentifier = MFQuickReplyServerPendingRequestIdentifier;
        acknowledgedOpaqueHandle = MFQuickReplyServerPendingOpaqueHandle;
        NSDate *terminalExpiration =
            [MFQuickReplyServerPendingExpiration
                dateByAddingTimeInterval:1.0];
        MFQuickReplyServerTerminalRequestIdentifier =
            [requestIdentifier copy];
        MFQuickReplyServerTerminalSuccess = success;
        MFQuickReplyServerTerminalReasonCode = [reasonCode copy];
        MFQuickReplyServerTerminalExpiration = terminalExpiration;
        MFQuickReplyServerPendingCompletion = nil;
        MFQuickReplyServerPendingRequestIdentifier = nil;
        MFQuickReplyServerPendingOpaqueHandle = nil;
        MFQuickReplyServerPendingExpiration = nil;
    }
    MFQuickReplyDeliverServerCompletion(
        completion,
        requestIdentifier,
        YES,
        success,
        reasonCode
    );
    if (success && acknowledgedOpaqueHandle.length > 0) {
        [MFQuickReplyTransport
            setSpringBoardUnreadState:NO
            forOpaqueSessionHandle:acknowledgedOpaqueHandle];
    }
    NSLog(@"[MeiFlow] quick-reply-transport event=ack-accepted success=%@ reason=%@",
          success ? @"yes" : @"no",
          reasonCode);
    @synchronized (MFQuickReplyTransport.class) {
        return MFQuickReplyCreateReply(
            MFQuickReplyAuthenticatedResponse(@"ok", @{
                @"acknowledged": @YES
            })
        );
    }
}

static CFDataRef MFQuickReplyServerCallback(
    __unused CFMessagePortRef local,
    SInt32 messageID,
    CFDataRef data,
    __unused void *info
) {
    if (messageID >= 100 && messageID <= 103) {
        return [MFPlatformQuickReplyTransport
            handleSpringBoardMessageID:messageID
                                 data:data];
    }
    if (messageID != MFQuickReplyProtocolMessageID || data == NULL ||
        CFDataGetLength(data) <= 0 ||
        CFDataGetLength(data) > MFQuickReplyMaximumWireBytes) {
        return MFQuickReplyCreateReply(MFQuickReplyBasicResponse(@"invalid"));
    }
    NSDictionary<NSString *, id> *request = MFQuickReplyDecodePropertyList(
        data,
        MFQuickReplyMaximumWireBytes
    );
    NSString *operation = [request[@"operation"]
        isKindOfClass:NSString.class] ? request[@"operation"] : nil;
    if (request == nil || operation.length == 0) {
        return MFQuickReplyCreateReply(MFQuickReplyBasicResponse(@"invalid"));
    }
    if ([operation isEqualToString:@"hello"]) {
        if (CFDataGetLength(data) > MFQuickReplyMaximumControlWireBytes) {
            return MFQuickReplyCreateReply(
                MFQuickReplyBasicResponse(@"invalid")
            );
        }
        return MFQuickReplyHandleHello(request);
    }
    if ([operation isEqualToString:@"snapshot"]) {
        return MFQuickReplyHandleSnapshot(request, CFDataGetLength(data));
    }
    if ([operation isEqualToString:@"rebind"]) {
        return MFQuickReplyHandleRebind(request, CFDataGetLength(data));
    }
    if ([operation isEqualToString:@"unread-update"]) {
        return MFQuickReplyHandleUnreadStateUpdate(
            request,
            CFDataGetLength(data)
        );
    }
    if (CFDataGetLength(data) > MFQuickReplyMaximumControlWireBytes) {
        return MFQuickReplyCreateReply(MFQuickReplyBasicResponse(@"invalid"));
    }
    if ([operation isEqualToString:@"fetch-command"]) {
        return MFQuickReplyHandleFetchCommand(request);
    }
    if ([operation isEqualToString:@"ack"]) {
        return MFQuickReplyHandleAcknowledgement(request);
    }
    return MFQuickReplyCreateReply(MFQuickReplyBasicResponse(@"invalid"));
}

#pragma mark - WeChat request-only client

static BOOL MFQuickReplyIsExactWeChatProcess(void) {
    NSDictionary<NSString *, id> *info = NSBundle.mainBundle.infoDictionary;
    return [NSBundle.mainBundle.bundleIdentifier
                isEqualToString:MFQuickReplyWeChatBundleIdentifier] &&
        [NSProcessInfo.processInfo.processName
                isEqualToString:MFQuickReplyWeChatProcessName] &&
        [info[@"CFBundleShortVersionString"]
                isEqual:MFQuickReplyWeChatVersion] &&
        [info[@"CFBundleVersion"] isEqual:MFQuickReplyWeChatBuild];
}

static BOOL MFQuickReplyIsSpringBoardProcess(void) {
    return [NSBundle.mainBundle.bundleIdentifier
                isEqualToString:MFQuickReplySpringBoardBundleIdentifier] &&
        [NSProcessInfo.processInfo.processName
                isEqualToString:MFQuickReplySpringBoardProcessName];
}

static BOOL MFQuickReplyShouldLogClientFailure(NSUInteger count) {
    return count <= 3 || (count & (count - 1)) == 0;
}

static void MFQuickReplyRecordClientFailure(NSString *stage,
                                             NSInteger status) {
    MFQuickReplyClientTransportFailureCount += 1;
    NSUInteger count = MFQuickReplyClientTransportFailureCount;
    if (MFQuickReplyShouldLogClientFailure(count)) {
        NSLog(@"[MeiFlow] quick-reply-transport event=client-failure stage=%@ status=%ld count=%lu",
              stage,
              (long)status,
              (unsigned long)count);
    }
}

static BOOL MFQuickReplyEnsureClientProfileApplied(void) {
    BOOL shouldApply = NO;
    @synchronized (MFQuickReplyTransport.class) {
        if (MFQuickReplyClientProfileApplied) {
            return YES;
        }
        if (MFQuickReplyClientProfileApplying) {
            // The client queue is serial in normal operation. A concurrent
            // retry must fail open to its caller and try again on a later
            // queued operation rather than wait while the loader is active.
            return NO;
        }
        if (!MFQuickReplyIsExactWeChatProcess()) {
            return NO;
        }
        MFQuickReplyClientProfileApplying = YES;
        shouldApply = YES;
    }

    if (!shouldApply) {
        return NO;
    }

    // Do not move this block under the transport lock. dlopen/dlsym and the
    // profile entrypoint can acquire dyld/libSandy locks and re-enter tweak
    // code, which previously allowed a loader-lock -> transport-lock cycle.
    void *loadedHandle = NULL;
    MFQuickReplyLibSandyApplyProfileFunction applyProfile = NULL;
    int result = -1;
    @synchronized (MFQuickReplyTransport.class) {
        loadedHandle = MFQuickReplyLibSandyHandle;
    }

    NSMutableArray<NSString *> *candidatePaths = [NSMutableArray array];
    if (loadedHandle == NULL) {
        Dl_info imageInfo = {0};
        if (dladdr((const void *)&MFQuickReplyEnsureClientProfileApplied,
                   &imageInfo) != 0 &&
            imageInfo.dli_fname != NULL) {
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
            loadedHandle = dlopen(
                path.fileSystemRepresentation,
                RTLD_NOW | RTLD_LOCAL
            );
            if (loadedHandle != NULL) {
                break;
            }
        }
    }
    applyProfile = loadedHandle == NULL ? NULL :
        (MFQuickReplyLibSandyApplyProfileFunction)dlsym(
            loadedHandle,
            "libSandy_applyProfile"
        );
    result = applyProfile == NULL ? -1 :
        applyProfile("MeiFlowQuickReply");
    BOOL applied = applyProfile != NULL && result == 0;

    @synchronized (MFQuickReplyTransport.class) {
        if (loadedHandle != NULL) {
            MFQuickReplyLibSandyHandle = loadedHandle;
        }
        MFQuickReplyClientProfileApplied = applied;
        MFQuickReplyClientProfileApplying = NO;
    }
    if (loadedHandle == NULL) {
        MFQuickReplyRecordClientFailure(@"libsandy-load", -1);
    } else if (applyProfile == NULL) {
        MFQuickReplyRecordClientFailure(@"libsandy-symbol", -1);
    } else if (!applied) {
        MFQuickReplyRecordClientFailure(@"libsandy-profile", result);
    } else {
        NSLog(@"[MeiFlow] quick-reply-transport event=client-profile-applied");
    }
    return applied;
}

static NSDictionary<NSString *, id> *MFQuickReplyClientSendRequestWithLimits(
    NSDictionary<NSString *, id> *request,
    CFIndex maximumRequestBytes,
    CFIndex maximumReplyBytes
) {
    NSData *payload = MFQuickReplyEncodePropertyList(request,
                                                      maximumRequestBytes);
    if (payload == nil) {
        MFQuickReplyRecordClientFailure(@"encode", -1);
        return nil;
    }
    CFMessagePortRef remote = CFMessagePortCreateRemote(
        kCFAllocatorDefault,
        MFQuickReplyPortName
    );
    if (remote == NULL) {
        MFQuickReplyRecordClientFailure(@"no-port", -1);
        return nil;
    }
    CFDataRef replyData = NULL;
    SInt32 status = CFMessagePortSendRequest(
        remote,
        MFQuickReplyProtocolMessageID,
        (__bridge CFDataRef)payload,
        0.50,
        0.75,
        kCFRunLoopDefaultMode,
        &replyData
    );
    CFRelease(remote);
    if (status != kCFMessagePortSuccess || replyData == NULL) {
        if (replyData != NULL) {
            CFRelease(replyData);
        }
        MFQuickReplyRecordClientFailure(@"send", status);
        return nil;
    }
    NSDictionary<NSString *, id> *reply = MFQuickReplyDecodePropertyList(
        replyData,
        maximumReplyBytes
    );
    CFRelease(replyData);
    if (reply == nil) {
        MFQuickReplyRecordClientFailure(@"decode", -1);
    }
    return reply;
}

static NSDictionary<NSString *, id> *MFQuickReplyClientSendRequest(
    NSDictionary<NSString *, id> *request,
    CFIndex maximumRequestBytes
) {
    return MFQuickReplyClientSendRequestWithLimits(
        request,
        maximumRequestBytes,
        MFQuickReplyMaximumControlWireBytes
    );
}

static BOOL MFQuickReplyClientResponseIsAuthenticated(
    NSDictionary<NSString *, id> *response,
    NSArray<NSString *> *exactKeys,
    NSString *status
) {
    NSString *generation = nil;
    NSString *clientNonce = nil;
    NSString *serverNonce = nil;
    @synchronized (MFQuickReplyTransport.class) {
        generation = MFQuickReplyClientGeneration;
        clientNonce = MFQuickReplyClientNonce;
        serverNonce = MFQuickReplyClientServerNonce;
    }
    generation = generation ?: @"";
    clientNonce = clientNonce ?: @"";
    serverNonce = serverNonce ?: @"";
    return MFQuickReplyDictionaryHasExactlyKeys(response, exactKeys) &&
        MFQuickReplyIsProtocolVersion(response[@"protocolVersion"]) &&
        [response[@"status"] isEqualToString:status] &&
        [response[@"processGeneration"] isEqualToString:generation] &&
        [response[@"clientNonce"] isEqualToString:clientNonce] &&
        [response[@"serverNonce"] isEqualToString:serverNonce];
}

static NSDictionary<NSString *, id> *MFQuickReplyClientAuthenticatedRequest(
    NSString *operation,
    NSDictionary<NSString *, id> *extras
) {
    NSMutableDictionary<NSString *, id> *request = nil;
    @synchronized (MFQuickReplyTransport.class) {
        if (MFQuickReplyClientGeneration.length == 0 ||
            MFQuickReplyClientNonce.length == 0 ||
            MFQuickReplyClientServerNonce.length == 0) {
            return nil;
        }
        request = [@{
            @"protocolVersion": @(MFQuickReplyProtocolVersion),
            @"operation": operation,
            @"processGeneration": MFQuickReplyClientGeneration,
            @"clientNonce": MFQuickReplyClientNonce,
            @"serverNonce": MFQuickReplyClientServerNonce
        } mutableCopy];
    }
    [request addEntriesFromDictionary:extras ?: @{}];
    return [request copy];
}

static BOOL MFQuickReplyClientEnsureHandshake(void) {
    if (!MFQuickReplyEnsureClientProfileApplied()) {
        return NO;
    }
    @synchronized (MFQuickReplyTransport.class) {
        if (MFQuickReplyClientServerNonce.length > 0) {
            return YES;
        }
    }

    NSDictionary<NSString *, id> *info = NSBundle.mainBundle.infoDictionary;
    NSString *generation = nil;
    NSString *clientNonce = nil;
    @synchronized (MFQuickReplyTransport.class) {
        generation = MFQuickReplyClientGeneration;
        clientNonce = MFQuickReplyClientNonce;
    }
    NSDictionary<NSString *, id> *request = @{
        @"protocolVersion": @(MFQuickReplyProtocolVersion),
        @"operation": @"hello",
        @"bundleIdentifier": MFQuickReplyWeChatBundleIdentifier,
        @"bundleVersion": info[@"CFBundleShortVersionString"] ?: @"",
        @"bundleBuild": info[@"CFBundleVersion"] ?: @"",
        @"processGeneration": generation ?: @"",
        @"clientNonce": clientNonce ?: @""
    };
    NSDictionary<NSString *, id> *reply = MFQuickReplyClientSendRequest(
        request,
        MFQuickReplyMaximumControlWireBytes
    );
    NSArray<NSString *> *replyKeys = @[
        @"protocolVersion", @"status", @"processGeneration",
        @"clientNonce", @"serverNonce"
    ];
    if (!MFQuickReplyDictionaryHasExactlyKeys(reply, replyKeys) ||
        !MFQuickReplyIsProtocolVersion(reply[@"protocolVersion"]) ||
        ![reply[@"status"] isEqualToString:@"ok"] ||
        ![reply[@"processGeneration"] isEqualToString:generation] ||
        ![reply[@"clientNonce"] isEqualToString:clientNonce] ||
        !MFQuickReplyIsUUIDString(reply[@"serverNonce"])) {
        MFQuickReplyRecordClientFailure(@"hello", -1);
        return NO;
    }
    @synchronized (MFQuickReplyTransport.class) {
        if (![MFQuickReplyClientGeneration isEqualToString:generation] ||
            ![MFQuickReplyClientNonce isEqualToString:clientNonce]) {
            return NO;
        }
        MFQuickReplyClientServerNonce = [reply[@"serverNonce"] copy];
    }
    NSLog(@"[MeiFlow] quick-reply-transport event=client-handshake-complete");
    return YES;
}

static void MFQuickReplyClientInvalidateHandshake(void) {
    @synchronized (MFQuickReplyTransport.class) {
        MFQuickReplyClientServerNonce = nil;
    }
}

static BOOL MFQuickReplyResponseIndicatesSessionFailure(
    NSDictionary<NSString *, id> *response
) {
    return MFQuickReplyDictionaryHasExactlyKeys(
            response,
            @[@"protocolVersion", @"status"]
        ) &&
        MFQuickReplyIsProtocolVersion(response[@"protocolVersion"]) &&
        [response[@"status"] isEqualToString:@"session"];
}

static void MFQuickReplyClientPublishLatestSnapshot(void) {
    if (!MFQuickReplyClientEnsureHandshake()) {
        return;
    }
    NSDictionary<NSString *, id> *snapshot = nil;
    @synchronized (MFQuickReplyTransport.class) {
        snapshot = MFQuickReplyClientLatestSnapshot;
    }
    if (snapshot == nil) {
        return;
    }
    NSDictionary<NSString *, id> *(^makeRequest)(void) = ^{
        return MFQuickReplyClientAuthenticatedRequest(@"snapshot", @{
            @"revision": snapshot[@"revision"],
            @"rebindComplete": snapshot[@"rebindComplete"],
            @"items": snapshot[@"items"]
        });
    };
    NSDictionary<NSString *, id> *reply = MFQuickReplyClientSendRequest(
        makeRequest(),
        MFQuickReplyMaximumWireBytes
    );
    if (MFQuickReplyResponseIndicatesSessionFailure(reply)) {
        MFQuickReplyClientInvalidateHandshake();
        if (MFQuickReplyClientEnsureHandshake()) {
            reply = MFQuickReplyClientSendRequest(
                makeRequest(),
                MFQuickReplyMaximumWireBytes
            );
        }
    }
    NSArray<NSString *> *replyKeys = @[
        @"protocolVersion", @"status", @"processGeneration",
        @"clientNonce", @"serverNonce", @"acceptedRevision"
    ];
    uint64_t acceptedRevision = 0;
    if (!MFQuickReplyClientResponseIsAuthenticated(
            reply,
            replyKeys,
            @"ok"
        ) ||
        !MFQuickReplyReadNonnegativeInteger(
            reply[@"acceptedRevision"],
            &acceptedRevision
        ) ||
        acceptedRevision != [snapshot[@"revision"] unsignedLongLongValue]) {
        // A stale reply is benign when a newer queued snapshot won the race.
        if (![reply[@"status"] isEqualToString:@"stale"]) {
            MFQuickReplyRecordClientFailure(@"snapshot", -1);
        }
    }
}

static void MFQuickReplyClientPublishUnreadStateChanges(
    NSArray<NSDictionary<NSString *, id> *> *changes,
    MFQuickReplyClientUnreadUpdateCompletion completion
) {
    BOOL accepted = NO;
    if (MFQuickReplyClientEnsureHandshake()) {
        NSDictionary<NSString *, id> *(^makeRequest)(void) = ^{
            return MFQuickReplyClientAuthenticatedRequest(
                @"unread-update",
                @{@"changes": changes}
            );
        };
        NSDictionary<NSString *, id> *reply =
            MFQuickReplyClientSendRequest(
                makeRequest(),
                MFQuickReplyMaximumWireBytes
            );
        if (MFQuickReplyResponseIndicatesSessionFailure(reply)) {
            MFQuickReplyClientInvalidateHandshake();
            if (MFQuickReplyClientEnsureHandshake()) {
                reply = MFQuickReplyClientSendRequest(
                    makeRequest(),
                    MFQuickReplyMaximumWireBytes
                );
            }
        }
        NSArray<NSString *> *replyKeys = @[
            @"protocolVersion", @"status", @"processGeneration",
            @"clientNonce", @"serverNonce", @"acceptedCount"
        ];
        uint64_t acceptedCount = 0;
        accepted = MFQuickReplyClientResponseIsAuthenticated(
                reply,
                replyKeys,
                @"ok"
            ) &&
            MFQuickReplyReadNonnegativeInteger(
                reply[@"acceptedCount"],
                &acceptedCount
            ) &&
            acceptedCount == changes.count;
        if (!accepted && ![reply[@"status"] isEqualToString:@"rejected"]) {
            MFQuickReplyRecordClientFailure(@"unread-update", -1);
        }
    }
    dispatch_async(dispatch_get_main_queue(), ^{
        completion(accepted);
    });
}

static NSString *MFQuickReplyNormalizedClientReason(BOOL success,
                                                     NSString *reasonCode) {
    if (success) {
        return MFQuickReplyActivationReasonCompleted;
    }
    if (MFQuickReplyIsAllowedReasonCode(reasonCode) &&
        ![reasonCode isEqualToString:MFQuickReplyActivationReasonCompleted]) {
        return reasonCode;
    }
    return MFQuickReplyActivationReasonRejected;
}

static BOOL MFQuickReplyClientSendAcknowledgement(
    NSString *requestIdentifier,
    BOOL success,
    NSString *reasonCode
) {
    NSDictionary<NSString *, id> *request =
        MFQuickReplyClientAuthenticatedRequest(@"ack", @{
            @"requestID": requestIdentifier,
            @"success": @(success),
            @"reasonCode": reasonCode
        });
    if (request == nil) {
        return NO;
    }
    NSDictionary<NSString *, id> *reply = MFQuickReplyClientSendRequest(
        request,
        MFQuickReplyMaximumControlWireBytes
    );
    NSArray<NSString *> *replyKeys = @[
        @"protocolVersion", @"status", @"processGeneration",
        @"clientNonce", @"serverNonce", @"acknowledged"
    ];
    if (!MFQuickReplyClientResponseIsAuthenticated(reply, replyKeys, @"ok") ||
        !MFQuickReplyIsBoolean(reply[@"acknowledged"]) ||
        ![reply[@"acknowledged"] boolValue]) {
        MFQuickReplyRecordClientFailure(@"ack", -1);
        return NO;
    }
    return YES;
}

static void MFQuickReplyClientAttemptTerminalAcknowledgement(
    NSString *requestIdentifier,
    NSUInteger attempt
) {
    BOOL success = NO;
    NSString *reasonCode = nil;
    NSDate *expiration = nil;
    @synchronized (MFQuickReplyTransport.class) {
        if (![MFQuickReplyClientTerminalRequestIdentifier
                isEqualToString:requestIdentifier]) {
            return;
        }
        success = MFQuickReplyClientTerminalSuccess;
        reasonCode = MFQuickReplyClientTerminalReasonCode;
        expiration = MFQuickReplyClientTerminalExpiration;
    }
    if (reasonCode.length == 0 || [expiration timeIntervalSinceNow] <= 0.0) {
        @synchronized (MFQuickReplyTransport.class) {
            if ([MFQuickReplyClientActiveRequestIdentifier
                    isEqualToString:requestIdentifier]) {
                MFQuickReplyClientActiveRequestIdentifier = nil;
            }
        }
        return;
    }
    if (MFQuickReplyClientSendAcknowledgement(requestIdentifier,
                                               success,
                                               reasonCode)) {
        @synchronized (MFQuickReplyTransport.class) {
            if ([MFQuickReplyClientActiveRequestIdentifier
                    isEqualToString:requestIdentifier]) {
                MFQuickReplyClientActiveRequestIdentifier = nil;
            }
        }
        return;
    }
    if (attempt >= 3) {
        return;
    }
    NSTimeInterval delay = attempt == 1 ? 0.20 : 0.60;
    dispatch_after(dispatch_time(
        DISPATCH_TIME_NOW,
        (int64_t)(delay * NSEC_PER_SEC)),
        MFQuickReplyClientQueue, ^{
        MFQuickReplyClientAttemptTerminalAcknowledgement(
            requestIdentifier,
            attempt + 1
        );
    });
}

static void MFQuickReplyClientDeliverCommand(
    NSString *requestIdentifier,
    NSString *opaqueHandle,
    NSDate *expiresAt
) {
    MFQuickReplyClientActivationCommandHandler handler = nil;
    BOOL terminalReplay = NO;
    @synchronized (MFQuickReplyTransport.class) {
        terminalReplay = [MFQuickReplyClientTerminalRequestIdentifier
            isEqualToString:requestIdentifier] &&
            [MFQuickReplyClientTerminalExpiration timeIntervalSinceNow] > 0.0;
        if (terminalReplay) {
            handler = nil;
        } else {
        if (MFQuickReplyClientActiveRequestIdentifier.length > 0) {
            return;
        }
        MFQuickReplyClientActiveRequestIdentifier = [requestIdentifier copy];
        handler = MFQuickReplyClientCommandHandlerBlock;
        }
    }
    if (terminalReplay) {
        MFQuickReplyClientAttemptTerminalAcknowledgement(requestIdentifier, 1);
        return;
    }

    if (handler == nil || [expiresAt timeIntervalSinceNow] <= 0.0) {
        @synchronized (MFQuickReplyTransport.class) {
            if ([MFQuickReplyClientActiveRequestIdentifier
                    isEqualToString:requestIdentifier]) {
                MFQuickReplyClientActiveRequestIdentifier = nil;
            }
        }
        (void)MFQuickReplyClientSendAcknowledgement(
            requestIdentifier,
            NO,
            handler == nil ? MFQuickReplyActivationReasonNotReady :
                MFQuickReplyActivationReasonTimedOut
        );
        return;
    }

    NSObject *acknowledgementLock = [NSObject new];
    __block BOOL acknowledgementConsumed = NO;
    dispatch_async(dispatch_get_main_queue(), ^{
        if ([expiresAt timeIntervalSinceNow] <= 0.0) {
            dispatch_async(MFQuickReplyClientQueue, ^{
                @synchronized (MFQuickReplyTransport.class) {
                    if ([MFQuickReplyClientActiveRequestIdentifier
                            isEqualToString:requestIdentifier]) {
                        MFQuickReplyClientActiveRequestIdentifier = nil;
                    }
                }
                MFQuickReplyClientSendAcknowledgement(
                    requestIdentifier,
                    NO,
                    MFQuickReplyActivationReasonTimedOut
                );
            });
            return;
        }
        handler(opaqueHandle, ^(BOOL success, NSString *reasonCode) {
            @synchronized (acknowledgementLock) {
                if (acknowledgementConsumed) {
                    return;
                }
                acknowledgementConsumed = YES;
            }
            NSString *normalizedReason = MFQuickReplyNormalizedClientReason(
                success,
                reasonCode
            );
            dispatch_async(MFQuickReplyClientQueue, ^{
                @synchronized (MFQuickReplyTransport.class) {
                    if (![MFQuickReplyClientActiveRequestIdentifier
                            isEqualToString:requestIdentifier]) {
                        return;
                    }
                    MFQuickReplyClientTerminalRequestIdentifier =
                        [requestIdentifier copy];
                    MFQuickReplyClientTerminalSuccess = success;
                    MFQuickReplyClientTerminalReasonCode =
                        [normalizedReason copy];
                    MFQuickReplyClientTerminalExpiration = expiresAt;
                }
                MFQuickReplyClientAttemptTerminalAcknowledgement(
                    requestIdentifier,
                    1
                );
            });
        });
    });

    NSTimeInterval remaining = MAX(0.0, [expiresAt timeIntervalSinceNow]);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                 (int64_t)(remaining * NSEC_PER_SEC)),
                   MFQuickReplyClientQueue, ^{
        @synchronized (MFQuickReplyTransport.class) {
            if ([MFQuickReplyClientActiveRequestIdentifier
                    isEqualToString:requestIdentifier]) {
                MFQuickReplyClientActiveRequestIdentifier = nil;
            }
        }
    });
}

static void MFQuickReplyClientFetchCommand(void) {
    if (!MFQuickReplyClientEnsureHandshake()) {
        return;
    }
    NSDictionary<NSString *, id> *(^makeRequest)(void) = ^{
        return MFQuickReplyClientAuthenticatedRequest(@"fetch-command", @{});
    };
    NSDictionary<NSString *, id> *reply = MFQuickReplyClientSendRequest(
        makeRequest(),
        MFQuickReplyMaximumControlWireBytes
    );
    if (MFQuickReplyResponseIndicatesSessionFailure(reply)) {
        MFQuickReplyClientInvalidateHandshake();
        if (MFQuickReplyClientEnsureHandshake()) {
            reply = MFQuickReplyClientSendRequest(
                makeRequest(),
                MFQuickReplyMaximumControlWireBytes
            );
        }
    }
    NSArray<NSString *> *baseKeys = @[
        @"protocolVersion", @"status", @"processGeneration",
        @"clientNonce", @"serverNonce", @"hasCommand"
    ];
    NSArray<NSString *> *commandKeys = [baseKeys arrayByAddingObjectsFromArray:@[
        @"requestID", @"opaqueHandle", @"expiresAt"
    ]];
    BOOL baseShape = MFQuickReplyClientResponseIsAuthenticated(
        reply,
        baseKeys,
        @"ok"
    );
    BOOL commandShape = MFQuickReplyClientResponseIsAuthenticated(
        reply,
        commandKeys,
        @"ok"
    );
    if ((!baseShape && !commandShape) ||
        !MFQuickReplyIsBoolean(reply[@"hasCommand"])) {
        MFQuickReplyRecordClientFailure(@"fetch", -1);
        return;
    }
    BOOL hasCommand = [reply[@"hasCommand"] boolValue];
    if (!hasCommand) {
        if (!baseShape) {
            MFQuickReplyRecordClientFailure(@"fetch-shape", -1);
        }
        return;
    }
    if (!commandShape ||
        !MFQuickReplyIsUUIDString(reply[@"requestID"]) ||
        !MFQuickReplyIsOpaqueHandle(reply[@"opaqueHandle"]) ||
        ![reply[@"expiresAt"] isKindOfClass:NSDate.class] ||
        [reply[@"expiresAt"] timeIntervalSinceNow] <= 0.0 ||
        [reply[@"expiresAt"] timeIntervalSinceNow] >
            MFQuickReplyMaximumActivationTTL + 0.50) {
        MFQuickReplyRecordClientFailure(@"command", -1);
        return;
    }
    MFQuickReplyClientDeliverCommand(
        reply[@"requestID"],
        reply[@"opaqueHandle"],
        reply[@"expiresAt"]
    );
}

static void MFQuickReplyDarwinCommandCallback(
    __unused CFNotificationCenterRef center,
    __unused void *observer,
    __unused CFStringRef name,
    __unused const void *object,
    __unused CFDictionaryRef userInfo
) {
    dispatch_queue_t queue = nil;
    @synchronized (MFQuickReplyTransport.class) {
        queue = MFQuickReplyClientQueue;
    }
    if (queue != nil) {
        dispatch_async(queue, ^{
            MFQuickReplyClientFetchCommand();
        });
    }
}

#pragma mark - Public API

@implementation MFQuickReplyTransport

+ (BOOL)startSpringBoardServer {
    if (![NSThread isMainThread]) {
        __block BOOL started = NO;
        dispatch_sync(dispatch_get_main_queue(), ^{
            started = [self startSpringBoardServer];
        });
        return started;
    }
    if (!MFQuickReplyIsSpringBoardProcess()) {
        return NO;
    }
    @synchronized (self) {
        if (MFQuickReplyServerStarted) {
            return YES;
        }
        Boolean shouldFreeInfo = false;
        CFMessagePortContext context = {0, NULL, NULL, NULL, NULL};
        MFQuickReplyServerPort = CFMessagePortCreateLocal(
            kCFAllocatorDefault,
            MFQuickReplyPortName,
            MFQuickReplyServerCallback,
            &context,
            &shouldFreeInfo
        );
        if (MFQuickReplyServerPort == NULL) {
            NSLog(@"[MeiFlow] quick-reply-transport event=server-start-failed");
            return NO;
        }
        MFQuickReplyServerSource = CFMessagePortCreateRunLoopSource(
            kCFAllocatorDefault,
            MFQuickReplyServerPort,
            0
        );
        if (MFQuickReplyServerSource == NULL) {
            CFMessagePortInvalidate(MFQuickReplyServerPort);
            CFRelease(MFQuickReplyServerPort);
            MFQuickReplyServerPort = NULL;
            NSLog(@"[MeiFlow] quick-reply-transport event=server-source-failed");
            return NO;
        }
        CFRunLoopAddSource(
            CFRunLoopGetMain(),
            MFQuickReplyServerSource,
            kCFRunLoopCommonModes
        );
        MFQuickReplySpringBoardStore *store =
            [MFQuickReplySpringBoardStore sharedStore];
        [MFPlatformQuickReplyTransport startSpringBoardServerState];
        MFQuickReplyServerLatestSnapshot = @{
            @"processGeneration": @"",
            @"revision": @0,
            @"rebindComplete": @NO,
            @"persistedInventoryComplete": @YES,
            @"items": MFQuickReplySnapshotItemsForSpringBoardRecords(
                store.records
            )
        };
        MFQuickReplyServerStarted = YES;
    }
    NSLog(@"[MeiFlow] quick-reply-transport event=server-started protocol=1");
    return YES;
}

+ (BOOL)rebindClientRecords:
    (NSArray<NSDictionary<NSString *, id> *> *)records
                 completion:(MFQuickReplyClientRebindCompletion)completion {
    if (!MFQuickReplyIsExactWeChatProcess() || completion == nil) {
        return NO;
    }
    NSArray<NSDictionary<NSString *, id> *> *normalized =
        MFQuickReplyNormalizedRebindRecords(records);
    dispatch_queue_t queue = nil;
    @synchronized (self) {
        if (normalized == nil || !MFQuickReplyClientStarted ||
            MFQuickReplyClientQueue == nil) {
            return NO;
        }
        queue = MFQuickReplyClientQueue;
    }
    MFQuickReplyClientRebindCompletion completionCopy = [completion copy];
    dispatch_async(queue, ^{
        NSArray<NSDictionary<NSString *, id> *> *acceptedMappings = @[];
        if (MFQuickReplyClientEnsureHandshake()) {
            NSDictionary<NSString *, id> *(^makeRequest)(void) = ^{
                return MFQuickReplyClientAuthenticatedRequest(@"rebind", @{
                    @"records": normalized
                });
            };
            NSDictionary<NSString *, id> *reply =
                MFQuickReplyClientSendRequestWithLimits(
                    makeRequest(),
                    MFQuickReplyMaximumWireBytes,
                    MFQuickReplyMaximumWireBytes
                );
            if (MFQuickReplyResponseIndicatesSessionFailure(reply)) {
                MFQuickReplyClientInvalidateHandshake();
                if (MFQuickReplyClientEnsureHandshake()) {
                    reply = MFQuickReplyClientSendRequestWithLimits(
                        makeRequest(),
                        MFQuickReplyMaximumWireBytes,
                        MFQuickReplyMaximumWireBytes
                    );
                }
            }
            NSArray<NSString *> *replyKeys = @[
                @"protocolVersion", @"status", @"processGeneration",
                @"clientNonce", @"serverNonce", @"mappings"
            ];
            NSArray *mappings = reply[@"mappings"];
            NSMutableArray *validated = [NSMutableArray array];
            NSMutableSet<NSString *> *seenRecordIDs = [NSMutableSet set];
            NSMutableSet<NSString *> *seenHandles = [NSMutableSet set];
            BOOL valid = MFQuickReplyClientResponseIsAuthenticated(
                reply,
                replyKeys,
                @"ok"
            ) && [mappings isKindOfClass:NSArray.class] &&
                mappings.count == normalized.count;
            for (id object in valid ? mappings : @[]) {
                NSDictionary *mapping = [object isKindOfClass:NSDictionary.class]
                    ? object : nil;
                uint64_t activationCount = 0;
                uint64_t firstObservedSequence = 0;
                NSString *recordID = mapping[@"clientRecordID"];
                NSString *handle = mapping[@"opaqueHandle"];
                if (!MFQuickReplyDictionaryHasExactlyKeys(mapping, @[
                        @"clientRecordID", @"opaqueHandle",
                        @"activationCount", @"firstObservedSequence"
                    ]) || !MFQuickReplyIsUUIDString(recordID) ||
                    !MFQuickReplyIsOpaqueHandle(handle) ||
                    [seenRecordIDs containsObject:recordID] ||
                    [seenHandles containsObject:handle] ||
                    !MFQuickReplyReadNonnegativeInteger(
                        mapping[@"activationCount"],
                        &activationCount
                    ) || !MFQuickReplyReadNonnegativeInteger(
                        mapping[@"firstObservedSequence"],
                        &firstObservedSequence
                    ) || firstObservedSequence == 0) {
                    valid = NO;
                    break;
                }
                [seenRecordIDs addObject:recordID];
                [seenHandles addObject:handle];
                [validated addObject:@{
                    @"clientRecordID": recordID,
                    @"opaqueHandle": handle,
                    @"activationCount": @(activationCount),
                    @"firstObservedSequence": @(firstObservedSequence)
                }];
            }
            if (valid) {
                acceptedMappings = [validated copy];
            } else {
                MFQuickReplyRecordClientFailure(@"rebind", -1);
            }
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            completionCopy(acceptedMappings);
        });
    });
    return YES;
}

+ (BOOL)startWeChatClientWithProcessGeneration:
        (NSString *)processGeneration
                              commandHandler:
        (MFQuickReplyClientActivationCommandHandler)commandHandler {
    if (!MFQuickReplyIsExactWeChatProcess() ||
        !MFQuickReplyIsUUIDString(processGeneration) ||
        commandHandler == nil) {
        return NO;
    }
    @synchronized (self) {
        if (MFQuickReplyClientStarted) {
            if (![MFQuickReplyClientGeneration
                    isEqualToString:processGeneration]) {
                return NO;
            }
            MFQuickReplyClientCommandHandlerBlock = [commandHandler copy];
            return YES;
        }
        MFQuickReplyClientStarted = YES;
        MFQuickReplyClientGeneration = [processGeneration copy];
        MFQuickReplyClientNonce = NSUUID.UUID.UUIDString;
        MFQuickReplyClientCommandHandlerBlock = [commandHandler copy];
        MFQuickReplyClientQueue = dispatch_queue_create(
            "com.xcode.meiflow.quickreply.client",
            DISPATCH_QUEUE_SERIAL
        );
        MFQuickReplyClientTerminalRequestIdentifier = nil;
        MFQuickReplyClientTerminalReasonCode = nil;
        MFQuickReplyClientTerminalExpiration = nil;
    }
    CFNotificationCenterAddObserver(
        CFNotificationCenterGetDarwinNotifyCenter(),
        NULL,
        MFQuickReplyDarwinCommandCallback,
        MFQuickReplyCommandNotificationName,
        NULL,
        CFNotificationSuspensionBehaviorDeliverImmediately
    );
    dispatch_async(MFQuickReplyClientQueue, ^{
        MFQuickReplyClientEnsureHandshake();
    });
    NSLog(@"[MeiFlow] quick-reply-transport event=client-started protocol=1");
    return YES;
}

+ (BOOL)publishClientSnapshotItems:
        (NSArray<NSDictionary<NSString *,id> *> *)items
                              revision:(uint64_t)revision
                       rebindComplete:(BOOL)rebindComplete {
    if (!MFQuickReplyIsExactWeChatProcess() || revision == 0 ||
        revision > (uint64_t)INT64_MAX) {
        return NO;
    }
    NSArray<NSDictionary<NSString *, id> *> *normalizedItems =
        MFQuickReplyNormalizedSnapshotItems(items);
    if (normalizedItems == nil) {
        return NO;
    }
    NSDictionary<NSString *, id> *snapshot = @{
        @"revision": @(revision),
        @"rebindComplete": @(rebindComplete),
        @"items": normalizedItems
    };
    @synchronized (self) {
        if (!MFQuickReplyClientStarted || MFQuickReplyClientQueue == nil) {
            return NO;
        }
        uint64_t previousRevision =
            [MFQuickReplyClientLatestSnapshot[@"revision"]
                unsignedLongLongValue];
        if (revision <= previousRevision) {
            return NO;
        }
        MFQuickReplyClientLatestSnapshot = snapshot;
    }
    dispatch_async(MFQuickReplyClientQueue, ^{
        MFQuickReplyClientPublishLatestSnapshot();
    });
    return YES;
}

+ (BOOL)publishClientUnreadStateChanges:
        (NSArray<NSDictionary<NSString *, id> *> *)changes
                                  completion:
        (MFQuickReplyClientUnreadUpdateCompletion)completion {
    if (!MFQuickReplyIsExactWeChatProcess() || completion == nil) {
        return NO;
    }
    NSArray<NSDictionary<NSString *, id> *> *normalizedChanges =
        MFQuickReplyNormalizedUnreadStateChanges(changes);
    if (normalizedChanges == nil) {
        return NO;
    }
    MFQuickReplyClientUnreadUpdateCompletion completionCopy =
        [completion copy];
    @synchronized (self) {
        if (!MFQuickReplyClientStarted || MFQuickReplyClientQueue == nil) {
            return NO;
        }
    }
    dispatch_async(MFQuickReplyClientQueue, ^{
        MFQuickReplyClientPublishUnreadStateChanges(
            normalizedChanges,
            completionCopy
        );
    });
    return YES;
}

+ (NSString *)enqueueActivationForOpaqueSessionHandle:
        (NSString *)opaqueSessionHandle
                                                       timeToLive:
        (NSTimeInterval)timeToLive
                                                        completion:
        (MFQuickReplyServerActivationCompletion)completion {
    if (![NSThread isMainThread]) {
        __block NSString *requestIdentifier = nil;
        dispatch_sync(dispatch_get_main_queue(), ^{
            requestIdentifier = [self
                enqueueActivationForOpaqueSessionHandle:opaqueSessionHandle
                timeToLive:timeToLive
                completion:completion];
        });
        return requestIdentifier;
    }
    if (!MFQuickReplyIsSpringBoardProcess() ||
        !MFQuickReplyIsOpaqueHandle(opaqueSessionHandle) ||
        !isfinite(timeToLive) ||
        timeToLive < MFQuickReplyMinimumActivationTTL ||
        timeToLive > MFQuickReplyMaximumActivationTTL ||
        completion == nil) {
        return nil;
    }
    MFQuickReplyExpirePendingActivationIfNeeded();
    NSString *requestIdentifier = NSUUID.UUID.UUIDString;
    NSDate *expiration = [NSDate dateWithTimeIntervalSinceNow:timeToLive];
    @synchronized (self) {
        if (!MFQuickReplyServerStarted ||
            MFQuickReplyServerClientGeneration.length == 0 ||
            MFQuickReplyServerClientNonce.length == 0 ||
            MFQuickReplyServerNonce.length == 0 ||
            MFQuickReplyServerPendingRequestIdentifier.length > 0) {
            return nil;
        }
        BOOL found = NO;
        BOOL selected = NO;
        for (NSDictionary<NSString *, id> *item in
                MFQuickReplyServerLatestSnapshot[@"items"]) {
            if ([item[@"opaqueHandle"]
                    isEqualToString:opaqueSessionHandle]) {
                found = YES;
                selected = [item[@"selected"] boolValue];
                break;
            }
        }
        if (!found || selected) {
            return nil;
        }
        MFQuickReplyServerPendingRequestIdentifier = requestIdentifier;
        MFQuickReplyServerPendingOpaqueHandle = [opaqueSessionHandle copy];
        MFQuickReplyServerPendingExpiration = expiration;
        MFQuickReplyServerPendingCompletion = [completion copy];
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                 (int64_t)(timeToLive * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        MFQuickReplyExpirePendingActivationIfNeeded();
    });
    CFNotificationCenterPostNotification(
        CFNotificationCenterGetDarwinNotifyCenter(),
        MFQuickReplyCommandNotificationName,
        NULL,
        NULL,
        true
    );
    NSLog(@"[MeiFlow] quick-reply-transport event=activation-enqueued ttlMs=%ld",
          (long)llround(timeToLive * 1000.0));
    return requestIdentifier;
}

+ (BOOL)setSpringBoardUnreadState:(BOOL)hasUnread
           forOpaqueSessionHandle:(NSString *)opaqueSessionHandle {
    if (!MFQuickReplyIsSpringBoardProcess() ||
        !MFQuickReplyIsUUIDString(opaqueSessionHandle)) {
        return NO;
    }
    MFQuickReplySpringBoardStore *store =
        [MFQuickReplySpringBoardStore sharedStore];
    NSError *error = nil;
    BOOL stored = [store setUnreadState:hasUnread
                        forOpaqueHandle:opaqueSessionHandle
                                  error:&error];
    if (!stored) {
        NSLog(@"[MeiFlow] quick-reply-unread-state event=store-rejected hasUnread=%d reason=%ld identityLogged=0 contentCaptured=0",
              hasUnread,
              (long)error.code);
        return NO;
    }
    NSDictionary<NSString *, id> *updatedSnapshot = nil;
    @synchronized (self) {
        NSDictionary<NSString *, id> *current =
            MFQuickReplyServerLatestSnapshot;
        NSArray<NSDictionary<NSString *, id> *> *items =
            [current[@"items"] isKindOfClass:NSArray.class] ?
                current[@"items"] : nil;
        if (current != nil && items != nil) {
            NSMutableDictionary<NSString *, id> *value =
                [current mutableCopy];
            value[@"items"] =
                MFQuickReplySnapshotItemsOverlayingStoredUnread(items, store);
            updatedSnapshot = [value copy];
            MFQuickReplyServerLatestSnapshot = updatedSnapshot;
        }
    }
    if (updatedSnapshot != nil) {
        MFQuickReplyPostSnapshot(updatedSnapshot);
    }
    NSLog(@"[MeiFlow] quick-reply-unread-state event=updated hasUnread=%d snapshotRepublished=%d identityLogged=0 contentCaptured=0",
          hasUnread,
          updatedSnapshot != nil);
    return YES;
}

+ (NSDictionary<NSString *, id> *)latestSpringBoardSnapshotDictionary {
    @synchronized (self) {
        return [MFQuickReplyServerLatestSnapshot copy];
    }
}

@end
