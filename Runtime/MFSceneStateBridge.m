#import "MFSceneStateBridge.h"
#import "MFInterprocessBridgeCore.h"

NSNotificationName const MFSceneStateDidChangeNotification =
    @"com.xcode.meiflow.foreground-state.changed";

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

@implementation MFSceneStateBridge
+ (void)publishForegroundState:(NSDictionary<NSString *, id> *)state {
    [MFInterprocessBridgeCore publishForegroundStateDictionary:state];
}
+ (NSDictionary<NSString *, id> *)latestForegroundState {
    return [MFInterprocessBridgeCore latestForegroundStateDictionary];
}
@end
