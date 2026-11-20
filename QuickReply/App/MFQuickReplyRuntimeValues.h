#import <Foundation/Foundation.h>

@class UIImage;

NS_ASSUME_NONNULL_BEGIN

// Side-effect-free value policies used by the platform runtime slices.  This
// unit deliberately does not know about runtime/session ownership, private
// ABI admission, hooks, or transport state.
FOUNDATION_EXPORT BOOL MFQuickReplyIdentityComponentIsValid(
    NSString * _Nullable value,
    NSUInteger minimumLength
);

FOUNDATION_EXPORT NSString * _Nullable MFQuickReplyStringFromValue(id value);
FOUNDATION_EXPORT NSString *MFQuickReplyNormalizedNickname(id value);
FOUNDATION_EXPORT NSString * _Nullable MFQuickReplyHTTPSURLString(id value);

FOUNDATION_EXPORT BOOL MFQuickReplyAvatarImageHasVisualDetail(UIImage * _Nullable image);
FOUNDATION_EXPORT NSData * _Nullable MFQuickReplyNormalizedAvatarData(
    UIImage * _Nullable image
);
FOUNDATION_EXPORT NSData * _Nullable MFQuickReplyAvatarDataFromLocalPath(
    NSString * _Nullable path
);
FOUNDATION_EXPORT NSData * _Nullable MFQuickReplyPlaceholderAvatarData(
    NSString *platform
);
// The avatar of QQ's "My Computer": its list row carries no image.
FOUNDATION_EXPORT NSData * _Nullable MFQQDataLineAvatarData(void);

NS_ASSUME_NONNULL_END
