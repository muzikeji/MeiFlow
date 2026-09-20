#import "MFWeChatDisplayCapabilityRegistry+Private.h"

#import "MFABICapabilityResolver.h"

static NSDictionary<NSString *, id> *MFWeChatDescriptor(
    MFWeChatDisplayCapabilityKey key,
    NSString *className,
    NSString *selector,
    BOOL classMethod,
    NSString *owner,
    NSString *types,
    NSUInteger arguments,
    NSString *image,
    MFABICapabilityImagePolicy imagePolicy,
    NSUInteger diagnosticOffset
) {
    return @{
        @"key": @(key),
        @"class": className,
        @"selector": selector,
        @"classMethod": @(classMethod),
        @"owner": owner,
        @"types": types,
        @"arguments": @(arguments),
        @"image": image,
        @"imagePolicy": @(imagePolicy),
        @"diagnosticOffset": @(diagnosticOffset)
    };
}

NSArray<NSDictionary<NSString *, id> *> *
MFWeChatDisplayCapabilityDescriptors(void) {
    static NSArray<NSDictionary<NSString *, id> *> *descriptors;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        descriptors = @[
            MFWeChatDescriptor(MFWeChatDisplayCapabilityDefaultCenter,
                @"MMServiceCenter", @"defaultCenter", YES,
                @"MMServiceCenter", @"@@:", 2,
                @"GMLite-<16hex>-MiYou.dylib",
                MFABICapabilityImagePolicyWeChatMiYou, 3483668),
            MFWeChatDescriptor(MFWeChatDisplayCapabilityContextGetService,
                @"MMContext", @"getService:", NO, @"MMContext",
                @"@24@0:8#16", 3, @"WeChat",
                MFABICapabilityImagePolicyExact, 361882672),
            MFWeChatDescriptor(
                MFWeChatDisplayCapabilityWrapperMethodSignature,
                @"MMServiceWrapper", @"methodSignatureForSelector:", NO,
                @"MMServiceWrapper", @"@24@0:8:16", 3, @"WeChat",
                MFABICapabilityImagePolicyExact, 361826088),
            MFWeChatDescriptor(MFWeChatDisplayCapabilitySessionCount,
                @"MMNewSessionMgr", @"GetSessionCount", NO,
                @"MMNewSessionMgr", @"I16@0:8", 2, @"WeChat",
                MFABICapabilityImagePolicyExact, 64871392),
            MFWeChatDescriptor(MFWeChatDisplayCapabilitySessionAtIndex,
                @"MMNewSessionMgr", @"GetSessionAtIndex:", NO,
                @"MMNewSessionMgr", @"@20@0:8I16", 3, @"WeChat",
                MFABICapabilityImagePolicyExact, 64871456),
            MFWeChatDescriptor(MFWeChatDisplayCapabilitySessionByUsername,
                @"MMNewSessionMgr", @"GetSessionByUserName:", NO,
                @"MMNewSessionMgr", @"@24@0:8@16", 3, @"WeChat",
                MFABICapabilityImagePolicyExact, 64873332),
            MFWeChatDescriptor(MFWeChatDisplayCapabilitySessionInfoContact,
                @"MMSessionInfo", @"m_contact", NO, @"MMSessionInfo",
                @"@16@0:8", 2, @"WeChat",
                MFABICapabilityImagePolicyExact, 66321956),
            MFWeChatDescriptor(MFWeChatDisplayCapabilitySessionInfoUsername,
                @"MMSessionInfo", @"m_nsUserName", NO, @"MMSessionInfo",
                @"@16@0:8", 2, @"WeChat",
                MFABICapabilityImagePolicyExact, 66321860),
            MFWeChatDescriptor(MFWeChatDisplayCapabilityIsChatSession,
                @"MMSessionInfo", @"isChatSession", NO, @"MMSessionInfo",
                @"B16@0:8", 2, @"WeChat",
                MFABICapabilityImagePolicyExact, 66321620),
            MFWeChatDescriptor(MFWeChatDisplayCapabilityIsHidden,
                @"MMSessionInfo", @"isHidden", NO, @"MMSessionInfo",
                @"B16@0:8", 2, @"WeChat",
                MFABICapabilityImagePolicyExact, 66321240),
            MFWeChatDescriptor(MFWeChatDisplayCapabilityIsInChatBox,
                @"MMSessionInfo", @"isInChatBox", NO, @"MMSessionInfo",
                @"B16@0:8", 2, @"WeChat",
                MFABICapabilityImagePolicyExact, 66320888),
            MFWeChatDescriptor(MFWeChatDisplayCapabilityNickname,
                @"CContact", @"m_nsNickName", NO, @"CContact",
                @"@16@0:8", 2, @"GMLite-<16hex>-MiYou.dylib",
                MFABICapabilityImagePolicyWeChatMiYou, 13279536),
            MFWeChatDescriptor(MFWeChatDisplayCapabilityAvatar,
                @"CContact", @"getContactHeadImage", NO, @"CBaseContact",
                @"@16@0:8", 2, @"WeChat",
                MFABICapabilityImagePolicyExact, 13291472)
        ];
    });
    return descriptors;
}

@interface MFWeChatDisplayCapabilityRegistry ()
@property (nonatomic, copy)
    NSDictionary<NSNumber *, NSValue *> *implementations;
@property (nonatomic, copy)
    NSDictionary<NSNumber *, NSDictionary<NSString *, id> *> *decisions;
@property (nonatomic, assign, readwrite) BOOL inventoryReady;
@property (nonatomic, assign, readwrite) BOOL nicknameReady;
@property (nonatomic, assign, readwrite) BOOL avatarReady;
- (instancetype)initWithImplementations:
    (NSDictionary<NSNumber *, NSValue *> *)implementations
    decisions:(NSDictionary<NSNumber *, NSDictionary<NSString *, id> *> *)decisions;
@end

@implementation MFWeChatDisplayCapabilityRegistry

- (instancetype)initWithImplementations:
        (NSDictionary<NSNumber *, NSValue *> *)implementations
        decisions:
        (NSDictionary<NSNumber *, NSDictionary<NSString *, id> *> *)decisions {
    self = [super init];
    if (self != nil) {
        NSMutableDictionary<NSNumber *, NSValue *> *safe =
            [NSMutableDictionary dictionary];
        for (NSNumber *key in implementations) {
            NSUInteger value = key.unsignedIntegerValue;
            const void *pointer = implementations[key].pointerValue;
            if (value >= MFWeChatDisplayCapabilityDefaultCenter &&
                value <= MFWeChatDisplayCapabilityAvatar &&
                pointer != NULL) {
                safe[key] = [NSValue valueWithPointer:pointer];
            }
        }
        _implementations = [safe copy];
        _decisions = [decisions copy] ?: @{};
        BOOL (^has)(MFWeChatDisplayCapabilityKey) =
            ^BOOL(MFWeChatDisplayCapabilityKey key) {
            return safe[@(key)].pointerValue != NULL;
        };
        _inventoryReady =
            has(MFWeChatDisplayCapabilityContextGetService) &&
            has(MFWeChatDisplayCapabilityWrapperMethodSignature) &&
            has(MFWeChatDisplayCapabilitySessionCount) &&
            has(MFWeChatDisplayCapabilitySessionAtIndex) &&
            has(MFWeChatDisplayCapabilitySessionInfoContact) &&
            has(MFWeChatDisplayCapabilitySessionInfoUsername) &&
            has(MFWeChatDisplayCapabilityIsChatSession) &&
            has(MFWeChatDisplayCapabilityIsHidden) &&
            has(MFWeChatDisplayCapabilityIsInChatBox);
        _nicknameReady = has(MFWeChatDisplayCapabilityNickname);
        _avatarReady = has(MFWeChatDisplayCapabilityAvatar);
    }
    return self;
}

+ (instancetype)resolveCurrentRuntime {
    NSMutableDictionary *implementations = [NSMutableDictionary dictionary];
    NSMutableDictionary *decisions = [NSMutableDictionary dictionary];
    for (NSDictionary<NSString *, id> *descriptor in
            MFWeChatDisplayCapabilityDescriptors()) {
        IMP implementation = NULL;
        NSDictionary *decision = MFABICapabilityResolve(
            descriptor[@"class"], descriptor[@"selector"],
            [descriptor[@"classMethod"] boolValue], descriptor[@"owner"],
            descriptor[@"types"],
            [descriptor[@"arguments"] unsignedIntegerValue],
            descriptor[@"image"],
            (MFABICapabilityImagePolicy)
                [descriptor[@"imagePolicy"] unsignedIntegerValue],
            descriptor[@"diagnosticOffset"], &implementation);
        NSNumber *key = descriptor[@"key"];
        // Nickname ownership moved between the injected MiYou image and the
        // WeChat image. Keep the historical descriptor above, but admit the
        // current app-owned CContact implementation through the same runtime
        // capability contract when the legacy image is absent.
        if (implementation == NULL &&
            [key unsignedIntegerValue] == MFWeChatDisplayCapabilityNickname) {
            decision = MFABICapabilityResolve(
                @"CContact", @"m_nsNickName", NO, @"CContact",
                @"@16@0:8", 2, @"WeChat",
                MFABICapabilityImagePolicyExact, nil, &implementation);
        }
        decisions[key] = decision ?: @{};
        if (implementation != NULL) {
            implementations[key] = [NSValue valueWithPointer:
                (const void *)implementation];
        }
    }
    return [[self alloc] initWithImplementations:implementations
                                        decisions:decisions];
}

- (IMP)implementationForCapability:(MFWeChatDisplayCapabilityKey)capability {
    return (IMP)self.implementations[@(capability)].pointerValue;
}

- (NSDictionary<NSString *, id> *)decisionForCapability:
        (MFWeChatDisplayCapabilityKey)capability {
    return self.decisions[@(capability)] ?: @{};
}

@end

#if defined(MF_WECHAT_DISPLAY_CAPABILITY_TESTING)
@implementation MFWeChatDisplayCapabilityRegistry (Testing)
+ (instancetype)registryForTestingImplementations:
        (NSDictionary<NSNumber *, NSValue *> *)implementations {
    return [[self alloc] initWithImplementations:implementations ?: @{}
                                        decisions:@{}];
}
@end
#endif
