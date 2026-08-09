#import <Foundation/Foundation.h>

@class MFNotificationEvent;

NS_ASSUME_NONNULL_BEGIN

@interface MFBarrageController : NSObject

+ (instancetype)sharedController;
- (void)enqueueNotificationEvent:(MFNotificationEvent *)event
                    configuration:(nullable NSDictionary<NSString *, id> *)configuration;

@end

NS_ASSUME_NONNULL_END
