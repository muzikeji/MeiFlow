#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSUInteger, MFQuickReplyPlatform) {
    MFQuickReplyPlatformUnknown = 0,
    MFQuickReplyPlatformWeChat,
    MFQuickReplyPlatformQQ,
    MFQuickReplyPlatformDouyin
};

FOUNDATION_EXPORT MFQuickReplyPlatform
MFQuickReplyPlatformFromBundleIdentifier(NSString *bundleIdentifier);
FOUNDATION_EXPORT NSString *MFQuickReplyPlatformIdentifier(
    MFQuickReplyPlatform platform
);
FOUNDATION_EXPORT NSString *MFQuickReplyPlatformBundleIdentifier(
    MFQuickReplyPlatform platform
);
FOUNDATION_EXPORT NSString *MFQuickReplyPlatformProcessName(
    MFQuickReplyPlatform platform
);
FOUNDATION_EXPORT BOOL MFQuickReplyPlatformProcessIdentityMatches(
    MFQuickReplyPlatform platform,
    NSString *bundleIdentifier,
    NSString *processName,
    BOOL extensionProcess
);
FOUNDATION_EXPORT BOOL MFQuickReplyCurrentProcessMatchesPlatform(
    MFQuickReplyPlatform platform
);

// Common lifecycle only. A platform adapter admits exact process identity, then independently gates
// its private selectors, types, owners, images, offsets, receivers, bounded
// invocation, and native navigation/settled-state contracts.
@protocol MFQuickReplyPlatformAdapter <NSObject>
@property (nonatomic, assign, readonly) MFQuickReplyPlatform platform;
- (void)start;
@end

NS_ASSUME_NONNULL_END
