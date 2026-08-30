#import <Foundation/Foundation.h>

#import "MFAccountScopeMetadataScanner.h"

NS_ASSUME_NONNULL_BEGIN

@interface MFQQAccountScopeMetadataProbe : NSObject

+ (instancetype)sharedProbe;
- (void)start;
- (void)observeVisibleControllerClassName:(NSString *)controllerClassName;

@end

FOUNDATION_EXPORT MFAccountScopeMetadataScanConfiguration *
MFQQAccountScope191Configuration(void);

NS_ASSUME_NONNULL_END
