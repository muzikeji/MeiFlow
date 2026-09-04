#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface MFQQAIOFactoryContextMetadataProbe : NSObject

+ (instancetype)sharedProbe;
- (void)startOneShot;

@end

NS_ASSUME_NONNULL_END
