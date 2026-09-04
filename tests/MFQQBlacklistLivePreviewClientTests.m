#import <Foundation/Foundation.h>

typedef NSDictionary<NSString *, id> * _Nullable
    (^MFQQBlacklistLivePreviewSender)(NSDictionary<NSString *, id> *request);

extern NSArray<NSDictionary<NSString *, id> *> *
MFQQBlacklistLivePreviewFetchUsingSender(
    NSString *pseudonymKeyID,
    NSSet<NSData *> *blacklistedPseudonyms,
    MFQQBlacklistLivePreviewSender sender
);

extern NSArray<NSDictionary<NSString *, id> *> *
MFQuickReplyBlacklistLivePreviewFetchUsingSender(
    NSString *bundleIdentifier,
    NSString *pseudonymKeyID,
    NSSet<NSData *> *blacklistedPseudonyms,
    MFQQBlacklistLivePreviewSender sender
);

static void MFAssert(BOOL condition, NSString *message) {
    if (!condition) {
        NSLog(@"MFQQBlacklistLivePreviewClientTests failed: %@", message);
        exit(1);
    }
}

int main(void) {
    @autoreleasepool {
        NSString *keyID = @"11111111-2222-4333-8444-555555555555";
        NSMutableData *pseudonym = [NSMutableData dataWithLength:32];
        memset(pseudonym.mutableBytes, 0x42, pseudonym.length);
        NSData *avatar = [@"current-avatar"
            dataUsingEncoding:NSUTF8StringEncoding];
        __block NSDictionary *capturedRequest = nil;
        NSArray *items = MFQQBlacklistLivePreviewFetchUsingSender(
            keyID, [NSSet setWithObject:pseudonym],
            ^NSDictionary *(NSDictionary *request) {
                capturedRequest = request;
                return @{
                    @"protocolVersion": @1,
                    @"op": @"read-blacklist-live-preview-v1",
                    @"status": @"ok",
                    @"pseudonymKeyID": keyID,
                    @"items": @[@{
                        @"stableSessionPseudonym": pseudonym,
                        @"avatarData": avatar,
                        @"nickname": @"当前昵称",
                        @"ordinal": @4
                    }]
                };
            });
        MFAssert([capturedRequest[@"op"]
                    isEqualToString:@"read-blacklist-live-preview-v1"] &&
                 [capturedRequest[@"blacklistedPseudonyms"]
                    isEqualToArray:@[pseudonym]],
                 @"client did not send the exact preview request");
        MFAssert(items.count == 1 &&
                 [items[0][@"avatarData"] isEqualToData:avatar] &&
                 [items[0][@"nickname"] isEqualToString:@"当前昵称"],
                 @"client did not return the validated live avatar and nickname");

        NSArray *wrongKeyItems = MFQQBlacklistLivePreviewFetchUsingSender(
            keyID, [NSSet setWithObject:pseudonym],
            ^NSDictionary *(__unused NSDictionary *request) {
                return @{
                    @"protocolVersion": @1,
                    @"op": @"read-blacklist-live-preview-v1",
                    @"status": @"ok",
                    @"pseudonymKeyID":
                        @"99999999-2222-4333-8444-555555555555",
                    @"items": @[]
                };
            });
        MFAssert(wrongKeyItems.count == 0,
                 @"client accepted a response from the wrong key namespace");

        __block NSDictionary *wechatRequest = nil;
        NSArray *wechatItems =
            MFQuickReplyBlacklistLivePreviewFetchUsingSender(
                @"com.tencent.xin", keyID, [NSSet setWithObject:pseudonym],
                ^NSDictionary *(NSDictionary *request) {
                    wechatRequest = request;
                    return @{
                        @"protocolVersion": @1,
                        @"op": @"read-blacklist-live-preview-v1",
                        @"status": @"ok",
                        @"pseudonymKeyID": keyID,
                        @"items": @[@{
                            @"stableSessionPseudonym": pseudonym,
                            @"avatarData": avatar,
                            @"nickname": @"微信会话",
                            @"ordinal": @2
                        }]
                    };
                });
        MFAssert([wechatRequest[@"platform"] isEqualToString:@"wechat"] &&
                 [wechatRequest[@"bundleIdentifier"]
                    isEqualToString:@"com.tencent.xin"] &&
                 wechatItems.count == 1,
                 @"settings client did not use the WeChat live-v2 endpoint contract");

        NSLog(@"MFQQBlacklistLivePreviewClientTests passed");
    }
    return 0;
}
