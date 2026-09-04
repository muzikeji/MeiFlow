#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSString * const MFWeChatNotificationIdentityNamespace;
FOUNDATION_EXPORT NSString * const MFWeChatNotificationIdentityVersionKey;
FOUNDATION_EXPORT NSString * const MFWeChatNotificationIdentityKeyIDKey;
FOUNDATION_EXPORT NSString * const MFWeChatNotificationIdentityPseudonymKey;

FOUNDATION_EXPORT NSDictionary<NSString *, id> * _Nullable
MFWeChatNotificationUserInfoByAddingIdentityEnvelope(
    NSDictionary<NSString *, id> * _Nullable userInfo,
    NSString *keyID,
    NSData *pseudonym
);

FOUNDATION_EXPORT NSString * _Nullable
MFWeChatNotificationPseudonymCandidateFromUserInfo(id _Nullable userInfo);

FOUNDATION_EXPORT id _Nullable
MFWeChatNotificationContentCopyByAddingIdentityEnvelope(
    id content,
    NSString *keyID,
    NSData *pseudonym
);

@interface MFWeChatNotificationIdentityEnvelopeResolution : NSObject

@property (nonatomic, assign, readonly) NSUInteger visitedNodeCount;
@property (nonatomic, assign, readonly) NSUInteger envelopeCount;
@property (nonatomic, assign, readonly) NSUInteger validEnvelopeCount;
@property (nonatomic, assign, readonly) BOOL traversalTruncated;
@property (nonatomic, assign, readonly) BOOL ambiguous;
@property (nonatomic, copy, readonly, nullable) NSString *candidate;

- (instancetype)init NS_UNAVAILABLE;

@end

FOUNDATION_EXPORT MFWeChatNotificationIdentityEnvelopeResolution *
MFWeChatResolveNotificationIdentityEnvelope(id _Nullable rootObject);

NS_ASSUME_NONNULL_END
