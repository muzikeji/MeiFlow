#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// Key material: MFQuickReplyPseudonymKeyMaterial with magic "MFWXKEY1" in
// WeChat's standard defaults (435).
FOUNDATION_EXPORT NSData * _Nullable MFWeChatStableSessionPseudonym(
    NSData *key,
    NSString *internalUsername
);

NS_ASSUME_NONNULL_END
