#import "MFConversationDiagnosticBridge.h"
#import "../Runtime/MFInterprocessBridgeCore.h"

@implementation MFConversationDiagnosticBridge
+ (BOOL)prepareForBundleIdentifier:(NSString *)bundleIdentifier {
    return [MFInterprocessBridgeCore
        prepareConversationDiagnosticFingerprintForBundleIdentifier:
            bundleIdentifier];
}
+ (NSString *)fingerprintForCandidate:(NSString *)candidate {
    return [MFInterprocessBridgeCore
        conversationDiagnosticFingerprintForCandidate:candidate];
}
+ (void)recordNotificationThread:(NSString *)threadIdentifier
                bundleIdentifier:(NSString *)bundleIdentifier {
    [MFInterprocessBridgeCore
        recordConversationDiagnosticNotificationThread:threadIdentifier
        bundleIdentifier:bundleIdentifier];
}
+ (NSDictionary<NSString *, id> *)compareCandidates:
        (NSDictionary<NSString *, NSString *> *)candidates
                                             bundleIdentifier:
        (NSString *)bundleIdentifier {
    return [MFInterprocessBridgeCore
        compareConversationDiagnosticCandidates:candidates
        bundleIdentifier:bundleIdentifier];
}
@end
