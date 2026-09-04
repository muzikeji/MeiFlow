#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef void (^MFWeChatNotificationServiceContentHandler)(
    id _Nullable content
);
typedef void (*MFWeChatNotificationServiceInnerIMP)(
    id receiver,
    SEL selector,
    id _Nullable content,
    id _Nullable userInfo,
    MFWeChatNotificationServiceContentHandler _Nullable handler
);
typedef void (^MFWeChatNotificationServiceShapeObserver)(
    NSDictionary<NSString *, id> *shape
);
typedef id _Nullable (^MFWeChatNotificationServiceContentTransformer)(
    id _Nullable content
);

FOUNDATION_EXPORT BOOL
MFWeChatNotificationServiceProcessIdentityMatches(
    NSString *bundleIdentifier,
    NSString *processName,
    NSString *bundlePathExtension
);

/// Returns only bounded type/length metadata for the fixed fields proven by
/// the current WeChat Notification Service binary. No payload value is copied
/// into the result.
FOUNDATION_EXPORT NSDictionary<NSString *, id> *
MFWeChatNotificationServiceUserInfoShape(id _Nullable userInfo);

FOUNDATION_EXPORT NSArray<NSString *> *
MFWeChatNotificationServiceShapeLogRows(
    NSDictionary<NSString *, id> *shape
);

/// Testable forwarding seam used by the production hook. The observer runs
/// once, then the exact receiver, selector, content, userInfo and handler
/// argument supplied by the caller are forwarded once. Production supplies a
/// one-shot handler wrapper that may transform only the final content copy.
FOUNDATION_EXPORT void
MFWeChatNotificationServiceObserveAndForwardInnerInvocation(
    id receiver,
    SEL selector,
    id _Nullable content,
    id _Nullable userInfo,
    MFWeChatNotificationServiceContentHandler _Nullable handler,
    MFWeChatNotificationServiceInnerIMP _Nullable original,
    MFWeChatNotificationServiceShapeObserver _Nullable observer
);

FOUNDATION_EXPORT MFWeChatNotificationServiceContentHandler _Nullable
MFWeChatNotificationServiceWrapContentHandlerWithTransformer(
    MFWeChatNotificationServiceContentHandler _Nullable handler,
    MFWeChatNotificationServiceContentTransformer _Nullable transformer
);

FOUNDATION_EXPORT id _Nullable
MFWeChatNotificationServiceContentByAttachingIdentityEnvelope(
    id content,
    NSString *internalUsername,
    NSURL *materialDirectoryURL,
    NSString * _Nullable * _Nullable reasonCode
);

@interface MFWeChatNotificationServiceIdentityProbe : NSObject

+ (instancetype)sharedProbe;
- (void)installIfPossible;

@end

NS_ASSUME_NONNULL_END
