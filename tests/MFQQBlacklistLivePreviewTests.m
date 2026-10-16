#import <Foundation/Foundation.h>

extern NSArray<NSDictionary<NSString *, id> *> *
MFQQBlacklistLivePreviewItemsFromSnapshot(
    NSDictionary<NSString *, id> *snapshot,
    NSString *expectedPseudonymKeyID,
    NSSet<NSData *> *blacklistedPseudonyms
);

extern NSArray<NSDictionary<NSString *, id> *> *
MFQQBlacklistLivePreviewItemsFromResponse(
    id response,
    NSString *expectedPseudonymKeyID,
    NSSet<NSData *> *blacklistedPseudonyms
);

extern NSArray<NSDictionary<NSString *, id> *> *
MFQQBlacklistSettingsRows(
    NSSet<NSData *> *blacklistedPseudonyms,
    NSArray<NSDictionary<NSString *, id> *> *previewItems
);

extern NSDictionary<NSString *, id> *
MFQQBlacklistLivePreviewRequest(
    NSString *pseudonymKeyID,
    NSSet<NSData *> *blacklistedPseudonyms
);

extern NSDictionary<NSString *, id> *
MFQuickReplyBlacklistLivePreviewRequestForBundleIdentifier(
    NSString *bundleIdentifier,
    NSString *pseudonymKeyID,
    NSSet<NSData *> *blacklistedPseudonyms
);

static void MFAssert(BOOL condition, NSString *message) {
    if (!condition) {
        NSLog(@"MFQQBlacklistLivePreviewTests failed: %@", message);
        exit(1);
    }
}

static NSData *MFFilledData(uint8_t byte, NSUInteger length) {
    NSMutableData *data = [NSMutableData dataWithLength:length];
    memset(data.mutableBytes, byte, data.length);
    return data;
}

static NSDictionary<NSString *, id> *MFItem(
    NSString *handle,
    NSData *pseudonym,
    uint32_t ordinal,
    NSData *avatarData,
    NSString *nickname
) {
    return @{
        @"opaqueHandle": handle,
        @"stableSessionPseudonym": pseudonym,
        @"ordinal": @(ordinal),
        @"avatarData": avatarData,
        @"nickname": nickname,
        @"selected": @NO,
        @"hasUnread": @NO,
        @"activationAvailable": @YES
    };
}

int main(void) {
    @autoreleasepool {
        NSString *keyID = @"11111111-2222-4333-8444-555555555555";
        NSData *pseudonymA = MFFilledData(0x11, 32);
        NSData *pseudonymB = MFFilledData(0x22, 32);
        NSData *pseudonymC = MFFilledData(0x33, 32);
        NSData *avatarA = MFFilledData(0xA1, 24);
        NSData *avatarB = MFFilledData(0xB2, 25);
        NSData *avatarC = MFFilledData(0xC3, 26);
        NSDictionary *snapshot = @{
            @"channel": @"publish-live-display-v2",
            @"processGeneration":
                @"AAAAAAAA-BBBB-4CCC-8DDD-EEEEEEEEEEEE",
            @"revision": @7,
            @"rebindComplete": @YES,
            @"persistedInventoryComplete": @NO,
            @"pseudonymKeyID": keyID,
            @"items": @[
                MFItem(@"10000000-0000-4000-8000-000000000001",
                       pseudonymA, 0, avatarA, @"单聊 A"),
                MFItem(@"10000000-0000-4000-8000-000000000002",
                       pseudonymB, 5, avatarB, @"群聊 B"),
                MFItem(@"10000000-0000-4000-8000-000000000003",
                       pseudonymC, 2, avatarC, @"联系人 C")
            ]
        };
        NSSet *blacklist = [NSSet setWithObjects:pseudonymB, pseudonymC, nil];

        NSDictionary *request = MFQQBlacklistLivePreviewRequest(
            keyID, blacklist);
        MFAssert([[NSSet setWithArray:request.allKeys]
                    isEqualToSet:[NSSet setWithArray:@[
                        @"protocolVersion", @"op", @"platform",
                        @"bundleIdentifier", @"pseudonymKeyID",
                        @"blacklistedPseudonyms"
                    ]]] &&
                 [request[@"protocolVersion"] isEqual:@1] &&
                 [request[@"op"]
                    isEqualToString:@"read-blacklist-live-preview-v1"] &&
                 [request[@"platform"] isEqualToString:@"qq"] &&
                 [request[@"bundleIdentifier"]
                    isEqualToString:@"com.tencent.mqq"] &&
                 [request[@"pseudonymKeyID"] isEqualToString:keyID] &&
                 [request[@"blacklistedPseudonyms"]
                    isEqualToArray:@[pseudonymB, pseudonymC]],
                 @"client preview request is not the exact bounded contract");
        MFAssert(MFQQBlacklistLivePreviewRequest(
                    @"invalid-key", blacklist) == nil,
                 @"invalid key ID produced a preview request");
        NSDictionary *wechatRequest =
            MFQuickReplyBlacklistLivePreviewRequestForBundleIdentifier(
                @"com.tencent.xin", keyID, blacklist);
        MFAssert([wechatRequest[@"platform"] isEqualToString:@"wechat"] &&
                 [wechatRequest[@"bundleIdentifier"]
                    isEqualToString:@"com.tencent.xin"] &&
                 [wechatRequest[@"blacklistedPseudonyms"]
                    isEqualToArray:@[pseudonymB, pseudonymC]] &&
                 [MFQuickReplyBlacklistLivePreviewRequestForBundleIdentifier(
                    @"com.ss.iphone.ugc.Aweme", keyID, blacklist)[@"platform"]
                        isEqualToString:@"douyin"] &&
                 MFQuickReplyBlacklistLivePreviewRequestForBundleIdentifier(
                    @"com.example.other", keyID, blacklist) == nil,
                 @"live preview request must name the conversation platform (Douyin since 425) and nothing else");

        NSArray *preview = MFQQBlacklistLivePreviewItemsFromSnapshot(
            snapshot, keyID, blacklist);
        MFAssert(preview.count == 2,
                 @"server preview did not contain exactly two blacklisted rows");
        MFAssert([preview[0][@"stableSessionPseudonym"]
                    isEqualToData:pseudonymC] &&
                 [preview[1][@"stableSessionPseudonym"]
                    isEqualToData:pseudonymB],
                 @"server preview did not preserve current native ordinal");
        NSSet *previewKeys = [NSSet setWithArray:
            [(NSDictionary *)preview[0] allKeys]];
        MFAssert([previewKeys isEqualToSet:[NSSet setWithArray:@[
                    @"stableSessionPseudonym", @"avatarData", @"nickname",
                    @"ordinal"
                 ]]],
                 @"server preview leaked a live snapshot field");
        MFAssert([preview[0][@"avatarData"] isEqualToData:avatarC] &&
                 [preview[1][@"avatarData"] isEqualToData:avatarB],
                 @"server preview changed the current avatar bytes");
        MFAssert([preview[0][@"nickname"] isEqualToString:@"联系人 C"] &&
                 [preview[1][@"nickname"] isEqualToString:@"群聊 B"],
                 @"server preview lost the current QQ nicknames");

        MFAssert(MFQQBlacklistLivePreviewItemsFromSnapshot(
                    snapshot,
                    @"99999999-2222-4333-8444-555555555555",
                    blacklist).count == 0,
                 @"key-ID mismatch exposed preview rows");
        NSMutableDictionary *notReady = [snapshot mutableCopy];
        notReady[@"rebindComplete"] = @NO;
        MFAssert(MFQQBlacklistLivePreviewItemsFromSnapshot(
                    notReady, keyID, blacklist).count == 0,
                 @"incomplete live snapshot exposed preview rows");
        NSMutableDictionary *badNicknameSnapshot = [snapshot mutableCopy];
        NSMutableArray *badNicknameItems =
            [snapshot[@"items"] mutableCopy];
        NSMutableDictionary *badNicknameItem =
            [badNicknameItems[1] mutableCopy];
        badNicknameItem[@"nickname"] = @"bad\nname";
        badNicknameItems[1] = badNicknameItem;
        badNicknameSnapshot[@"items"] = badNicknameItems;
        MFAssert(MFQQBlacklistLivePreviewItemsFromSnapshot(
                    badNicknameSnapshot, keyID, blacklist).count == 0,
                 @"invalid nickname crossed the live preview boundary");

        NSDictionary *response = @{
            @"protocolVersion": @1,
            @"op": @"read-blacklist-live-preview-v1",
            @"status": @"ok",
            @"pseudonymKeyID": keyID,
            @"items": preview
        };
        NSArray *decoded = MFQQBlacklistLivePreviewItemsFromResponse(
            response, keyID, blacklist);
        MFAssert([decoded isEqualToArray:preview],
                 @"valid preview response was not accepted");
        NSMutableDictionary *wrongResponse = [response mutableCopy];
        wrongResponse[@"pseudonymKeyID"] =
            @"99999999-2222-4333-8444-555555555555";
        MFAssert(MFQQBlacklistLivePreviewItemsFromResponse(
                    wrongResponse, keyID, blacklist).count == 0,
                 @"wrong-key preview response was accepted");
        NSMutableArray *injected = [preview mutableCopy];
        [injected addObject:@{
            @"stableSessionPseudonym": pseudonymA,
            @"avatarData": avatarA,
            @"nickname": @"单聊 A",
            @"ordinal": @0
        }];
        NSMutableDictionary *injectedResponse = [response mutableCopy];
        injectedResponse[@"items"] = injected;
        MFAssert(MFQQBlacklistLivePreviewItemsFromResponse(
                    injectedResponse, keyID, blacklist).count == 0,
                 @"response containing a non-blacklisted row was accepted");

        NSSet *threeBlacklisted = [NSSet setWithObjects:
            pseudonymA, pseudonymB, pseudonymC, nil];
        NSArray *rows = MFQQBlacklistSettingsRows(
            threeBlacklisted, preview);
        MFAssert(rows.count == 3,
                 @"settings did not create one row per blacklisted pseudonym");
        MFAssert([rows[0][@"stableSessionPseudonym"]
                    isEqualToData:pseudonymC] &&
                 [rows[0][@"avatarData"] isEqualToData:avatarC] &&
                 [rows[0][@"nickname"] isEqualToString:@"联系人 C"] &&
                 [rows[0][@"liveDataAvailable"] boolValue],
                 @"settings lost the first live avatar/nickname row");
        MFAssert([rows[1][@"stableSessionPseudonym"]
                    isEqualToData:pseudonymB] &&
                 [rows[1][@"avatarData"] isEqualToData:avatarB] &&
                 [rows[1][@"nickname"] isEqualToString:@"群聊 B"] &&
                 [rows[1][@"liveDataAvailable"] boolValue],
                 @"settings lost the second live avatar/nickname row");
        MFAssert([rows[2][@"stableSessionPseudonym"]
                    isEqualToData:pseudonymA] &&
                 ![rows[2][@"liveDataAvailable"] boolValue] &&
                 [(NSData *)rows[2][@"avatarData"] length] == 0 &&
                 [(NSString *)rows[2][@"nickname"] length] == 0 &&
                 [rows[2][@"displayCode"] isEqualToString:@"11111111"],
                 @"settings did not create the stable privacy fallback row");

        NSLog(@"MFQQBlacklistLivePreviewTests passed");
    }
    return 0;
}
