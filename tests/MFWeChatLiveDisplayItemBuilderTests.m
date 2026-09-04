#import <Foundation/Foundation.h>

#import "../QuickReply/MFWeChatLiveDisplayItemBuilder.h"

@interface MFWeChatLiveDisplayItemBuilder (SelectionLookupTesting)
- (nullable NSString *)existingClientRecordIDForInternalUsername:
    (NSString *)internalUsername;
@end

static void MFAssert(BOOL condition, NSString *message) {
    if (!condition) {
        NSLog(@"MFWeChatLiveDisplayItemBuilderTests failed: %@", message);
        exit(1);
    }
}

static NSDictionary *MFValue(NSString *username,
                             NSString *nickname,
                             NSString *avatar,
                             uint32_t ordinal,
                             BOOL unread,
                             BOOL activationAvailable) {
    return @{
        @"internalUsername": username,
        @"nickname": nickname,
        @"avatarData": [avatar dataUsingEncoding:NSUTF8StringEncoding],
        @"ordinal": @(ordinal),
        @"selected": @NO,
        @"hasUnread": @(unread),
        @"activationAvailable": @(activationAvailable)
    };
}

int main(void) {
    @autoreleasepool {
        NSMutableData *key = [NSMutableData dataWithLength:32];
        memset(key.mutableBytes, 0x19, key.length);
        NSString *generation = NSUUID.UUID.UUIDString;
        NSString *keyID = NSUUID.UUID.UUIDString;
        MFWeChatLiveDisplayItemBuilder *builder =
            [[MFWeChatLiveDisplayItemBuilder alloc]
                initWithProcessGeneration:generation
                                     key:key
                                   keyID:keyID];
        MFAssert(builder != nil &&
                 [builder.pseudonymKeyID isEqualToString:keyID],
                 @"valid WeChat builder initialization failed");
        NSArray *first = [builder buildItemsFromValues:@[
            MFValue(@"wxid_a1234567", @"A", @"avatar-a", 3, NO, NO),
            MFValue(@"wxid_b1234567", @"B", @"avatar-b", 1, YES, YES),
            @{
                @"internalUsername": @"wxid_bad12345",
                @"nickname": @"Bad",
                @"avatarData": [NSData data],
                @"ordinal": @2,
                @"selected": @NO,
                @"hasUnread": @NO,
                @"activationAvailable": @YES
            }
        ]];
        MFAssert(first.count == 2 &&
                 [first[0][@"nickname"] isEqualToString:@"B"] &&
                 [first[1][@"nickname"] isEqualToString:@"A"],
                 @"valid WeChat rows were not sorted by current ordinal");
        MFAssert([first[0][@"activationAvailable"] isEqual:@YES] &&
                 [first[1][@"activationAvailable"] isEqual:@NO] &&
                 [first[0][@"stableSessionPseudonym"] length] == 32 &&
                 [first[0][@"clientRecordID"] length] == 36 &&
                 [first[0][@"hasUnread"] boolValue],
                 @"WeChat output does not match display-only v2 schema");
        NSString *recordA = first[1][@"clientRecordID"];
        MFAssert([[builder existingClientRecordIDForInternalUsername:
                        @"wxid_a1234567"] isEqualToString:recordA] &&
                 [builder existingClientRecordIDForInternalUsername:
                        @"wxid_missing"] == nil,
                 @"visible conversation cannot resolve its existing live record");

        NSArray *second = [builder buildItemsFromValues:@[
            MFValue(@"wxid_a1234567", @"A2", @"avatar-a2", 0, YES, YES)
        ]];
        MFAssert(second.count == 1 &&
                 [second[0][@"clientRecordID"] isEqualToString:recordA] &&
                 [second[0][@"nickname"] isEqualToString:@"A2"],
                 @"same-generation WeChat record ID was not stable");
        puts("MFWeChatLiveDisplayItemBuilder tests passed");
    }
    return 0;
}
