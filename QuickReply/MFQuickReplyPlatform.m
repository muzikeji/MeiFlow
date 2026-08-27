#import "MFQuickReplyPlatform.h"

static NSString * const MFQuickReplyWeChatBundleIdentifier =
    @"com.tencent.xin";
static NSString * const MFQuickReplyQQBundleIdentifier =
    @"com.tencent.mqq";
static NSString * const MFQuickReplyDouyinBundleIdentifier =
    @"com.ss.iphone.ugc.Aweme";

MFQuickReplyPlatform MFQuickReplyPlatformFromBundleIdentifier(
    NSString *bundleIdentifier
) {
    if ([bundleIdentifier isEqualToString:
            MFQuickReplyWeChatBundleIdentifier]) {
        return MFQuickReplyPlatformWeChat;
    }
    if ([bundleIdentifier isEqualToString:MFQuickReplyQQBundleIdentifier]) {
        return MFQuickReplyPlatformQQ;
    }
    if ([bundleIdentifier isEqualToString:
            MFQuickReplyDouyinBundleIdentifier]) {
        return MFQuickReplyPlatformDouyin;
    }
    return MFQuickReplyPlatformUnknown;
}

NSString *MFQuickReplyPlatformIdentifier(MFQuickReplyPlatform platform) {
    switch (platform) {
        case MFQuickReplyPlatformWeChat:
            return @"wechat";
        case MFQuickReplyPlatformQQ:
            return @"qq";
        case MFQuickReplyPlatformDouyin:
            return @"douyin";
        case MFQuickReplyPlatformUnknown:
            return @"unknown";
    }
    return @"unknown";
}

NSString *MFQuickReplyPlatformBundleIdentifier(
    MFQuickReplyPlatform platform
) {
    switch (platform) {
        case MFQuickReplyPlatformWeChat:
            return MFQuickReplyWeChatBundleIdentifier;
        case MFQuickReplyPlatformQQ:
            return MFQuickReplyQQBundleIdentifier;
        case MFQuickReplyPlatformDouyin:
            return MFQuickReplyDouyinBundleIdentifier;
        case MFQuickReplyPlatformUnknown:
            return @"";
    }
    return @"";
}
