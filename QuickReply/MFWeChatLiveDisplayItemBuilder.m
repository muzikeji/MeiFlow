#import "MFWeChatLiveDisplayItemBuilder.h"

#import "MFQuickReplyLimits.h"
#import "MFQuickReplyLiveDisplayState.h"
#import "MFWeChatStableSessionPseudonym.h"

#include <stdint.h>

static BOOL MFWeChatBuilderBoolean(id value) {
    return value != nil &&
        CFGetTypeID((__bridge CFTypeRef)value) == CFBooleanGetTypeID();
}

static BOOL MFWeChatBuilderText(id value,
                                BOOL allowEmpty,
                                NSUInteger maximumCharacters,
                                NSUInteger maximumBytes) {
    if (![value isKindOfClass:NSString.class]) {
        return NO;
    }
    NSString *text = value;
    return (allowEmpty || text.length > 0) &&
        text.length <= maximumCharacters &&
        [text lengthOfBytesUsingEncoding:NSUTF8StringEncoding] <=
            maximumBytes &&
        [text rangeOfCharacterFromSet:
            NSCharacterSet.controlCharacterSet].location == NSNotFound;
}

static BOOL MFWeChatBuilderOrdinal(id value, uint32_t *ordinalOut) {
    if (![value isKindOfClass:NSNumber.class] ||
        MFWeChatBuilderBoolean(value) ||
        CFNumberIsFloatType((__bridge CFNumberRef)value)) {
        return NO;
    }
    int64_t ordinal = -1;
    if (!CFNumberGetValue((__bridge CFNumberRef)value,
                          kCFNumberSInt64Type, &ordinal) ||
        ordinal < 0 || (uint64_t)ordinal > UINT32_MAX) {
        return NO;
    }
    if (ordinalOut != NULL) {
        *ordinalOut = (uint32_t)ordinal;
    }
    return YES;
}

@interface MFWeChatLiveDisplayItemBuilder ()
@property (nonatomic, copy, readwrite) NSString *pseudonymKeyID;
@property (nonatomic, copy) NSData *key;
@property (nonatomic, strong)
    MFQuickReplyLiveDisplayClientRegistry *registry;
@end

@implementation MFWeChatLiveDisplayItemBuilder

- (nullable instancetype)initWithProcessGeneration:
        (NSString *)processGeneration
                                               key:(NSData *)key
                                             keyID:(NSString *)keyID {
    if ([[NSUUID alloc] initWithUUIDString:processGeneration] == nil ||
        key.length != 32 || [[NSUUID alloc] initWithUUIDString:keyID] == nil) {
        return nil;
    }
    self = [super init];
    if (self != nil) {
        _key = [key copy];
        _pseudonymKeyID = [keyID copy];
        _registry = [[MFQuickReplyLiveDisplayClientRegistry alloc]
            initWithProcessGeneration:processGeneration];
        if (_registry == nil) {
            return nil;
        }
    }
    return self;
}

- (NSArray<NSDictionary<NSString *, id> *> *)buildItemsFromValues:
        (NSArray<NSDictionary<NSString *, id> *> *)values {
    if (![values isKindOfClass:NSArray.class] ||
        values.count > MFQuickReplySessionCountSafetyLimit) {
        return @[];
    }
    NSSet *requiredKeys = [NSSet setWithArray:@[
        @"internalUsername", @"nickname", @"avatarData", @"ordinal",
        @"selected", @"hasUnread", @"activationAvailable"
    ]];
    NSMutableArray<NSDictionary<NSString *, id> *> *items =
        [NSMutableArray arrayWithCapacity:values.count];
    NSMutableSet<NSString *> *seenUsernames = [NSMutableSet set];
    NSMutableSet<NSNumber *> *seenOrdinals = [NSMutableSet set];
    for (id value in values) {
        NSDictionary *candidate =
            [value isKindOfClass:NSDictionary.class] ? value : nil;
        NSString *username = candidate[@"internalUsername"];
        NSString *nickname = candidate[@"nickname"];
        NSData *avatarData = candidate[@"avatarData"];
        uint32_t ordinal = 0;
        if (candidate == nil ||
            ![[NSSet setWithArray:candidate.allKeys]
                isEqualToSet:requiredKeys] ||
            !MFWeChatBuilderText(username, NO, 256, 512) ||
            !MFWeChatBuilderText(nickname, YES, 256, 1024) ||
            ![avatarData isKindOfClass:NSData.class] ||
            avatarData.length == 0 ||
            avatarData.length > MFQuickReplyAvatarByteLimit ||
            !MFWeChatBuilderOrdinal(candidate[@"ordinal"], &ordinal) ||
            !MFWeChatBuilderBoolean(candidate[@"selected"]) ||
            !MFWeChatBuilderBoolean(candidate[@"hasUnread"]) ||
            !MFWeChatBuilderBoolean(candidate[@"activationAvailable"]) ||
            [seenUsernames containsObject:username] ||
            [seenOrdinals containsObject:@(ordinal)]) {
            continue;
        }
        NSData *pseudonym = MFWeChatStableSessionPseudonym(
            self.key, username);
        NSString *recordID = [self.registry
            clientRecordIDForNativeSessionKey:username
            createIfMissing:YES];
        if (pseudonym.length != 32 || recordID.length != 36) {
            continue;
        }
        [seenUsernames addObject:username];
        [seenOrdinals addObject:@(ordinal)];
        [items addObject:@{
            @"clientRecordID": recordID,
            @"stableSessionPseudonym": pseudonym,
            @"ordinal": @(ordinal),
            @"avatarData": [avatarData copy],
            @"nickname": [nickname copy],
            @"selected": @([candidate[@"selected"] boolValue]),
            @"hasUnread": @([candidate[@"hasUnread"] boolValue]),
            @"activationAvailable":
                @([candidate[@"activationAvailable"] boolValue])
        }];
    }
    [items sortUsingComparator:^NSComparisonResult(
        NSDictionary<NSString *, id> *left,
        NSDictionary<NSString *, id> *right) {
        return [left[@"ordinal"] compare:right[@"ordinal"]];
    }];
    return [items copy];
}

- (nullable NSString *)existingClientRecordIDForInternalUsername:
        (NSString *)internalUsername {
    if (!MFWeChatBuilderText(internalUsername, NO, 256, 512)) {
        return nil;
    }
    return [self.registry
        clientRecordIDForNativeSessionKey:internalUsername
        createIfMissing:NO];
}

@end
