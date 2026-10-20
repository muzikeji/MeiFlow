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
// B27 (444/445): Apple UI services are UIKit .app bundles as well (BluetoothUIService,
// InputUI, the *ViewService remote view hosts) but never a windowed App; one ran
// the keyboard client and exhausted a state fetch on every publication, another
// received the keyboard hooks (device, 2026-10-20). On this iOS they live under
// /System/Library, carry SBAppTags "hidden", or have no CFBundleIcons; every real
// Apple app (Camera, Messages, Safari) has icons and no hidden tag, and stays
// admitted because it can be opened in a small window. Without a readable path
// and Info.plist an Apple bundle admits nothing. Third-party bundles are not
// judged by these markers.
NS_INLINE BOOL MFApplicationBundleIsAppleUIService(NSString *bundle, NSString *bundlePath,
                                                   NSDictionary *info) {
    if (![bundle hasPrefix:@"com.apple."]) return NO;
    if (bundlePath.length == 0 || ![info isKindOfClass:NSDictionary.class] ||
        [bundlePath containsString:@"/System/Library/"]) return YES;
    if (![info[@"CFBundleIcons"] isKindOfClass:NSDictionary.class]) return YES;
    id tags = info[@"SBAppTags"];
    return [tags isKindOfClass:NSArray.class] && [tags containsObject:@"hidden"];
}
NS_INLINE BOOL MFShouldStartApplicationSceneClientForBundle(NSString *bundle, NSString *extension, BOOL hasUIKit,
                                                            NSString *bundlePath, NSDictionary *info) {
    return MFShouldStartApplicationSceneClient(bundle, extension, hasUIKit) &&
        !MFApplicationBundleIsAppleUIService(bundle, bundlePath, info);
}
