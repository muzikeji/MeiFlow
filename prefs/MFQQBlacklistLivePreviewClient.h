#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NSDictionary<NSString *, id> * _Nullable
    (^MFQQBlacklistLivePreviewSender)(NSDictionary<NSString *, id> *request);
typedef void (^MFQQBlacklistLivePreviewCompletion)(
    NSArray<NSDictionary<NSString *, id> *> *items
);

FOUNDATION_EXPORT NSArray<NSDictionary<NSString *, id> *> *
MFQQBlacklistLivePreviewFetchUsingSender(
    NSString *pseudonymKeyID,
    NSSet<NSData *> *blacklistedPseudonyms,
    MFQQBlacklistLivePreviewSender sender
);

FOUNDATION_EXPORT NSArray<NSDictionary<NSString *, id> *> *
MFQuickReplyBlacklistLivePreviewFetchUsingSender(
    NSString *bundleIdentifier,
    NSString *pseudonymKeyID,
    NSSet<NSData *> *blacklistedPseudonyms,
    MFQQBlacklistLivePreviewSender sender
);

FOUNDATION_EXPORT void MFQQFetchBlacklistLivePreview(
    NSString *pseudonymKeyID,
    NSSet<NSData *> *blacklistedPseudonyms,
    MFQQBlacklistLivePreviewCompletion completion
);

FOUNDATION_EXPORT void MFQuickReplyFetchBlacklistLivePreview(
    NSString *bundleIdentifier,
    NSString *pseudonymKeyID,
    NSSet<NSData *> *blacklistedPseudonyms,
    MFQQBlacklistLivePreviewCompletion completion
);

// Port and libSandy profile Settings uses for one conversation platform's
// preview; nil for any other bundle.
FOUNDATION_EXPORT NSDictionary<NSString *, NSString *> * _Nullable
MFBlacklistPreviewConfiguration(NSString *bundleIdentifier);

NS_ASSUME_NONNULL_END
