#import <Foundation/Foundation.h>

// Runtime ABI inventory only. No private selector is invoked by this probe.
// SpringBoard writes it only with verbose diagnostics and otherwise removes a
// snapshot left by an earlier start, so a report never carries a stale one (431).
@interface MFSystemPresentationDiagnostics : NSObject
+ (NSDictionary *)snapshot;
+ (void)writeSnapshot;
+ (void)removeSnapshot;
@end
