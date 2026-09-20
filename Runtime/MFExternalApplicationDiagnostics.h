#import <Foundation/Foundation.h>
#import "MFNativeApplicationRouter.h"
@interface MFExternalApplicationDiagnostics : NSObject
/// Installs every ABI-compatible diagnostic hook that is currently available.
/// This method is intentionally retryable: SpringBoard calls it once before
/// the native router exists and once after the router is bound.
+ (void)installHooksIfNeeded;
+ (void)setNativeRouter:(MFNativeApplicationRouter *)router;
@end
