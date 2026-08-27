#import <Foundation/Foundation.h>
#import "../QuickReply/MFQuickReplyPlatform.h"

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
    }
    return 0;
}
