#import <Foundation/Foundation.h>
#import <objc/runtime.h>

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

// Process-identity-gated CBaseContact value getter. The fixed
// receiver/type/image/offset contract still closes the private invocation. The
// raw value is returned to the internal data path only; this API never logs or
// displays it and deliberately does not query the public WeChat alias field.
FOUNDATION_EXPORT MFWeChatNicknameProviderResult *
MFWeChatCopyConversationNickname(id _Nullable conversationObject);

FOUNDATION_EXPORT MFWeChatNicknameProviderResult *
MFWeChatCopyConversationNicknameUsingImplementation(
    id _Nullable conversationObject,
    IMP _Nullable admittedImplementation
);

NS_ASSUME_NONNULL_END
