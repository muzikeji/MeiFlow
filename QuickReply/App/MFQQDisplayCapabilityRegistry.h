#import <Foundation/Foundation.h>
#import <objc/runtime.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSUInteger, MFQQDisplayCapabilityKey) {
    MFQQDisplayCapabilityListPart = 1,
    MFQQDisplayCapabilitySessionRawData,
    MFQQDisplayCapabilityPeerUID,
    MFQQDisplayCapabilityPeerUINSigned,
    MFQQDisplayCapabilityChatTypeSigned,
    MFQQDisplayCapabilityPeerName,
    MFQQDisplayCapabilityAvatarPath,
    MFQQDisplayCapabilityUnreadCount,
    MFQQDisplayCapabilityAvatarMemory,
    MFQQDisplayCapabilityAvatarPathProvider,
    MFQQDisplayCapabilityAvatarAsyncProvider,
    MFQQDisplayCapabilityAvatarListBind,
    MFQQDisplayCapabilityAvatarLoad,
    MFQQDisplayCapabilityAvatarShownImage,
    MFQQDisplayCapabilityCurrentWrapperSession,
    MFQQDisplayCapabilityRecentContactService,
    MFQQDisplayCapabilityAddRecentContactListener,
};

FOUNDATION_EXPORT NSArray<NSDictionary<NSString *, id> *> *
MFQQDisplayCapabilityDescriptors(void);

@interface MFQQDisplayCapabilityRegistry : NSObject

@property (nonatomic, assign, readonly) BOOL inventoryReady;
@property (nonatomic, assign, readonly) BOOL identityReady;
@property (nonatomic, assign, readonly) BOOL nicknameReady;
@property (nonatomic, assign, readonly) BOOL localAvatarReady;
@property (nonatomic, assign, readonly) BOOL nativeAvatarReady;
@property (nonatomic, assign, readonly) BOOL unreadReady;
@property (nonatomic, assign, readonly) BOOL listEventsReady;

+ (instancetype)resolveCurrentRuntime;
- (IMP)implementationForCapability:(MFQQDisplayCapabilityKey)capability;
- (NSDictionary<NSString *, id> *)decisionForCapability:
    (MFQQDisplayCapabilityKey)capability;

@end

NS_ASSUME_NONNULL_END
