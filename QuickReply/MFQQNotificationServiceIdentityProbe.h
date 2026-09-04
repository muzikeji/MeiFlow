#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef void (^MFQQNotificationServiceContentHandler)(
    id _Nullable content
);
typedef void (^MFQQNotificationServiceContentObserver)(
    id _Nullable content,
    BOOL willForward
);
typedef id _Nullable (^MFQQNotificationServiceContentTransformer)(
    id _Nullable content
);

/// Exact process gate for QQ's Notification Service extension.
FOUNDATION_EXPORT BOOL MFQQNotificationServiceProcessIdentityMatches(
    NSString *bundleIdentifier,
    NSString *processName,
    NSString *bundlePathExtension
);

/// Returns bounded metadata for known QQ push fields. The result contains only
/// counts, types, lengths, digit/category shapes, and traversal status.
FOUNDATION_EXPORT NSDictionary<NSString *, id> *
MFQQNotificationServiceUserInfoShape(id _Nullable userInfo);

/// Encodes a shape report as short, single-line, value-free log rows. The
/// first row is the overall traversal summary; later rows describe only fixed
/// known fields that were present.
FOUNDATION_EXPORT NSArray<NSString *> *
MFQQNotificationServiceShapeLogRows(
    NSDictionary<NSString *, id> *shape
);

/// Wraps the system handler without copying or modifying its content object.
/// If the extension calls the wrapper more than once, only the first call is
/// forwarded while every attempt remains observable as metadata.
FOUNDATION_EXPORT MFQQNotificationServiceContentHandler _Nullable
MFQQNotificationServiceWrapContentHandler(
    MFQQNotificationServiceContentHandler _Nullable handler,
    MFQQNotificationServiceContentObserver _Nullable observer
);

FOUNDATION_EXPORT MFQQNotificationServiceContentHandler _Nullable
MFQQNotificationServiceWrapContentHandlerWithTransformer(
    MFQQNotificationServiceContentHandler _Nullable handler,
    MFQQNotificationServiceContentObserver _Nullable observer,
    MFQQNotificationServiceContentTransformer _Nullable transformer
);

/// Production producer boundary. Returns a copied content object containing only the
/// namespaced pseudonym envelope, or nil so the caller can forward the
/// original content unchanged.
FOUNDATION_EXPORT id _Nullable
MFQQNotificationServiceContentByAttachingIdentityEnvelope(
    id content,
    NSURL *materialDirectoryURL,
    uint64_t referenceUnixTime,
    NSString * _Nullable * _Nullable reasonCode
);

@interface MFQQNotificationServiceIdentityProbe : NSObject

+ (instancetype)sharedProbe;
- (void)installIfPossible;

@end

NS_ASSUME_NONNULL_END
