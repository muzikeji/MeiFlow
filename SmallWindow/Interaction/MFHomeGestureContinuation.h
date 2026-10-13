#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// SpringBoard (iOS 17.1.1 21B91) decides how its Home gesture ends in
// SBHomeGestureSwitcherModifier. A committed Full -> floating intent arms one
// continuation for the gesture already in flight: while armed the gesture
// cannot fly in the App Switcher, and its end - including the cancellation
// the shrink's system-gesture assertion causes - resolves to HomeScreen. So
// SpringBoard finishes the Home animation the user was already watching
// instead of springing the App back and then jumping Home.
//
// Hooks install once, only when every selector has its exact 21B91 ABI.
@interface MFHomeGestureContinuation : NSObject

+ (BOOL)isAvailable;
// Arms the next Home gesture end. Expires on its own if the gesture never ends.
+ (BOOL)armForBundleIdentifier:(NSString *)bundleIdentifier;
+ (void)disarmWithReason:(NSString *)reason;
+ (BOOL)isArmed;
// The armed gesture for `bundleIdentifier` ended as a Home transition within
// the last `interval` seconds; SpringBoard is already animating Home.
+ (BOOL)continuedToHomeForBundleIdentifier:(NSString *)bundleIdentifier
                                    within:(NSTimeInterval)interval;
+ (NSDictionary<NSString *, id> *)diagnosticSnapshot;

@end

NS_ASSUME_NONNULL_END
