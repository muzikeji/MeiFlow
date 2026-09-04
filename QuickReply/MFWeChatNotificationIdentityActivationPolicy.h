#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface MFWeChatNotificationIdentityActivationDecision : NSObject

@property (nonatomic, copy, readonly, nullable) NSString *clientRecordID;
@property (nonatomic, copy, readonly) NSString *reasonCode;
@property (nonatomic, assign, readonly) BOOL resolverMatched;
@property (nonatomic, assign, readonly) BOOL activationAllowed;

- (instancetype)init NS_UNAVAILABLE;

@end

/// Admits only an exact resolver match carrying a current UUID record ID.
/// Missing, ambiguous, malformed, and reason/record mismatches fail closed.
FOUNDATION_EXPORT MFWeChatNotificationIdentityActivationDecision *
MFWeChatNotificationIdentityActivationPolicyDecision(
    NSString * _Nullable resolvedClientRecordID,
    NSString *resolverReason
);

NS_ASSUME_NONNULL_END
