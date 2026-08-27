#import "MFBarrageEventBridge.h"
#import "../Runtime/MFInterprocessBridgeCore.h"

@implementation MFBarrageEventBridge

+ (BOOL)startSpringBoardServer {
    return [MFInterprocessBridgeCore startServer];
}

+ (void)publishEvent:(NSDictionary<NSString *, id> *)event {
    [MFInterprocessBridgeCore publishEventDictionary:event];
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
