#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface MFSmallWindowVisiblePrototypeController : NSObject

+ (instancetype)sharedController;
- (void)showSettingsPrototype;
- (void)showShellOnlyPrototype;

@end

NS_ASSUME_NONNULL_END
