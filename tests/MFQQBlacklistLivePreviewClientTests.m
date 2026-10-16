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

extern NSDictionary<NSString *, NSString *> * _Nullable
MFBlacklistPreviewConfiguration(NSString *bundleIdentifier);

static void MFAssert(BOOL condition, NSString *message) {
    if (!condition) {
        NSLog(@"MFQQBlacklistLivePreviewClientTests failed: %@", message);
        exit(1);
    }
}

// Each platform the Settings blacklist previews must have a port and a
// libSandy profile that lets Settings look that port up (B16: Douyin had
// neither until 430).
static void MFAssertPreviewProfiles(NSString *projectDirectory) {
    NSDictionary<NSString *, NSString *> *expectedPorts = @{
        @"com.tencent.mqq": @"com.xcode.meiflow.quickreply.qq.ipc",
        @"com.tencent.xin": @"com.xcode.meiflow.quickreply.wechat.v2.ipc",
        @"com.ss.iphone.ugc.Aweme": @"com.xcode.meiflow.quickreply.douyin.ipc"
    };
    for (NSString *bundle in expectedPorts) {
        NSDictionary<NSString *, NSString *> *configuration =
            MFBlacklistPreviewConfiguration(bundle);
        MFAssert([configuration[@"port"] isEqualToString:expectedPorts[bundle]],
                 [@"preview port is missing or wrong for " stringByAppendingString:bundle]);
        NSString *path = [projectDirectory stringByAppendingFormat:
            @"/layout/Library/libSandy/%@.plist", configuration[@"profile"]];
        NSDictionary *profile = [NSDictionary dictionaryWithContentsOfFile:path];
        NSArray *allowed = profile[@"AllowedProcesses"];
        MFAssert([allowed containsObject:@"com.apple.Preferences"] &&
                     [allowed containsObject:bundle],
                 [@"libSandy profile does not admit Settings and the App: " stringByAppendingString:path]);
        BOOL portListed = NO;
        for (NSDictionary *extension in profile[@"Extensions"]) {
            portListed = portListed ||
                [extension[@"mach_name"] isEqualToString:expectedPorts[bundle]];
        }
        MFAssert(portListed, [@"libSandy profile does not grant the port: " stringByAppendingString:path]);
    }
    MFAssert(MFBlacklistPreviewConfiguration(@"com.example.other") == nil &&
                 MFBlacklistPreviewConfiguration(@"") == nil,
             @"preview configuration exists for a non-conversation bundle");
}

int main(int argc, const char **argv) {
    @autoreleasepool {
        MFAssert(argc == 2, @"usage: test <project directory>");
        MFAssertPreviewProfiles(@(argv[1]));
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

        __block NSDictionary *douyinRequest = nil;
        NSArray *douyinItems =
            MFQuickReplyBlacklistLivePreviewFetchUsingSender(
                @"com.ss.iphone.ugc.Aweme", keyID, [NSSet setWithObject:pseudonym],
                ^NSDictionary *(NSDictionary *request) {
                    douyinRequest = request;
                    return @{
                        @"protocolVersion": @1,
                        @"op": @"read-blacklist-live-preview-v1",
                        @"status": @"ok",
                        @"pseudonymKeyID": keyID,
                        @"items": @[@{
                            @"stableSessionPseudonym": pseudonym,
                            @"avatarData": avatar,
                            @"nickname": @"抖音会话",
                            @"ordinal": @0
                        }]
                    };
                });
        MFAssert([douyinRequest[@"platform"] isEqualToString:@"douyin"] &&
                 [douyinRequest[@"bundleIdentifier"]
                    isEqualToString:@"com.ss.iphone.ugc.Aweme"] &&
                 douyinItems.count == 1 &&
                 [douyinItems[0][@"nickname"] isEqualToString:@"抖音会话"],
                 @"settings client did not use the Douyin live-v2 endpoint contract");
        __block BOOL otherSent = NO;
        NSArray *otherItems = MFQuickReplyBlacklistLivePreviewFetchUsingSender(
            @"com.example.other", keyID, [NSSet setWithObject:pseudonym],
            ^NSDictionary *(__unused NSDictionary *request) {
                otherSent = YES;
                return nil;
            });
        MFAssert(!otherSent && otherItems.count == 0,
                 @"a non-conversation bundle produced a preview request");

        NSLog(@"MFQQBlacklistLivePreviewClientTests passed");
    }
    return 0;
}
