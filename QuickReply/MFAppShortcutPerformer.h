#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// App side of a More-panel function that has no URL (QQ 收付款): SpringBoard
// opens the App in a small window, then posts the function's Darwin notice;
// this runs the App's own home-screen quick action with that title inside the
// window, as if the user picked it from the icon menu. Acts only while the
// App is active, waiting up to 3 s for that.
@interface MFAppShortcutPerformer : NSObject
// Observes the notices of every catalog function whose target is this App.
+ (void)installForBundleIdentifier:(NSString *)bundleIdentifier;
@end

// Testable: index of the candidate ("type", "title") whose title matches
// `title` after trimming whitespace, NSNotFound otherwise.
FOUNDATION_EXPORT NSUInteger MFAppShortcutIndexForTitle(
    NSArray<NSDictionary<NSString *, NSString *> *> *candidates, NSString *title);

NS_ASSUME_NONNULL_END
