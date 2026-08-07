#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface MFSceneLifecycleTransactionExperiment : NSObject

+ (instancetype)sharedExperiment;
- (void)startSettingsSceneExperiment;

@end

NS_ASSUME_NONNULL_END
