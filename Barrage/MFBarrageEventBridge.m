#import "MFBarrageEventBridge.h"
#import "../Runtime/MFInterprocessBridgeCore.h"

NSNotificationName const MFBarrageRenderEligibilityDidChangeNotification = @"com.xcode.meiflow.barrage-render.changed";
@implementation MFBarrageEventBridge
+ (void)setFullscreenEligibilityProvider:(BOOL (^)(NSString *))provider {
    [MFInterprocessBridgeCore setBarrageEligibilityProvider:provider];
}
+ (void)setAudienceProvider:(BOOL (^)(void))provider {
    [MFInterprocessBridgeCore setBarrageAudienceProvider:provider];
}
+ (void)refreshFullscreenEligibility { [MFInterprocessBridgeCore refreshBarrageEligibility]; }
+ (BOOL)clientMayRender { return [MFInterprocessBridgeCore clientMayRenderBarrage]; }
+ (void)invalidateClientRendering { [MFInterprocessBridgeCore invalidateClientBarrageRendering]; }


+ (void)publishEvent:(NSDictionary<NSString *, id> *)event {
    [MFInterprocessBridgeCore publishEventDictionary:event];
}

+ (void)setOpenRequestHandler:(void (^)(NSDictionary<NSString *, id> *))handler {
    [MFInterprocessBridgeCore setBarrageOpenRequestHandler:handler];
}

+ (void)requestOpenForEventIdentifier:(NSString *)eventIdentifier sectionIdentifier:(NSString *)sectionIdentifier {
    [MFInterprocessBridgeCore requestBarrageOpenWithEventIdentifier:eventIdentifier sectionIdentifier:sectionIdentifier];
}

+ (void)startForegroundClientWithEligibilityHandler:
        (MFBarrageClientEligibilityHandler)eligibilityHandler
                                       eventHandler:
        (MFBarrageEventHandler)eventHandler {
    [MFInterprocessBridgeCore
        startClientWithEligibilityHandler:eligibilityHandler
                             eventHandler:eventHandler];
}

@end
