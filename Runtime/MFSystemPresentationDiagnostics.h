#import <Foundation/Foundation.h>

// Runtime ABI inventory only. No private selector is invoked by this probe.
@interface MFSystemPresentationDiagnostics : NSObject
+ (NSDictionary *)snapshot;
+ (void)writeSnapshot;
@end
