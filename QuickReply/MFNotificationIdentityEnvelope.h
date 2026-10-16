#import <Foundation/Foundation.h>

#import "MFQuickReplyPlatform.h"

NS_ASSUME_NONNULL_BEGIN

// The identity envelope a QQ / WeChat notification extension adds to a
// notification's userInfo (version 1, key ID, 32-byte pseudonym under the
// platform's namespace), and the bounded traversal SpringBoard uses to find
// it again. One implementation for both platforms since 436 (audit R4a); the
// keys below are the platform table and unchanged on the wire. Platforms
// other than QQ / WeChat get nil.
FOUNDATION_EXPORT NSString * const MFQQNotificationIdentityNamespace;
FOUNDATION_EXPORT NSString * const MFQQNotificationIdentityVersionKey;
FOUNDATION_EXPORT NSString * const MFQQNotificationIdentityKeyIDKey;
FOUNDATION_EXPORT NSString * const MFQQNotificationIdentityPseudonymKey;
FOUNDATION_EXPORT NSString * const MFWeChatNotificationIdentityNamespace;
FOUNDATION_EXPORT NSString * const MFWeChatNotificationIdentityVersionKey;
FOUNDATION_EXPORT NSString * const MFWeChatNotificationIdentityKeyIDKey;
FOUNDATION_EXPORT NSString * const MFWeChatNotificationIdentityPseudonymKey;

FOUNDATION_EXPORT NSDictionary<NSString *, id> * _Nullable
MFNotificationUserInfoByAddingIdentityEnvelope(
    MFQuickReplyPlatform platform,
    NSDictionary<NSString *, id> * _Nullable userInfo,
    NSString *keyID,
    NSData *pseudonym
);

FOUNDATION_EXPORT NSString * _Nullable
MFNotificationPseudonymCandidateFromUserInfo(
    MFQuickReplyPlatform platform,
    id _Nullable userInfo
);

/// Copies a notification content object and changes only the copy's userInfo.
/// The object must expose the public `userInfo`, `mutableCopy`, and
/// `setUserInfo:` contracts; otherwise this returns nil.
FOUNDATION_EXPORT id _Nullable
MFNotificationContentCopyByAddingIdentityEnvelope(
    MFQuickReplyPlatform platform,
    id content,
    NSString *keyID,
    NSData *pseudonym
);

@interface MFNotificationIdentityEnvelopeResolution : NSObject

@property (nonatomic, assign, readonly) NSUInteger visitedNodeCount;
@property (nonatomic, assign, readonly) NSUInteger envelopeCount;
@property (nonatomic, assign, readonly) NSUInteger validEnvelopeCount;
@property (nonatomic, assign, readonly) BOOL traversalTruncated;
@property (nonatomic, assign, readonly) BOOL ambiguous;
@property (nonatomic, copy, readonly, nullable) NSString *candidate;

- (instancetype)init NS_UNAVAILABLE;

@end

/// Bounded, exact-key traversal for SpringBoard notification objects.
FOUNDATION_EXPORT MFNotificationIdentityEnvelopeResolution *
MFResolveNotificationIdentityEnvelope(
    MFQuickReplyPlatform platform,
    id _Nullable rootObject
);

NS_ASSUME_NONNULL_END
