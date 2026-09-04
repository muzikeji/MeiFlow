#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSString * const
    MFQQNotificationIdentityMaterialFileName;
FOUNDATION_EXPORT NSURL * _Nullable
MFQQNotificationIdentityAppGroupDirectoryURL(void);

@interface MFQQNotificationIdentityKeyMaterial : NSObject

@property (nonatomic, copy, readonly) NSData *key;
@property (nonatomic, copy, readonly) NSString *keyID;

- (instancetype)init NS_UNAVAILABLE;

@end

/// Main-QQ-only writer. Mirrors existing QQ pseudonym material into the exact
/// app-group directory without creating a second key authority.
FOUNDATION_EXPORT BOOL MFQQMirrorNotificationIdentityMaterial(
    NSData *key,
    NSString *keyID,
    NSURL *directoryURL,
    NSError * _Nullable * _Nullable error
);

/// Extension-side reader. Missing or malformed material fails closed and this
/// function never creates, repairs, or rewrites a file.
FOUNDATION_EXPORT MFQQNotificationIdentityKeyMaterial * _Nullable
MFQQLoadNotificationIdentityMaterialReadOnly(
    NSURL *directoryURL,
    NSError * _Nullable * _Nullable error
);

/// Domain-separated HMAC for one canonical QQ peer-UIN candidate.
FOUNDATION_EXPORT NSData * _Nullable MFQQNotificationPeerUINPseudonym(
    NSData *key,
    uint64_t peerUIN
);

/// Value-only candidate consumed by the existing one-time notification
/// challenge. It contains no raw UIN.
FOUNDATION_EXPORT NSString * _Nullable
MFQQNotificationPseudonymCandidateString(
    NSString *keyID,
    NSData *pseudonym
);

NS_ASSUME_NONNULL_END
