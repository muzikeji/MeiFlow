#import <Foundation/Foundation.h>

@class MFNotificationEvent;

NS_ASSUME_NONNULL_BEGIN

@interface MFBarrageController : NSObject

+ (instancetype)sharedController;
@property (nonatomic, copy, nullable) BOOL (^renderEligibilityHandler)(void);
// A tap on a scrolling label; touches anywhere else reach the App untouched.
@property (nonatomic, copy, nullable) void (^tapHandler)(MFNotificationEvent *event);
- (void)enqueueNotificationEvent:(MFNotificationEvent *)event
                    configuration:(nullable NSDictionary<NSString *, id> *)configuration;
// Removes queued and currently animated labels when the host App loses its
// foreground surface. The next event starts from a clean overlay generation.
- (void)cancelAndClear;

@end

NS_ASSUME_NONNULL_END
