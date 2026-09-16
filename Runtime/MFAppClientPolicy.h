#import <Foundation/Foundation.h>

// UIKit app clients supply Scene/input state independently of Barrage eligibility.
NS_INLINE BOOL MFShouldStartApplicationSceneClient(NSString *bundle, NSString *extension, BOOL hasUIKit) {
    return hasUIKit && bundle.length > 0 && [extension.lowercaseString isEqualToString:@"app"] &&
        ![bundle isEqualToString:@"com.apple.springboard"];
}
