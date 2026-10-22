#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSString * const
    MFQQBlacklistLivePreviewOperation;

FOUNDATION_EXPORT NSDictionary<NSString *, id> * _Nullable
MFQQBlacklistLivePreviewRequest(
    NSString *pseudonymKeyID,
    NSSet<NSData *> *blacklistedPseudonyms
);

FOUNDATION_EXPORT NSDictionary<NSString *, id> * _Nullable
MFQuickReplyBlacklistLivePreviewRequestForBundleIdentifier(
    NSString *bundleIdentifier,
    NSString *pseudonymKeyID,
    NSSet<NSData *> *blacklistedPseudonyms
);

FOUNDATION_EXPORT NSArray<NSDictionary<NSString *, id> *> *
MFQQBlacklistLivePreviewItemsFromSnapshot(
    NSDictionary<NSString *, id> * _Nullable snapshot,
    NSString *expectedPseudonymKeyID,
    NSSet<NSData *> *blacklistedPseudonyms
);

FOUNDATION_EXPORT NSArray<NSDictionary<NSString *, id> *> *
MFQQBlacklistLivePreviewItemsFromResponse(
    id _Nullable response,
    NSString *expectedPseudonymKeyID,
    NSSet<NSData *> *blacklistedPseudonyms
);

FOUNDATION_EXPORT NSArray<NSDictionary<NSString *, id> *> *
MFQQBlacklistSettingsRows(
    NSSet<NSData *> *blacklistedPseudonyms,
    NSArray<NSDictionary<NSString *, id> *> *previewItems
);

NS_ASSUME_NONNULL_END
