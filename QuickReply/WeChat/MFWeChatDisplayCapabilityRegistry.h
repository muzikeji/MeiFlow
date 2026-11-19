#import <Foundation/Foundation.h>
#import <objc/runtime.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSUInteger, MFWeChatDisplayCapabilityKey) {
    MFWeChatDisplayCapabilityDefaultCenter = 1,
    MFWeChatDisplayCapabilityContextGetService,
    MFWeChatDisplayCapabilityWrapperMethodSignature,
    MFWeChatDisplayCapabilitySessionCount,
    MFWeChatDisplayCapabilitySessionAtIndex,
    MFWeChatDisplayCapabilitySessionByUsername,
    MFWeChatDisplayCapabilitySessionInfoContact,
    MFWeChatDisplayCapabilitySessionInfoUsername,
    MFWeChatDisplayCapabilityIsChatSession,
    MFWeChatDisplayCapabilityIsHidden,
    MFWeChatDisplayCapabilityIsInChatBox,
    MFWeChatDisplayCapabilityNickname,
    MFWeChatDisplayCapabilityAvatar,
    // Not part of inventoryReady: a WeChat without it has no service account box.
    MFWeChatDisplayCapabilityIsInBrandServiceBox,
};

FOUNDATION_EXPORT NSArray<NSDictionary<NSString *, id> *> *
MFWeChatDisplayCapabilityDescriptors(void);

@interface MFWeChatDisplayCapabilityRegistry : NSObject

@property (nonatomic, assign, readonly) BOOL inventoryReady;
@property (nonatomic, assign, readonly) BOOL nicknameReady;
@property (nonatomic, assign, readonly) BOOL avatarReady;

+ (instancetype)resolveCurrentRuntime;
- (IMP)implementationForCapability:(MFWeChatDisplayCapabilityKey)capability;
- (NSDictionary<NSString *, id> *)decisionForCapability:
    (MFWeChatDisplayCapabilityKey)capability;

@end

NS_ASSUME_NONNULL_END
