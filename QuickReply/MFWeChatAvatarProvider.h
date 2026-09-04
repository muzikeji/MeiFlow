#import "MFWeChatAvatarCachePolicy.h"

#import <Foundation/Foundation.h>
#import <objc/runtime.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSUInteger, MFWeChatAvatarProviderReason) {
    MFWeChatAvatarProviderReasonNone = 0,
    MFWeChatAvatarProviderReasonWrongExecutionContext,
    MFWeChatAvatarProviderReasonHostMismatch,
    MFWeChatAvatarProviderReasonClassUnavailable,
    MFWeChatAvatarProviderReasonReceiverMismatch,
    MFWeChatAvatarProviderReasonMethodUnavailable,
    MFWeChatAvatarProviderReasonSubclassOverride,
    MFWeChatAvatarProviderReasonTypeEncodingMismatch,
    MFWeChatAvatarProviderReasonArgumentCountMismatch,
    MFWeChatAvatarProviderReasonImplementationMismatch,
    MFWeChatAvatarProviderReasonImplementationImageMismatch,
    MFWeChatAvatarProviderReasonImplementationOffsetMismatch,
    MFWeChatAvatarProviderReasonInvocationException,
    MFWeChatAvatarProviderReasonResultMismatch,
    MFWeChatAvatarProviderReasonEncodingFailed,
    MFWeChatAvatarProviderReasonPayloadTooLarge
};

@interface MFWeChatAvatarProviderResult : NSObject

@property (nonatomic, assign, readonly) BOOL contractMatched;
@property (nonatomic, assign, readonly) BOOL privateInvocationPerformed;
@property (nonatomic, assign, readonly) BOOL avatarAccepted;
@property (nonatomic, assign, readonly) BOOL cacheHit;
@property (nonatomic, assign, readonly)
    MFWeChatAvatarCacheDecision cacheDecision;
@property (nonatomic, copy, readonly, nullable) NSData *avatarData;
@property (nonatomic, assign, readonly) NSUInteger sourcePixelWidth;
@property (nonatomic, assign, readonly) NSUInteger sourcePixelHeight;
@property (nonatomic, assign, readonly) MFWeChatAvatarProviderReason reason;

@end

// Process-identity-gated, main-thread-only conversion of WeChat's
// already-resolved native contact avatar into bounded image bytes. Its private
// getter remains closed by the fixed receiver/type/image/offset contract. It
// does not read or return a username, display name, URL, message, database row,
// or native object.
FOUNDATION_EXPORT MFWeChatAvatarProviderResult *
MFWeChatCopyConversationAvatar(id _Nullable conversationObject);

FOUNDATION_EXPORT MFWeChatAvatarProviderResult *
MFWeChatCopyConversationAvatarUsingImplementation(
    id _Nullable conversationObject,
    IMP _Nullable admittedImplementation
);

@interface MFWeChatAvatarProviderCache : NSObject

- (MFWeChatAvatarProviderResult *)avatarForConversationObject:
        (id _Nullable)conversationObject
                                  admittedImplementation:
        (IMP _Nullable)admittedImplementation
                                                cacheKey:
        (NSString *)cacheKey;
- (NSUInteger)retainOnlyCacheKeys:(NSSet<NSString *> *)cacheKeys;

@end

NS_ASSUME_NONNULL_END
