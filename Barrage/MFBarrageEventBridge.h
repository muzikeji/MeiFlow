#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef void (^MFBarrageEventHandler)(NSDictionary<NSString *, id> *event);
typedef BOOL (^MFBarrageClientEligibilityHandler)(void);

@interface MFBarrageEventBridge : NSObject
+ (BOOL)startSpringBoardServer;
+ (void)publishEvent:(NSDictionary<NSString *, id> *)event;
+ (void)startForegroundClientWithEligibilityHandler:
        (MFBarrageClientEligibilityHandler)eligibilityHandler
                                       eventHandler:
        (MFBarrageEventHandler)eventHandler;
@end

NS_ASSUME_NONNULL_END
