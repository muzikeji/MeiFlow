#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// Key material: MFQuickReplyPseudonymKeyMaterial, name "qq", magic
// "MFQQKEY1" (435).
FOUNDATION_EXPORT NSData * _Nullable MFQQStableSessionPseudonym(
    NSData *key,
    int32_t chatType,
    NSString *peerUID,
    int64_t peerUIN
);

NS_ASSUME_NONNULL_END
