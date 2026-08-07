#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface MFSmallWindowLifecycleProbe : NSObject

+ (instancetype)sharedProbe;
- (void)startSettingsSceneLifecycleCapture;

@end

NS_ASSUME_NONNULL_END
