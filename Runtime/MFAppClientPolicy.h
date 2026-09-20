#import <Foundation/Foundation.h>

// UIKit app clients supply Scene/input state independently of Barrage eligibility.
// Preferences is a settings-hook process, not a generic injected App client;
// keeping it out of this admission prevents Scene/Lifecycle/Keyboard startup
// before the narrow settings branch.
NS_INLINE BOOL MFShouldStartApplicationSceneClient(NSString *bundle, NSString *extension, BOOL hasUIKit) {
    return hasUIKit && bundle.length > 0 && [extension.lowercaseString isEqualToString:@"app"] &&
        ![bundle isEqualToString:@"com.apple.springboard"] &&
        ![bundle isEqualToString:@"com.apple.Preferences"];
}
