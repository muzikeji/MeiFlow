#import "MFSceneStateBridge.h"
#import "MFInterprocessBridgeCore.h"

NSNotificationName const MFSceneStateDidChangeNotification =
    @"com.xcode.meiflow.foreground-state.changed";
NSNotificationName const MFContentLayoutDidChangeNotification = @"com.xcode.meiflow.content-layout.changed";

NSDictionary<NSString *, id> *MFSceneStateAcceptedCandidate(
    NSDictionary<NSString *, id> *candidate,
    NSDictionary<NSString *, id> *previousState,
    NSDate *receivedAt
) {
    return MFInterprocessAcceptedForegroundStateCandidate(
        candidate, previousState, receivedAt);
}

BOOL MFSceneStateSemanticallyEqual(
    NSDictionary<NSString *, id> *first,
    NSDictionary<NSString *, id> *second
) {
    return MFInterprocessForegroundStateSemanticallyEqual(first, second);
}

NSNotificationName const MFAppDiagnosticPulseDidReceiveNotification = @"com.xcode.meiflow.app-diagnostic-pulse";
@implementation MFSceneStateBridge
+ (void)publishDiagnosticPulse:(NSDictionary *)pulse { [MFInterprocessBridgeCore publishDiagnosticPulse:pulse]; }
+ (NSDictionary *)contentLayoutStateForBundle:(NSString *)bundle scene:(NSString *)scene pid:(NSInteger)pid {
    return [MFInterprocessBridgeCore contentLayoutStateForBundle:bundle scene:scene pid:pid];
}
+ (void)startClientWithRefreshHandler:(void (^)(void))handler {
    [MFInterprocessBridgeCore startForegroundStateRefreshClientWithHandler:handler];
}
+ (void)publishForegroundState:(NSDictionary<NSString *, id> *)state {
    [MFInterprocessBridgeCore publishForegroundStateDictionary:state];
}
+ (BOOL)hasForegroundStateDeliveryForGeneration:(uint64_t)generation {
    return [MFInterprocessBridgeCore hasForegroundStateDeliveryForGeneration:generation];
}
+ (NSDictionary<NSString *, id> *)latestForegroundState {
    return [MFInterprocessBridgeCore latestForegroundStateDictionary];
}
@end
