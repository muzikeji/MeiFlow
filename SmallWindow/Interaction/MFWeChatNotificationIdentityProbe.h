#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NSString * _Nullable (^MFWeChatNotificationIdentityMatcher)(
    NSString *candidate
);
typedef NSString * _Nullable (^MFNotificationIdentityFingerprintProvider)(
    NSString *candidate
);
typedef NSArray<NSData *> * _Nullable (^MFNotificationIdentityTokenProvider)(
    NSString *candidate,
    NSString *path
);

/// Bounded, read-only inspection of a notification object graph. Candidate
/// values are supplied only to `matcher`; the returned diagnostic summaries
/// contain paths, types, lengths, and match counts, never candidate contents.
FOUNDATION_EXPORT NSDictionary<NSString *, id> *
MFWeChatNotificationIdentityDiagnostic(
    id rootObject,
    MFWeChatNotificationIdentityMatcher _Nullable matcher
);

/// Adds bounded path + opaque fingerprint rows for identity-shaped candidates.
/// The provider owns token construction; raw candidate values are never
/// returned by this function.
FOUNDATION_EXPORT NSDictionary<NSString *, id> *
MFWeChatNotificationIdentityDiagnosticWithFingerprintProvider(
    id rootObject,
    MFWeChatNotificationIdentityMatcher _Nullable matcher,
    MFNotificationIdentityFingerprintProvider _Nullable fingerprintProvider
);

/// Bounded production traversal for a one-time notification lookup challenge.
/// Only 32-byte provider tokens are returned; paths, candidate values, and
/// notification content never enter the result.
FOUNDATION_EXPORT NSDictionary<NSString *, id> *
MFNotificationIdentityChallengeDiagnostic(
    id rootObject,
    MFNotificationIdentityTokenProvider tokenProvider
);

NS_ASSUME_NONNULL_END
