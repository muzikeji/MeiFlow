#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// App side of a More-panel function that has no URL (QQ 收付款): SpringBoard
// opens the App in a small window, then posts the function's Darwin notice
// with the issue time as its notify state; this runs the App's own home-screen
// quick action with that title inside the window, as if the user picked it
// from the icon menu. Each request runs once, while the App is active, at most
// 10 s after it was issued; a process that starts within 3 s of a request it
// did not hear (cold start) takes it from the recorded state.
@interface MFAppShortcutPerformer : NSObject
// Observes the notices of every catalog function whose target is this App.
+ (void)installForBundleIdentifier:(NSString *)bundleIdentifier;
@end

// Testable: index of the candidate ("type", "title") whose title matches
// `title` after trimming whitespace, NSNotFound otherwise.
FOUNDATION_EXPORT NSUInteger MFAppShortcutIndexForTitle(
    NSArray<NSDictionary<NSString *, NSString *> *> *candidates, NSString *title);
// YES when the request issued at `stamp` (MFSmallWindowFunctionRequestClock
// milliseconds) is still to run at `now`: issued, not the one this process
// already took (`handledStamp`), and at most `lifetimeMilliseconds` old.
FOUNDATION_EXPORT BOOL MFAppShortcutRequestIsFresh(uint64_t stamp, uint64_t handledStamp,
                                                   uint64_t now, uint64_t lifetimeMilliseconds);
// "type|title" rows of an Info.plist UIApplicationShortcutItems value (logged
// when a title is not found), at most 16, each field cut to 80 characters.
FOUNDATION_EXPORT NSArray<NSString *> *MFAppShortcutStaticRows(id _Nullable shortcutItems);

NS_ASSUME_NONNULL_END
