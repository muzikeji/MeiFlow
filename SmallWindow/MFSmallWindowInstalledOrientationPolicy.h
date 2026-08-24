#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// Property-list-safe, read-only orientation declaration for one installed
// application. LaunchServices resolves the exact bundle URL; the bundle ID is
// revalidated before Info.plist values are accepted.
FOUNDATION_EXPORT NSDictionary<NSString *, id> *
MFSmallWindowInstalledOrientationPolicy(
    NSString *bundleIdentifier,
    NSInteger currentInterfaceOrientation
);

NS_ASSUME_NONNULL_END
