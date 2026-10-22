#import "MFQuickReplyPlatform.h"
#import "../../Runtime/MFConstants.h"

static NSString * const MFQuickReplyWeChatBundleIdentifier =
    MF_NS(MF_BUNDLE_ID_WECHAT);
static NSString * const MFQuickReplyQQBundleIdentifier =
    MF_NS(MF_BUNDLE_ID_QQ);
static NSString * const MFQuickReplyDouyinBundleIdentifier =
    MF_NS(MF_BUNDLE_ID_DOUYIN);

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

NSString *MFQuickReplyPlatformProcessName(MFQuickReplyPlatform platform) {
    switch (platform) {
        case MFQuickReplyPlatformWeChat:
            return @"WeChat";
        case MFQuickReplyPlatformQQ:
            return @"QQ";
        case MFQuickReplyPlatformDouyin:
            return @"Aweme";
        case MFQuickReplyPlatformUnknown:
            return @"";
    }
    return @"";
}

BOOL MFQuickReplyPlatformProcessIdentityMatches(
    MFQuickReplyPlatform platform,
    NSString *bundleIdentifier,
    NSString *processName,
    BOOL extensionProcess
) {
    NSString *expectedBundle = MFQuickReplyPlatformBundleIdentifier(platform);
    NSString *expectedProcess = MFQuickReplyPlatformProcessName(platform);
    return !extensionProcess && platform != MFQuickReplyPlatformUnknown &&
        expectedBundle.length > 0 && expectedProcess.length > 0 &&
        [bundleIdentifier isEqualToString:expectedBundle] &&
        [processName isEqualToString:expectedProcess];
}

BOOL MFQuickReplyCurrentProcessMatchesPlatform(
    MFQuickReplyPlatform platform
) {
    NSBundle *bundle = NSBundle.mainBundle;
    BOOL extensionProcess =
        [bundle.bundlePath.pathExtension.lowercaseString isEqualToString:@"appex"];
    return MFQuickReplyPlatformProcessIdentityMatches(
        platform,
        bundle.bundleIdentifier ?: @"",
        NSProcessInfo.processInfo.processName ?: @"",
        extensionProcess
    );
}
