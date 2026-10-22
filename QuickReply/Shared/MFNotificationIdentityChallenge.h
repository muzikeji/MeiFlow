#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Returns a 32-byte, platform-domain-separated token for one bounded identity
/// candidate. Only QQ and WeChat are admitted; Douyin retains its legacy Store
/// identity contract.
FOUNDATION_EXPORT NSData * _Nullable MFNotificationIdentityChallengeToken(
    NSData *challengeKey,
    NSString *candidate,
    NSString *bundleIdentifier
);

/// Resolves a one-time challenge against current process-local records. Every
/// record contains exactly clientRecordID and identityCandidates. Raw identity
/// values remain in the App process; only the current-generation record UUID is
/// returned. Zero and multiple matches fail closed with distinct reason codes.
FOUNDATION_EXPORT NSString * _Nullable
MFNotificationIdentityResolveUniqueClientRecordID(
    NSData *challengeKey,
    NSArray<NSData *> *candidateTokens,
    NSArray<NSDictionary<NSString *, id> *> *currentRecords,
    NSString *bundleIdentifier,
    NSString * _Nullable * _Nullable reasonCode
);

NS_ASSUME_NONNULL_END
