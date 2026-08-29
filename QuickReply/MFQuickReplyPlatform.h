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

// Common lifecycle only. A platform adapter owns its own private selectors,
// offsets, native navigation, and exact App-version gate.
@protocol MFQuickReplyPlatformAdapter <NSObject>
@property (nonatomic, assign, readonly) MFQuickReplyPlatform platform;
- (void)start;
@end

NS_ASSUME_NONNULL_END
