#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// Once per App process, a few seconds after start: the App's version, its
// home-screen quick actions (static from Info.plist, dynamic from UIKit: type
// and title), its URL schemes, and whether its delegates handle a quick
// action. App configuration only, never account or chat data. Used to find
// an in-App route where a public URL is missing (QQ 收付款, 2026-10-16).
@interface MFAppShortcutDiagnostics : NSObject
+ (void)scheduleOnce;
@end

// Testable: "type|title" rows of an Info.plist UIApplicationShortcutItems value,
// at most 16, each field cut to 80 characters.
FOUNDATION_EXPORT NSArray<NSString *> *MFAppShortcutStaticRows(id _Nullable shortcutItems);
// Every scheme of a CFBundleURLTypes value, sorted and unique, at most 64.
FOUNDATION_EXPORT NSArray<NSString *> *MFAppShortcutURLSchemes(id _Nullable URLTypes);

NS_ASSUME_NONNULL_END
