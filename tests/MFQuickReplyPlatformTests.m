#import <Foundation/Foundation.h>
#import "../QuickReply/Shared/MFQuickReplyPlatform.h"

#include <assert.h>

int main(void) {
    @autoreleasepool {
        assert(MFQuickReplyPlatformFromBundleIdentifier(
            @"com.tencent.xin") == MFQuickReplyPlatformWeChat);
        assert(MFQuickReplyPlatformFromBundleIdentifier(
            @"com.tencent.mqq") == MFQuickReplyPlatformQQ);
        assert(MFQuickReplyPlatformFromBundleIdentifier(
            @"com.ss.iphone.ugc.Aweme") == MFQuickReplyPlatformDouyin);
        assert(MFQuickReplyPlatformFromBundleIdentifier(
            @"com.example.unknown") == MFQuickReplyPlatformUnknown);
        assert([MFQuickReplyPlatformIdentifier(
            MFQuickReplyPlatformQQ) isEqualToString:@"qq"]);
        assert([MFQuickReplyPlatformBundleIdentifier(
            MFQuickReplyPlatformDouyin) isEqualToString:
                @"com.ss.iphone.ugc.Aweme"]);
        assert(MFQuickReplyPlatformProcessIdentityMatches(
            MFQuickReplyPlatformWeChat, @"com.tencent.xin", @"WeChat", NO));
        assert(MFQuickReplyPlatformProcessIdentityMatches(
            MFQuickReplyPlatformQQ, @"com.tencent.mqq", @"QQ", NO));
        assert(MFQuickReplyPlatformProcessIdentityMatches(
            MFQuickReplyPlatformDouyin,
            @"com.ss.iphone.ugc.Aweme", @"Aweme", NO));
        assert(!MFQuickReplyPlatformProcessIdentityMatches(
            MFQuickReplyPlatformWeChat, @"com.tencent.xin", @"WeChat", YES));
        assert(!MFQuickReplyPlatformProcessIdentityMatches(
            MFQuickReplyPlatformWeChat, @"com.tencent.mqq", @"WeChat", NO));
        assert(!MFQuickReplyPlatformProcessIdentityMatches(
            MFQuickReplyPlatformQQ, @"com.tencent.mqq", @"Aweme", NO));
        assert(!MFQuickReplyPlatformProcessIdentityMatches(
            MFQuickReplyPlatformUnknown, @"com.tencent.xin", @"WeChat", NO));
    }
    return 0;
}
