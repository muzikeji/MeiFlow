#import "MFQuickReplyLiveDisplayState.h"

#import "MFQuickReplyLimits.h"

#include <stdint.h>

NSErrorDomain const MFQuickReplyLiveDisplayErrorDomain =
    @"com.xcode.meiflow.quick-reply.live-display";
NSString * const MFQuickReplyLiveDisplayChannelIdentifier =
    @"publish-live-display-v1";

static BOOL MFQuickReplyLiveDisplayIsUUID(id value) {
    return [value isKindOfClass:NSString.class] &&
        [(NSString *)value length] == 36 &&
        [[NSUUID alloc] initWithUUIDString:value] != nil;
}

static BOOL MFQuickReplyLiveDisplayIsBoolean(id value) {
    return value != nil &&
        CFGetTypeID((__bridge CFTypeRef)value) == CFBooleanGetTypeID();
}

static NSError *MFQuickReplyLiveDisplayError(
    MFQuickReplyLiveDisplayErrorCode code,
    NSString *description
) {
    return [NSError errorWithDomain:MFQuickReplyLiveDisplayErrorDomain
                               code:code
                           userInfo:@{
        NSLocalizedDescriptionKey: description ?: @"live display rejected"
    }];
}

static void MFQuickReplySetLiveDisplayError(
    NSError **error,
    MFQuickReplyLiveDisplayErrorCode code,
    NSString *description
) {
    if (error != NULL) {
        *error = MFQuickReplyLiveDisplayError(code, description);
    }
}

NSArray<NSDictionary<NSString *, id> *> *
MFQuickReplyNormalizeLiveDisplayItems(id candidate, NSError **error) {
    if (error != NULL) {
        *error = nil;
    }
    if (![candidate isKindOfClass:NSArray.class] ||
        [(NSArray *)candidate count] > MFQuickReplySessionCountSafetyLimit) {
        MFQuickReplySetLiveDisplayError(error,
            MFQuickReplyLiveDisplayErrorInvalidItemCount,
            @"items must be a bounded array");
        return nil;
    }

    NSSet<NSString *> *requiredKeys = [NSSet setWithArray:@[
        @"clientRecordID", @"ordinal", @"avatarData", @"selected",
        @"hasUnread", @"activationAvailable"
    ]];
    NSMutableArray<NSDictionary<NSString *, id> *> *normalized =
        [NSMutableArray arrayWithCapacity:[(NSArray *)candidate count]];
    NSMutableSet<NSString *> *recordIDs = [NSMutableSet set];
    NSMutableSet<NSNumber *> *ordinals = [NSMutableSet set];
    NSUInteger totalAvatarBytes = 0;
    NSUInteger selectedCount = 0;

    for (id value in (NSArray *)candidate) {
        NSDictionary<NSString *, id> *item =
            [value isKindOfClass:NSDictionary.class] ? value : nil;
        if (item == nil || item.count != requiredKeys.count ||
            ![[NSSet setWithArray:item.allKeys] isEqualToSet:requiredKeys]) {
            MFQuickReplySetLiveDisplayError(error,
                MFQuickReplyLiveDisplayErrorInvalidItemShape,
                @"live item keys must match the exact schema");
            return nil;
        }

        NSString *recordID = item[@"clientRecordID"];
        NSNumber *ordinalNumber = item[@"ordinal"];
        NSData *avatarData = item[@"avatarData"];
        if (!MFQuickReplyLiveDisplayIsUUID(recordID) ||
            ![ordinalNumber isKindOfClass:NSNumber.class] ||
            MFQuickReplyLiveDisplayIsBoolean(ordinalNumber) ||
            CFNumberIsFloatType((__bridge CFNumberRef)ordinalNumber) ||
            ![avatarData isKindOfClass:NSData.class] ||
            avatarData.length == 0 ||
            avatarData.length > MFQuickReplyAvatarByteLimit ||
            !MFQuickReplyLiveDisplayIsBoolean(item[@"selected"]) ||
            !MFQuickReplyLiveDisplayIsBoolean(item[@"hasUnread"]) ||
            !MFQuickReplyLiveDisplayIsBoolean(item[@"activationAvailable"])) {
            MFQuickReplySetLiveDisplayError(error,
                MFQuickReplyLiveDisplayErrorInvalidItemValue,
                @"live item contains an invalid value");
            return nil;
        }

        int64_t ordinal = -1;
        if (!CFNumberGetValue((__bridge CFNumberRef)ordinalNumber,
                              kCFNumberSInt64Type,
                              &ordinal) ||
            ordinal < 0 || (uint64_t)ordinal > UINT32_MAX) {
            MFQuickReplySetLiveDisplayError(error,
                MFQuickReplyLiveDisplayErrorInvalidItemValue,
                @"ordinal must be uint32");
            return nil;
        }
        NSNumber *normalizedOrdinal = @((uint32_t)ordinal);
        if ([recordIDs containsObject:recordID]) {
            MFQuickReplySetLiveDisplayError(error,
                MFQuickReplyLiveDisplayErrorDuplicateRecord,
                @"client record IDs must be unique");
            return nil;
        }
        if ([ordinals containsObject:normalizedOrdinal]) {
            MFQuickReplySetLiveDisplayError(error,
                MFQuickReplyLiveDisplayErrorDuplicateOrdinal,
                @"ordinals must be unique");
            return nil;
        }
        if (avatarData.length >
            MFQuickReplyAggregateAvatarByteLimit - totalAvatarBytes) {
            MFQuickReplySetLiveDisplayError(error,
                MFQuickReplyLiveDisplayErrorAggregateAvatarLimit,
                @"aggregate avatar bytes exceed the limit");
            return nil;
        }
        selectedCount += [item[@"selected"] boolValue] ? 1 : 0;
        if (selectedCount > 1) {
            MFQuickReplySetLiveDisplayError(error,
                MFQuickReplyLiveDisplayErrorMultipleSelected,
                @"only one item may be selected");
            return nil;
        }

        totalAvatarBytes += avatarData.length;
        [recordIDs addObject:recordID];
        [ordinals addObject:normalizedOrdinal];
        [normalized addObject:@{
            @"clientRecordID": [recordID copy],
            @"ordinal": normalizedOrdinal,
            @"avatarData": [avatarData copy],
            @"selected": @([item[@"selected"] boolValue]),
            @"hasUnread": @([item[@"hasUnread"] boolValue]),
            @"activationAvailable":
                @([item[@"activationAvailable"] boolValue])
        }];
    }

    [normalized sortUsingComparator:^NSComparisonResult(
        NSDictionary<NSString *, id> *left,
        NSDictionary<NSString *, id> *right) {
        return [left[@"ordinal"] compare:right[@"ordinal"]];
    }];
    return [normalized copy];
}

@interface MFQuickReplyLiveDisplayPublishResult ()
@property (nonatomic, copy, readwrite)
    NSArray<NSDictionary<NSString *, NSString *> *> *mappings;
@property (nonatomic, copy, readwrite)
    NSDictionary<NSString *, id> *snapshot;
@property (nonatomic, assign, readwrite) BOOL didChange;
@property (nonatomic, assign, readwrite) BOOL idempotent;
@end

@implementation MFQuickReplyLiveDisplayPublishResult
@end

@interface MFQuickReplyLiveDisplayClientRegistry ()
@property (nonatomic, copy, readwrite) NSString *processGeneration;
@property (nonatomic, strong) NSMutableDictionary *recordIDsByNativeKey;
@end

@implementation MFQuickReplyLiveDisplayClientRegistry

- (nullable instancetype)initWithProcessGeneration:
        (NSString *)processGeneration {
    if (!MFQuickReplyLiveDisplayIsUUID(processGeneration)) {
        return nil;
    }
    self = [super init];
    if (self != nil) {
        _processGeneration = [processGeneration copy];
        _recordIDsByNativeKey = [NSMutableDictionary dictionary];
    }
    return self;
}

- (NSUInteger)recordCount {
    @synchronized (self) {
        return self.recordIDsByNativeKey.count;
    }
}

- (nullable NSString *)clientRecordIDForNativeSessionKey:
        (id<NSCopying>)nativeSessionKey
        createIfMissing:(BOOL)createIfMissing {
    if (nativeSessionKey == nil ||
        ![(id)nativeSessionKey conformsToProtocol:@protocol(NSCopying)]) {
        return nil;
    }
    id copiedKey = [(id)nativeSessionKey copy];
    if (copiedKey == nil) {
        return nil;
    }
    @synchronized (self) {
        NSString *recordID = self.recordIDsByNativeKey[copiedKey];
        if (recordID != nil || !createIfMissing ||
            self.recordIDsByNativeKey.count >=
                MFQuickReplySessionCountSafetyLimit) {
            return [recordID copy];
        }
        recordID = NSUUID.UUID.UUIDString;
        self.recordIDsByNativeKey[copiedKey] = recordID;
        return recordID;
    }
}

@end

@interface MFQuickReplyLiveDisplayState ()
@property (nonatomic, copy, readwrite) NSString *processGeneration;
@property (nonatomic, assign, readwrite) uint64_t latestRevision;
@property (nonatomic, copy, readwrite)
    NSDictionary<NSString *, id> *latestSnapshot;
@property (nonatomic, strong)
    NSMutableDictionary<NSString *, NSString *> *handlesByRecordID;
@property (nonatomic, copy)
    NSArray<NSDictionary<NSString *, id> *> *latestInputItems;
@property (nonatomic, copy)
    NSArray<NSDictionary<NSString *, NSString *> *> *latestMappings;
@end

@implementation MFQuickReplyLiveDisplayState

- (instancetype)init {
    self = [super init];
    if (self != nil) {
        _processGeneration = @"";
        _latestSnapshot = @{};
        _handlesByRecordID = [NSMutableDictionary dictionary];
        _latestInputItems = @[];
        _latestMappings = @[];
    }
    return self;
}

- (BOOL)resetForProcessGeneration:(NSString *)processGeneration {
    if (!MFQuickReplyLiveDisplayIsUUID(processGeneration)) {
        return NO;
    }
    @synchronized (self) {
        self.processGeneration = processGeneration;
        self.latestRevision = 0;
        self.handlesByRecordID = [NSMutableDictionary dictionary];
        self.latestInputItems = @[];
        self.latestMappings = @[];
        self.latestSnapshot = @{
            @"channel": MFQuickReplyLiveDisplayChannelIdentifier,
            @"processGeneration": processGeneration,
            @"revision": @0,
            @"rebindComplete": @NO,
            @"persistedInventoryComplete": @NO,
            @"items": @[]
        };
    }
    return YES;
}

- (nullable MFQuickReplyLiveDisplayPublishResult *)applyRevision:
        (uint64_t)revision
        items:(NSArray<NSDictionary<NSString *, id> *> *)items
        error:(NSError **)error {
    if (error != NULL) {
        *error = nil;
    }
    NSArray<NSDictionary<NSString *, id> *> *normalized =
        MFQuickReplyNormalizeLiveDisplayItems(items, error);
    if (normalized == nil) {
        return nil;
    }
    @synchronized (self) {
        if (!MFQuickReplyLiveDisplayIsUUID(self.processGeneration)) {
            MFQuickReplySetLiveDisplayError(error,
                MFQuickReplyLiveDisplayErrorInvalidGeneration,
                @"process generation is not bound");
            return nil;
        }
        if (revision == 0) {
            MFQuickReplySetLiveDisplayError(error,
                MFQuickReplyLiveDisplayErrorInvalidRevision,
                @"revision zero is reserved for hello");
            return nil;
        }
        if (revision < self.latestRevision) {
            MFQuickReplySetLiveDisplayError(error,
                MFQuickReplyLiveDisplayErrorStaleRevision,
                @"revision moved backwards");
            return nil;
        }
        if (revision == self.latestRevision) {
            if (![normalized isEqualToArray:self.latestInputItems]) {
                MFQuickReplySetLiveDisplayError(error,
                    MFQuickReplyLiveDisplayErrorDivergentReplay,
                    @"same revision carried different content");
                return nil;
            }
            MFQuickReplyLiveDisplayPublishResult *retry =
                [MFQuickReplyLiveDisplayPublishResult new];
            retry.mappings = self.latestMappings;
            retry.snapshot = self.latestSnapshot;
            retry.didChange = NO;
            retry.idempotent = YES;
            return retry;
        }

        NSMutableSet<NSString *> *newRecordIDs = [NSMutableSet set];
        for (NSDictionary<NSString *, id> *item in normalized) {
            NSString *recordID = item[@"clientRecordID"];
            if (self.handlesByRecordID[recordID] == nil) {
                [newRecordIDs addObject:recordID];
            }
        }
        if (newRecordIDs.count >
            MFQuickReplySessionCountSafetyLimit -
                self.handlesByRecordID.count) {
            MFQuickReplySetLiveDisplayError(error,
                MFQuickReplyLiveDisplayErrorGenerationMappingLimit,
                @"generation handle catalog is full");
            return nil;
        }

        NSMutableDictionary<NSString *, NSString *> *nextHandles =
            [self.handlesByRecordID mutableCopy];
        NSMutableArray<NSDictionary<NSString *, NSString *> *> *mappings =
            [NSMutableArray arrayWithCapacity:normalized.count];
        NSMutableArray<NSDictionary<NSString *, id> *> *snapshotItems =
            [NSMutableArray arrayWithCapacity:normalized.count];
        for (NSDictionary<NSString *, id> *item in normalized) {
            NSString *recordID = item[@"clientRecordID"];
            NSString *handle = nextHandles[recordID];
            if (handle == nil) {
                handle = NSUUID.UUID.UUIDString;
                nextHandles[recordID] = handle;
            }
            [mappings addObject:@{
                @"clientRecordID": recordID,
                @"opaqueHandle": handle
            }];
            [snapshotItems addObject:@{
                @"opaqueHandle": handle,
                @"ordinal": item[@"ordinal"],
                @"avatarData": item[@"avatarData"],
                @"selected": item[@"selected"],
                @"hasUnread": item[@"hasUnread"],
                @"activationAvailable": item[@"activationAvailable"]
            }];
        }

        NSDictionary<NSString *, id> *snapshot = @{
            @"channel": MFQuickReplyLiveDisplayChannelIdentifier,
            @"processGeneration": self.processGeneration,
            @"revision": @(revision),
            @"rebindComplete": @YES,
            @"persistedInventoryComplete": @NO,
            @"items": [snapshotItems copy]
        };
        self.handlesByRecordID = nextHandles;
        self.latestRevision = revision;
        self.latestInputItems = normalized;
        self.latestMappings = [mappings copy];
        self.latestSnapshot = snapshot;

        MFQuickReplyLiveDisplayPublishResult *result =
            [MFQuickReplyLiveDisplayPublishResult new];
        result.mappings = mappings;
        result.snapshot = snapshot;
        result.didChange = YES;
        result.idempotent = NO;
        return result;
    }
}

@end
