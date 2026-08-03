#import <Foundation/Foundation.h>

@class NBNotificationEvent;

NS_ASSUME_NONNULL_BEGIN

@interface NBBarrageController : NSObject

+ (instancetype)sharedController;
- (void)prepareOverlayWindow;
- (void)enqueueNotificationEvent:(NBNotificationEvent *)event;

@end

NS_ASSUME_NONNULL_END
