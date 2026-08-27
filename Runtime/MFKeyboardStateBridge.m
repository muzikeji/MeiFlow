#import "MFKeyboardStateBridge.h"
#import "MFInterprocessBridgeCore.h"

NSNotificationName const MFKeyboardExternalizationStateDidChangeNotification =
    @"com.xcode.meiflow.keyboard-state.changed";
NSNotificationName const MFKeyboardFrameDidChangeNotification =
    @"com.xcode.meiflow.keyboard-frame.changed";
NSNotificationName const MFKeyboardDismissalRequestedNotification =
    @"com.xcode.meiflow.keyboard-dismiss.requested";

NSDictionary<NSString *, id> *MFKeyboardStateAcceptedCandidate(
    NSDictionary<NSString *, id> *candidate,
    NSDictionary<NSString *, id> *previousState,
    NSDate *receivedAt
) {
    return MFInterprocessAcceptedKeyboardExternalizationStateCandidate(
        candidate, previousState, receivedAt);
}

NSDictionary<NSString *, id> *MFKeyboardFrameAcceptedCandidate(
    NSDictionary<NSString *, id> *candidate,
    NSDictionary<NSString *, id> *keyboardState,
    NSDate *receivedAt
) {
    return MFInterprocessAcceptedKeyboardFrameCandidate(
        candidate, keyboardState, receivedAt);
}

@implementation MFKeyboardStateBridge
+ (void)publishExternalizationState:(NSDictionary<NSString *, id> *)state {
    [MFInterprocessBridgeCore
        publishKeyboardExternalizationStateDictionary:state];
}
+ (void)startClientForBundleIdentifier:(NSString *)bundleIdentifier {
    [MFInterprocessBridgeCore
        startKeyboardExternalizationClientForBundleIdentifier:
            bundleIdentifier];
}
+ (void)publishFrame:(NSDictionary<NSString *, id> *)frame {
    [MFInterprocessBridgeCore publishKeyboardFrameDictionary:frame];
}
+ (void)requestDismissalForActiveTarget {
    [MFInterprocessBridgeCore requestKeyboardDismissalForActiveTarget];
}
+ (NSDictionary<NSString *, id> *)latestExternalizationState {
    return [MFInterprocessBridgeCore
        latestKeyboardExternalizationStateDictionary];
}
@end
