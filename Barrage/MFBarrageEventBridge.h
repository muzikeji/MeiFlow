#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef void (^MFBarrageEventHandler)(NSDictionary<NSString *, id> *event);
typedef BOOL (^MFBarrageClientEligibilityHandler)(void);

FOUNDATION_EXPORT NSNotificationName const MFBarrageRenderEligibilityDidChangeNotification;
@interface MFBarrageEventBridge : NSObject
+ (void)setFullscreenEligibilityProvider:(BOOL (^)(NSString *bundleIdentifier))provider;
+ (void)refreshFullscreenEligibility;
+ (BOOL)clientMayRender;
+ (void)invalidateClientRendering;
+ (BOOL)startSpringBoardServer;
+ (void)publishEvent:(NSDictionary<NSString *, id> *)event;
+ (void)startForegroundClientWithEligibilityHandler:
        (MFBarrageClientEligibilityHandler)eligibilityHandler
                                       eventHandler:
        (MFBarrageEventHandler)eventHandler;
@end

NS_ASSUME_NONNULL_END
