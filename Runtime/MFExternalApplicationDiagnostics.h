#import <Foundation/Foundation.h>
#import "MFNativeApplicationRouter.h"
@interface MFExternalApplicationDiagnostics : NSObject
/// Installs every ABI-compatible diagnostic hook that is currently available.
/// This method is intentionally retryable: SpringBoard calls it once before
/// the native router exists and once after the router is bound.
+ (void)installHooksIfNeeded;
+ (void)setNativeRouter:(MFNativeApplicationRouter *)router;
/// The next SpringBoard-issued open of `target` (a More-panel function) opens
/// in a Lightweight window; see -[MFNativeApplicationRouter expectFunctionOpenForTarget:lifetime:].
/// NO when the native router is not bound yet.
+ (BOOL)expectFunctionOpenForTarget:(NSString *)target;
/// Same, with `delivered` (main thread, once): YES once the App received the
/// open inside its window. Runs NO at once when the router is not bound.
+ (BOOL)expectFunctionOpenForTarget:(NSString *)target delivered:(void (^)(BOOL accepted))delivered;
@end
