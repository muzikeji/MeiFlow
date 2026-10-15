#import "MFKeyboardStateBridge.h"
#import "MFConstants.h"
#import "MFInterprocessBridgeCore.h"

NSNotificationName const MFKeyboardExternalizationStateDidChangeNotification =
    MF_NS(MF_NOTIFICATION_KEYBOARD_STATE_CHANGED);
NSNotificationName const MFKeyboardFrameDidChangeNotification =
    MF_NS(MF_NOTIFICATION_KEYBOARD_FRAME_CHANGED);
NSNotificationName const MFKeyboardDismissalRequestedNotification =
    MF_NS(MF_NOTIFICATION_KEYBOARD_DISMISS_REQUESTED);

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

NSDictionary<NSString *, id> *MFKeyboardDismissalAcceptedCandidate(
    NSDictionary<NSString *, id> *candidate, NSDictionary<NSString *, id> *keyboardState,
    NSString *clientBundleIdentifier, NSDate *receivedAt
) {
    return MFInterprocessAcceptedKeyboardDismissalCandidate(
        candidate, keyboardState, clientBundleIdentifier, receivedAt);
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
+ (void)refreshClientState {
    [MFInterprocessBridgeCore refreshKeyboardExternalizationStateForClient];
}
+ (void)publishFrame:(NSDictionary<NSString *, id> *)frame {
    [MFInterprocessBridgeCore publishKeyboardFrameDictionary:frame];
}
+ (void)requestDismissalForActiveTarget {
    [MFInterprocessBridgeCore requestKeyboardDismissalForActiveTarget];
}
+ (void)requestDismissalForBundleIdentifier:(NSString *)bundleIdentifier
                            sceneIdentifier:(NSString *)sceneIdentifier
                                     reason:(NSString *)reason {
    [MFInterprocessBridgeCore requestKeyboardDismissalForBundleIdentifier:bundleIdentifier
                                                          sceneIdentifier:sceneIdentifier
                                                                   reason:reason];
}
+ (NSDictionary<NSString *, id> *)latestExternalizationState {
    return [MFInterprocessBridgeCore
        latestKeyboardExternalizationStateDictionary];
}
@end
