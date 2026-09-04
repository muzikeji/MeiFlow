#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface MFQQNotificationIdentityActivationDecision : NSObject

@property (nonatomic, copy, readonly, nullable) NSString *clientRecordID;
@property (nonatomic, copy, readonly) NSString *reasonCode;
@property (nonatomic, assign, readonly) BOOL activationAllowed;
@property (nonatomic, assign, readonly) BOOL matchedC2C;
@property (nonatomic, assign, readonly) BOOL matchedGroup;

- (instancetype)init NS_UNAVAILABLE;

@end

/// Admits exactly one current C2C or group record. Unknown, ambiguous, stale,
/// and invalid results always return a nil record ID with a negative reason.
FOUNDATION_EXPORT MFQQNotificationIdentityActivationDecision *
MFQQNotificationIdentityActivationPolicyDecision(
    NSString * _Nullable resolvedClientRecordID,
    NSString *resolverReason,
    NSDictionary<NSString *, NSNumber *> *chatTypesByClientRecordID
);

NS_ASSUME_NONNULL_END
