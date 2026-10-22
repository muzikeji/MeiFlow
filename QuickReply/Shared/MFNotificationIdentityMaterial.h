#import <Foundation/Foundation.h>

#import "MFQuickReplyPlatform.h"

NS_ASSUME_NONNULL_BEGIN

// The key a QQ / WeChat notification extension uses to name a notification's
// conversation by pseudonym. The main App mirrors its pseudonym key into the
// platform's App Group; the extension only reads it. One implementation for
// both platforms since 436 (audit R4b): the platform table holds the App
// Group, file name, record magic, error domain and candidate prefix, and the
// bytes on disk are unchanged. Platforms other than QQ / WeChat get nil / NO.
FOUNDATION_EXPORT NSString * _Nullable
MFNotificationIdentityMaterialFileName(MFQuickReplyPlatform platform);
FOUNDATION_EXPORT NSURL * _Nullable
MFNotificationIdentityAppGroupDirectoryURL(MFQuickReplyPlatform platform);

@interface MFNotificationIdentityKeyMaterial : NSObject

@property (nonatomic, copy, readonly) NSData *key;
@property (nonatomic, copy, readonly) NSString *keyID;

- (instancetype)init NS_UNAVAILABLE;

@end

/// Main-App-only writer. Mirrors the App's existing pseudonym key into the
/// exact App Group directory without creating a second key authority.
FOUNDATION_EXPORT BOOL MFMirrorNotificationIdentityMaterial(
    MFQuickReplyPlatform platform,
    NSData *key,
    NSString *keyID,
    NSURL *directoryURL,
    NSError * _Nullable * _Nullable error
);

/// Extension-side reader. Missing or malformed material fails closed and this
/// function never creates, repairs, or rewrites a file.
FOUNDATION_EXPORT MFNotificationIdentityKeyMaterial * _Nullable
MFLoadNotificationIdentityMaterialReadOnly(
    MFQuickReplyPlatform platform,
    NSURL *directoryURL,
    NSError * _Nullable * _Nullable error
);

/// Value-only candidate consumed by the one-time notification challenge
/// ("qqp1:" / "wxnp1:" + key ID + base64 pseudonym). It contains no raw
/// identity.
FOUNDATION_EXPORT NSString * _Nullable MFNotificationPseudonymCandidateString(
    MFQuickReplyPlatform platform,
    NSString *keyID,
    NSData *pseudonym
);

/// Domain-separated HMAC for one canonical QQ peer-UIN candidate.
FOUNDATION_EXPORT NSData * _Nullable MFQQNotificationPeerUINPseudonym(
    NSData *key,
    uint64_t peerUIN
);

/// Domain-separated HMAC for one WeChat internal username.
FOUNDATION_EXPORT NSData * _Nullable MFWeChatNotificationUsernamePseudonym(
    NSData *key,
    NSString *internalUsername
);

NS_ASSUME_NONNULL_END
