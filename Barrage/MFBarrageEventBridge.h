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
// SpringBoard: a tapped barrage, {eventIdentifier, sectionIdentifier, bundleIdentifier}, on main.
+ (void)setOpenRequestHandler:(void (^ _Nullable)(NSDictionary<NSString *, id> *request))handler;
// App: ask SpringBoard to open what the tapped barrage announced.
+ (void)requestOpenForEventIdentifier:(NSString *)eventIdentifier sectionIdentifier:(NSString *)sectionIdentifier;
+ (void)startForegroundClientWithEligibilityHandler:
        (MFBarrageClientEligibilityHandler)eligibilityHandler
                                       eventHandler:
        (MFBarrageEventHandler)eventHandler;
@end

NS_ASSUME_NONNULL_END
