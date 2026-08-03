#import <Foundation/Foundation.h>

@class MFNotificationEvent;

NS_ASSUME_NONNULL_BEGIN

@interface MFBarrageController : NSObject

+ (instancetype)sharedController;
- (void)enqueueNotificationEvent:(MFNotificationEvent *)event;

@end

NS_ASSUME_NONNULL_END
