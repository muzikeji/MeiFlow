#import "MFQQBlacklistLivePreview.h"

#import "MFQuickReplyLimits.h"
#import "MFQuickReplyPlatform.h"

#include <stdint.h>
#include <string.h>

NSString * const MFQQBlacklistLivePreviewOperation =
    @"read-blacklist-live-preview-v1";

static BOOL MFQQBlacklistPreviewUUID(id value) {
    return [value isKindOfClass:NSString.class] &&
        [(NSString *)value length] == 36 &&
        [[NSUUID alloc] initWithUUIDString:value] != nil;
}

static BOOL MFQQBlacklistPreviewBoolean(id value) {
    return value != nil &&
        CFGetTypeID((__bridge CFTypeRef)value) == CFBooleanGetTypeID();
}

static BOOL MFQQBlacklistPreviewPseudonym(id value) {
    return [value isKindOfClass:NSData.class] &&
        [(NSData *)value length] == 32;
}

static BOOL MFQQBlacklistPreviewNickname(id value) {
    return [value isKindOfClass:NSString.class] &&
        [(NSString *)value length] <= 256 &&
        [(NSString *)value lengthOfBytesUsingEncoding:NSUTF8StringEncoding] <=
            1024 &&
        [(NSString *)value rangeOfCharacterFromSet:
            NSCharacterSet.controlCharacterSet].location == NSNotFound;
}

static BOOL MFQQBlacklistPreviewOrdinal(id value, uint32_t *ordinalOut) {
    if (![value isKindOfClass:NSNumber.class] ||
        MFQQBlacklistPreviewBoolean(value) ||
        CFNumberIsFloatType((__bridge CFNumberRef)value)) {
        return NO;
    }
    int64_t ordinal = -1;
    if (!CFNumberGetValue((__bridge CFNumberRef)value,
                          kCFNumberSInt64Type,
                          &ordinal) ||
        ordinal < 0 || (uint64_t)ordinal > UINT32_MAX) {
        return NO;
    }
    if (ordinalOut != NULL) {
        *ordinalOut = (uint32_t)ordinal;
    }
    return YES;
}

static BOOL MFQQBlacklistPreviewBlacklistIsValid(NSSet *blacklist) {
    if (![blacklist isKindOfClass:NSSet.class] ||
        blacklist.count > MFQuickReplySessionCountSafetyLimit) {
        return NO;
    }
    for (id value in blacklist) {
        if (!MFQQBlacklistPreviewPseudonym(value)) {
            return NO;
        }
    }
    return YES;
}

static NSComparisonResult MFQQBlacklistPreviewDataCompare(NSData *left,
                                                           NSData *right) {
    int result = memcmp(left.bytes, right.bytes, 32);
    return result < 0 ? NSOrderedAscending :
        (result > 0 ? NSOrderedDescending : NSOrderedSame);
}

static NSString *MFQQBlacklistPreviewDisplayCode(NSData *pseudonym) {
    if (!MFQQBlacklistPreviewPseudonym(pseudonym)) {
        return @"";
    }
    const uint8_t *bytes = pseudonym.bytes;
    return [NSString stringWithFormat:@"%02X%02X%02X%02X",
        bytes[0], bytes[1], bytes[2], bytes[3]];
}

NSDictionary<NSString *, id> *MFQQBlacklistLivePreviewRequest(
    NSString *pseudonymKeyID,
    NSSet<NSData *> *blacklistedPseudonyms
) {
    return MFQuickReplyBlacklistLivePreviewRequestForBundleIdentifier(
        @"com.tencent.mqq", pseudonymKeyID, blacklistedPseudonyms);
}

NSDictionary<NSString *, id> *
MFQuickReplyBlacklistLivePreviewRequestForBundleIdentifier(
    NSString *bundleIdentifier,
    NSString *pseudonymKeyID,
    NSSet<NSData *> *blacklistedPseudonyms
) {
    if (!MFQQBlacklistPreviewUUID(pseudonymKeyID) ||
        !MFQQBlacklistPreviewBlacklistIsValid(blacklistedPseudonyms)) {
        return nil;
    }
    // Every conversation platform keeps its blacklist by pseudonym (Douyin
    // since 425); the request names the platform its endpoint serves.
    MFQuickReplyPlatform quickReplyPlatform =
        MFQuickReplyPlatformFromBundleIdentifier(bundleIdentifier);
    if (quickReplyPlatform == MFQuickReplyPlatformUnknown) {
        return nil;
    }
    NSString *platform = MFQuickReplyPlatformIdentifier(quickReplyPlatform);
    NSArray<NSData *> *ordered = [blacklistedPseudonyms.allObjects
        sortedArrayUsingComparator:^NSComparisonResult(
            NSData *left, NSData *right) {
        return MFQQBlacklistPreviewDataCompare(left, right);
    }];
    return @{
        @"protocolVersion": @1,
        @"op": MFQQBlacklistLivePreviewOperation,
        @"platform": platform,
        @"bundleIdentifier": bundleIdentifier,
        @"pseudonymKeyID": [pseudonymKeyID copy],
        @"blacklistedPseudonyms": ordered
    };
}

static NSSet<NSString *> *MFQQBlacklistSnapshotItemKeys(void) {
    static NSSet<NSString *> *keys;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        keys = [NSSet setWithArray:@[
            @"opaqueHandle", @"stableSessionPseudonym", @"ordinal",
            @"avatarData", @"nickname", @"selected", @"hasUnread",
            @"activationAvailable"
        ]];
    });
    return keys;
}

static NSSet<NSString *> *MFQQBlacklistPreviewItemKeys(void) {
    static NSSet<NSString *> *keys;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        keys = [NSSet setWithArray:@[
            @"stableSessionPseudonym", @"avatarData", @"nickname",
            @"ordinal"
        ]];
    });
    return keys;
}

static BOOL MFQQBlacklistPreviewItemIsValid(
    NSDictionary<NSString *, id> *item,
    uint32_t *ordinalOut
) {
    if (![item isKindOfClass:NSDictionary.class] ||
        ![[NSSet setWithArray:item.allKeys]
            isEqualToSet:MFQQBlacklistPreviewItemKeys()] ||
        !MFQQBlacklistPreviewPseudonym(
            item[@"stableSessionPseudonym"]) ||
        ![item[@"avatarData"] isKindOfClass:NSData.class] ||
        [(NSData *)item[@"avatarData"] length] == 0 ||
        [(NSData *)item[@"avatarData"] length] >
            MFQuickReplyAvatarByteLimit ||
        !MFQQBlacklistPreviewNickname(item[@"nickname"]) ||
        !MFQQBlacklistPreviewOrdinal(item[@"ordinal"], ordinalOut)) {
        return NO;
    }
    return YES;
}

static NSArray<NSDictionary<NSString *, id> *> *
MFQQBlacklistPreviewValidateItems(
    id candidate,
    NSSet<NSData *> *blacklistedPseudonyms,
    BOOL requireEveryItemBlacklisted
) {
    if (![candidate isKindOfClass:NSArray.class] ||
        [(NSArray *)candidate count] >
            MFQuickReplySessionCountSafetyLimit ||
        !MFQQBlacklistPreviewBlacklistIsValid(blacklistedPseudonyms)) {
        return @[];
    }
    NSMutableArray<NSDictionary<NSString *, id> *> *result =
        [NSMutableArray arrayWithCapacity:[(NSArray *)candidate count]];
    NSMutableSet<NSData *> *seenPseudonyms = [NSMutableSet set];
    NSMutableSet<NSNumber *> *seenOrdinals = [NSMutableSet set];
    NSUInteger totalAvatarBytes = 0;
    for (id value in (NSArray *)candidate) {
        NSDictionary<NSString *, id> *item =
            [value isKindOfClass:NSDictionary.class] ? value : nil;
        uint32_t ordinal = 0;
        if (!MFQQBlacklistPreviewItemIsValid(item, &ordinal)) {
            return @[];
        }
        NSData *pseudonym = item[@"stableSessionPseudonym"];
        BOOL blacklisted =
            [blacklistedPseudonyms containsObject:pseudonym];
        if (requireEveryItemBlacklisted && !blacklisted) {
            return @[];
        }
        NSNumber *ordinalNumber = @(ordinal);
        if ([seenPseudonyms containsObject:pseudonym] ||
            [seenOrdinals containsObject:ordinalNumber] ||
            [(NSData *)item[@"avatarData"] length] >
                MFQuickReplyAggregateAvatarByteLimit - totalAvatarBytes) {
            return @[];
        }
        [seenPseudonyms addObject:pseudonym];
        [seenOrdinals addObject:ordinalNumber];
        totalAvatarBytes += [(NSData *)item[@"avatarData"] length];
        if (blacklisted) {
            [result addObject:@{
                @"stableSessionPseudonym": [pseudonym copy],
                @"avatarData": [item[@"avatarData"] copy],
                @"nickname": [item[@"nickname"] copy],
                @"ordinal": ordinalNumber
            }];
        }
    }
    [result sortUsingComparator:^NSComparisonResult(
        NSDictionary<NSString *, id> *left,
        NSDictionary<NSString *, id> *right) {
        return [left[@"ordinal"] compare:right[@"ordinal"]];
    }];
    return [result copy];
}

NSArray<NSDictionary<NSString *, id> *> *
MFQQBlacklistLivePreviewItemsFromSnapshot(
    NSDictionary<NSString *, id> *snapshot,
    NSString *expectedPseudonymKeyID,
    NSSet<NSData *> *blacklistedPseudonyms
) {
    NSSet *snapshotKeys = [NSSet setWithArray:@[
        @"channel", @"processGeneration", @"revision", @"rebindComplete",
        @"persistedInventoryComplete", @"pseudonymKeyID", @"items"
    ]];
    uint32_t unusedRevision = 0;
    if (![snapshot isKindOfClass:NSDictionary.class] ||
        ![[NSSet setWithArray:snapshot.allKeys]
            isEqualToSet:snapshotKeys] ||
        ![snapshot[@"channel"]
            isEqualToString:@"publish-live-display-v2"] ||
        !MFQQBlacklistPreviewUUID(snapshot[@"processGeneration"]) ||
        !MFQQBlacklistPreviewOrdinal(snapshot[@"revision"],
                                     &unusedRevision) ||
        unusedRevision == 0 ||
        !MFQQBlacklistPreviewBoolean(snapshot[@"rebindComplete"]) ||
        ![snapshot[@"rebindComplete"] boolValue] ||
        !MFQQBlacklistPreviewBoolean(
            snapshot[@"persistedInventoryComplete"]) ||
        !MFQQBlacklistPreviewUUID(expectedPseudonymKeyID) ||
        ![snapshot[@"pseudonymKeyID"]
            isEqualToString:expectedPseudonymKeyID] ||
        !MFQQBlacklistPreviewBlacklistIsValid(blacklistedPseudonyms)) {
        return @[];
    }

    id sourceItems = snapshot[@"items"];
    if (![sourceItems isKindOfClass:NSArray.class] ||
        [(NSArray *)sourceItems count] >
            MFQuickReplySessionCountSafetyLimit) {
        return @[];
    }
    NSMutableArray<NSDictionary<NSString *, id> *> *previewItems =
        [NSMutableArray array];
    NSMutableSet<NSData *> *seenPseudonyms = [NSMutableSet set];
    NSMutableSet<NSNumber *> *seenOrdinals = [NSMutableSet set];
    NSUInteger totalAvatarBytes = 0;
    for (id value in (NSArray *)sourceItems) {
        NSDictionary<NSString *, id> *item =
            [value isKindOfClass:NSDictionary.class] ? value : nil;
        uint32_t ordinal = 0;
        NSData *avatarData = item[@"avatarData"];
        NSData *pseudonym = item[@"stableSessionPseudonym"];
        if (item == nil ||
            ![[NSSet setWithArray:item.allKeys]
                isEqualToSet:MFQQBlacklistSnapshotItemKeys()] ||
            !MFQQBlacklistPreviewUUID(item[@"opaqueHandle"]) ||
            !MFQQBlacklistPreviewPseudonym(pseudonym) ||
            !MFQQBlacklistPreviewOrdinal(item[@"ordinal"], &ordinal) ||
            ![avatarData isKindOfClass:NSData.class] ||
            avatarData.length > MFQuickReplyAvatarByteLimit ||
            !MFQQBlacklistPreviewNickname(item[@"nickname"]) ||
            !MFQQBlacklistPreviewBoolean(item[@"selected"]) ||
            !MFQQBlacklistPreviewBoolean(item[@"hasUnread"]) ||
            !MFQQBlacklistPreviewBoolean(
                item[@"activationAvailable"]) ||
            [seenPseudonyms containsObject:pseudonym] ||
            [seenOrdinals containsObject:@(ordinal)] ||
            avatarData.length >
                MFQuickReplyAggregateAvatarByteLimit - totalAvatarBytes) {
            return @[];
        }
        [seenPseudonyms addObject:pseudonym];
        [seenOrdinals addObject:@(ordinal)];
        totalAvatarBytes += avatarData.length;
        if (avatarData.length > 0 && [blacklistedPseudonyms containsObject:pseudonym]) {
            [previewItems addObject:@{
                @"stableSessionPseudonym": [pseudonym copy],
                @"avatarData": [avatarData copy],
                @"nickname": [item[@"nickname"] copy],
                @"ordinal": @(ordinal)
            }];
        }
    }
    [previewItems sortUsingComparator:^NSComparisonResult(
        NSDictionary<NSString *, id> *left,
        NSDictionary<NSString *, id> *right) {
        return [left[@"ordinal"] compare:right[@"ordinal"]];
    }];
    return [previewItems copy];
}

NSArray<NSDictionary<NSString *, id> *> *
MFQQBlacklistLivePreviewItemsFromResponse(
    id response,
    NSString *expectedPseudonymKeyID,
    NSSet<NSData *> *blacklistedPseudonyms
) {
    NSDictionary *dictionary =
        [response isKindOfClass:NSDictionary.class] ? response : nil;
    NSSet *responseKeys = [NSSet setWithArray:@[
        @"protocolVersion", @"op", @"status", @"pseudonymKeyID", @"items"
    ]];
    if (dictionary == nil ||
        ![[NSSet setWithArray:dictionary.allKeys]
            isEqualToSet:responseKeys] ||
        ![dictionary[@"protocolVersion"] isEqual:@1] ||
        ![dictionary[@"op"]
            isEqualToString:MFQQBlacklistLivePreviewOperation] ||
        ![dictionary[@"status"] isEqualToString:@"ok"] ||
        !MFQQBlacklistPreviewUUID(expectedPseudonymKeyID) ||
        ![dictionary[@"pseudonymKeyID"]
            isEqualToString:expectedPseudonymKeyID]) {
        return @[];
    }
    return MFQQBlacklistPreviewValidateItems(
        dictionary[@"items"], blacklistedPseudonyms, YES);
}

NSArray<NSDictionary<NSString *, id> *> *
MFQQBlacklistSettingsRows(
    NSSet<NSData *> *blacklistedPseudonyms,
    NSArray<NSDictionary<NSString *, id> *> *previewItems
) {
    if (!MFQQBlacklistPreviewBlacklistIsValid(blacklistedPseudonyms)) {
        return @[];
    }
    NSArray *validatedPreview = MFQQBlacklistPreviewValidateItems(
        previewItems, blacklistedPseudonyms, YES);
    if (previewItems.count > 0 && validatedPreview.count == 0) {
        return @[];
    }
    NSMutableArray<NSDictionary<NSString *, id> *> *rows =
        [NSMutableArray arrayWithCapacity:blacklistedPseudonyms.count];
    NSMutableSet<NSData *> *resolved = [NSMutableSet set];
    for (NSDictionary<NSString *, id> *item in validatedPreview) {
        NSData *pseudonym = item[@"stableSessionPseudonym"];
        [rows addObject:@{
            @"stableSessionPseudonym": pseudonym,
            @"displayCode": MFQQBlacklistPreviewDisplayCode(pseudonym),
            @"avatarData": item[@"avatarData"],
            @"nickname": item[@"nickname"],
            @"liveDataAvailable": @YES
        }];
        [resolved addObject:pseudonym];
    }
    NSArray<NSData *> *unresolved = [[blacklistedPseudonyms
        objectsPassingTest:^BOOL(NSData *pseudonym, BOOL *stop) {
            (void)stop;
            return ![resolved containsObject:pseudonym];
        }].allObjects sortedArrayUsingComparator:^NSComparisonResult(
            NSData *left, NSData *right) {
        return MFQQBlacklistPreviewDataCompare(left, right);
    }];
    for (NSData *pseudonym in unresolved) {
        [rows addObject:@{
            @"stableSessionPseudonym": pseudonym,
            @"displayCode": MFQQBlacklistPreviewDisplayCode(pseudonym),
            @"avatarData": [NSData data],
            @"nickname": @"",
            @"liveDataAvailable": @NO
        }];
    }
    return [rows copy];
}
