#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef void (^MFBarrageEventHandler)(NSDictionary<NSString *, id> *event);
typedef BOOL (^MFBarrageClientEligibilityHandler)(void);

FOUNDATION_EXPORT NSNotificationName const MFBarrageRenderEligibilityDidChangeNotification;
@interface MFBarrageEventBridge : NSObject
+ (void)setFullscreenEligibilityProvider:(BOOL (^)(NSString *bundleIdentifier))provider;
// SpringBoard: whether any App can show a barrage right now (the frontmost one
// is eligible); events published while none can are dropped, not buffered.
+ (void)setAudienceProvider:(BOOL (^ _Nullable)(void))provider;
+ (void)refreshFullscreenEligibility;
+ (BOOL)clientMayRender;
+ (void)invalidateClientRendering;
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
