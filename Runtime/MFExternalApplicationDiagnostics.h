#import <Foundation/Foundation.h>
#import "MFNativeApplicationRouter.h"
@interface MFExternalApplicationDiagnostics : NSObject
+ (void)start;
+ (void)setNativeRouter:(MFNativeApplicationRouter *)router;
@end
