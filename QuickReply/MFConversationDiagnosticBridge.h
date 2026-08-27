#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface MFConversationDiagnosticBridge : NSObject
+ (BOOL)prepareForBundleIdentifier:(NSString *)bundleIdentifier;
+ (nullable NSString *)fingerprintForCandidate:(NSString *)candidate;
+ (void)recordNotificationThread:(NSString *)threadIdentifier
                bundleIdentifier:(NSString *)bundleIdentifier;
+ (nullable NSDictionary<NSString *, id> *)compareCandidates:
        (NSDictionary<NSString *, NSString *> *)candidates
                                             bundleIdentifier:
        (NSString *)bundleIdentifier;
@end

NS_ASSUME_NONNULL_END
