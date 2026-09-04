#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSString * const MFQQNotificationIdentityNamespace;
FOUNDATION_EXPORT NSString * const MFQQNotificationIdentityVersionKey;
FOUNDATION_EXPORT NSString * const MFQQNotificationIdentityKeyIDKey;
FOUNDATION_EXPORT NSString * const MFQQNotificationIdentityPseudonymKey;

FOUNDATION_EXPORT NSDictionary<NSString *, id> * _Nullable
MFQQNotificationUserInfoByAddingIdentityEnvelope(
    NSDictionary<NSString *, id> * _Nullable userInfo,
    NSString *keyID,
    NSData *pseudonym
);

FOUNDATION_EXPORT NSString * _Nullable
MFQQNotificationPseudonymCandidateFromUserInfo(id _Nullable userInfo);

/// Copies a notification content object and changes only the copy's userInfo.
/// The object must expose the public `userInfo`, `mutableCopy`, and
/// `setUserInfo:` contracts; otherwise this returns nil.
FOUNDATION_EXPORT id _Nullable
MFQQNotificationContentCopyByAddingIdentityEnvelope(
    id content,
    NSString *keyID,
    NSData *pseudonym
);

@interface MFQQNotificationIdentityEnvelopeResolution : NSObject

@property (nonatomic, assign, readonly) NSUInteger visitedNodeCount;
@property (nonatomic, assign, readonly) NSUInteger envelopeCount;
@property (nonatomic, assign, readonly) NSUInteger validEnvelopeCount;
@property (nonatomic, assign, readonly) BOOL traversalTruncated;
@property (nonatomic, assign, readonly) BOOL ambiguous;
@property (nonatomic, copy, readonly, nullable) NSString *candidate;

- (instancetype)init NS_UNAVAILABLE;

@end

/// Bounded, exact-key traversal for SpringBoard notification objects.
FOUNDATION_EXPORT MFQQNotificationIdentityEnvelopeResolution *
MFQQResolveNotificationIdentityEnvelope(id _Nullable rootObject);

NS_ASSUME_NONNULL_END
