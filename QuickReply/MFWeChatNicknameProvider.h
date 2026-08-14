#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSUInteger, MFWeChatNicknameProviderReason) {
    MFWeChatNicknameProviderReasonNone = 0,
    MFWeChatNicknameProviderReasonWrongExecutionContext,
    MFWeChatNicknameProviderReasonHostMismatch,
    MFWeChatNicknameProviderReasonClassUnavailable,
    MFWeChatNicknameProviderReasonReceiverMismatch,
    MFWeChatNicknameProviderReasonMethodUnavailable,
    MFWeChatNicknameProviderReasonTypeEncodingMismatch,
    MFWeChatNicknameProviderReasonArgumentCountMismatch,
    MFWeChatNicknameProviderReasonImplementationMismatch,
    MFWeChatNicknameProviderReasonImplementationImageMismatch,
    MFWeChatNicknameProviderReasonImplementationOffsetMismatch,
    MFWeChatNicknameProviderReasonInvocationException,
    MFWeChatNicknameProviderReasonResultMismatch,
    MFWeChatNicknameProviderReasonValueTooLarge
};

@interface MFWeChatNicknameProviderResult : NSObject
@property (nonatomic, assign, readonly) BOOL contractMatched;
@property (nonatomic, assign, readonly) BOOL privateInvocationPerformed;
@property (nonatomic, assign, readonly) BOOL nicknameAccepted;
@property (nonatomic, copy, readonly) NSString *nickname;
@property (nonatomic, assign, readonly) MFWeChatNicknameProviderReason reason;
@end

// Exact CBaseContact value getter proven on WeChat 8.0.75.33. The raw value
// is returned to the internal data path only; this API never logs or displays
// it and deliberately does not query the public WeChat alias field.
FOUNDATION_EXPORT MFWeChatNicknameProviderResult *
MFWeChatCopyConversationNickname(id _Nullable conversationObject);

NS_ASSUME_NONNULL_END
