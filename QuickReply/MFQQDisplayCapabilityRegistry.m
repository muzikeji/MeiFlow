#import "MFQQDisplayCapabilityRegistry+Private.h"

#import "MFABICapabilityResolver.h"

static NSDictionary<NSString *, id> *MFQQDescriptor(
    MFQQDisplayCapabilityKey key,
    NSString *className,
    NSString *selector,
    BOOL classMethod,
    NSString *types,
    NSUInteger arguments,
    NSUInteger diagnosticOffset
) {
    return @{
        @"key": @(key),
        @"class": className,
        @"selector": selector,
        @"classMethod": @(classMethod),
        @"owner": className,
        @"types": types,
        @"arguments": @(arguments),
        @"image": @"QQ",
        @"imagePolicy": @(MFABICapabilityImagePolicyExact),
        @"diagnosticOffset": @(diagnosticOffset),
    };
}

NSArray<NSDictionary<NSString *, id> *> *
MFQQDisplayCapabilityDescriptors(void) {
    static NSArray<NSDictionary<NSString *, id> *> *descriptors;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        descriptors = @[
            MFQQDescriptor(MFQQDisplayCapabilityListPart,
                @"QQRecentController", @"msgListViewPart", NO,
                @"@16@0:8", 2, 2114740),
            MFQQDescriptor(MFQQDisplayCapabilitySessionRawData,
                @"NTMsgList.NTMsgListViewPartDeprecated", @"sessionRawData",
                NO, @"@16@0:8", 2, 149965068),
            MFQQDescriptor(MFQQDisplayCapabilityPeerUID,
                @"OCRecentContactInfo", @"peerUid", NO,
                @"@16@0:8", 2, 103705292),
            MFQQDescriptor(MFQQDisplayCapabilityPeerUINSigned,
                @"OCRecentContactInfo", @"peerUin", NO,
                @"q16@0:8", 2, 103705312),
            MFQQDescriptor(MFQQDisplayCapabilityChatTypeSigned,
                @"OCRecentContactInfo", @"chatType", NO,
                @"i16@0:8", 2, 103705240),
            MFQQDescriptor(MFQQDisplayCapabilityPeerName,
                @"OCRecentContactInfo", @"peerName", NO,
                @"@16@0:8", 2, 103705468),
            MFQQDescriptor(MFQQDisplayCapabilityAvatarPath,
                @"OCRecentContactInfo", @"avatarPath", NO,
                @"@16@0:8", 2, 103705548),
            MFQQDescriptor(MFQQDisplayCapabilityUnreadCount,
                @"OCRecentContactInfo", @"unreadCnt", NO,
                @"q16@0:8", 2, 0x62E6CF0),
            MFQQDescriptor(MFQQDisplayCapabilityAvatarMemory,
                @"_TtC9ProAvatar16ProAvatarService",
                @"loadAvatarImageInMemoryWithIdentity:type:size:shape:", YES,
                @"@48@0:8@16q24q32q40", 6, 157156384),
            MFQQDescriptor(MFQQDisplayCapabilityAvatarPathProvider,
                @"_TtC9ProAvatar16ProAvatarService",
                @"getAvatarPathWithIdentity:type:size:shape:", YES,
                @"@48@0:8@16q24q32q40", 6, 157169508),
            MFQQDescriptor(MFQQDisplayCapabilityAvatarAsyncProvider,
                @"_TtC9ProAvatar16ProAvatarService",
                @"loadAvatarImageWithIdentity:type:size:shape:completeBlock:",
                YES, @"@56@0:8@16q24q32q40@?48", 7, 157161168),
            MFQQDescriptor(MFQQDisplayCapabilityAvatarListBind,
                @"_TtC9ProAvatar13ProAvatarView",
                @"msgListCellSetDataWithPeerUin:chatType:", NO,
                @"v28@0:8@16i24", 4, 157191448),
            MFQQDescriptor(MFQQDisplayCapabilityAvatarLoad,
                @"_TtC9ProAvatar13ProAvatarView",
                @"loadAvatarWithIdentity:type:sceneId:size:shape:param:", NO,
                @"v64@0:8@16q24q32q40q48@56", 8, 157186724),
            MFQQDescriptor(MFQQDisplayCapabilityAvatarShownImage,
                @"_TtC9ProAvatar13ProAvatarView", @"getShowedImage", NO,
                @"@16@0:8", 2, 157187592),
            MFQQDescriptor(MFQQDisplayCapabilityCurrentWrapperSession,
                @"QZNTKernelServiceWrapper", @"currentActiveWrapperSession",
                YES, @"@16@0:8", 2, 0xF1C7AA4),
            MFQQDescriptor(MFQQDisplayCapabilityRecentContactService,
                @"OCIQQNTWrapperSession", @"getRecentContactService", NO,
                @"@16@0:8", 2, 0x622D110),
            MFQQDescriptor(MFQQDisplayCapabilityAddRecentContactListener,
                @"OCIKernelRecentContactService",
                @"addKernelRecentContactListener:", NO,
                @"Q24@0:8@16", 3, 0x619B438),
        ];
    });
    return descriptors;
}

@interface MFQQDisplayCapabilityRegistry ()
@property (nonatomic, copy)
    NSDictionary<NSNumber *, NSValue *> *implementations;
@property (nonatomic, copy)
    NSDictionary<NSNumber *, NSDictionary<NSString *, id> *> *decisions;
@property (nonatomic, assign, readwrite) BOOL inventoryReady;
@property (nonatomic, assign, readwrite) BOOL identityReady;
@property (nonatomic, assign, readwrite) BOOL nicknameReady;
@property (nonatomic, assign, readwrite) BOOL localAvatarReady;
@property (nonatomic, assign, readwrite) BOOL nativeAvatarReady;
@property (nonatomic, assign, readwrite) BOOL unreadReady;
@property (nonatomic, assign, readwrite) BOOL listEventsReady;
- (instancetype)initWithImplementations:
    (NSDictionary<NSNumber *, NSValue *> *)implementations
    decisions:(NSDictionary<NSNumber *, NSDictionary<NSString *, id> *> *)decisions;
@end

@implementation MFQQDisplayCapabilityRegistry

- (instancetype)initWithImplementations:
        (NSDictionary<NSNumber *, NSValue *> *)implementations
        decisions:(NSDictionary<NSNumber *, NSDictionary<NSString *, id> *> *)decisions {
    self = [super init];
    if (self != nil) {
        NSMutableDictionary<NSNumber *, NSValue *> *safe =
            [NSMutableDictionary dictionary];
        for (NSNumber *key in implementations) {
            NSUInteger value = key.unsignedIntegerValue;
            const void *pointer = implementations[key].pointerValue;
            if (value >= MFQQDisplayCapabilityListPart &&
                value <= MFQQDisplayCapabilityAddRecentContactListener &&
                value != MFQQDisplayCapabilityAvatarAsyncProvider &&
                pointer != NULL) {
                safe[key] = [NSValue valueWithPointer:pointer];
            }
        }
        _implementations = [safe copy];
        _decisions = [decisions copy] ?: @{};
        BOOL (^has)(MFQQDisplayCapabilityKey) =
            ^BOOL(MFQQDisplayCapabilityKey key) {
                return safe[@(key)].pointerValue != NULL;
            };
        _inventoryReady = has(MFQQDisplayCapabilityListPart) &&
            has(MFQQDisplayCapabilitySessionRawData);
        _identityReady = has(MFQQDisplayCapabilityPeerUID) &&
            has(MFQQDisplayCapabilityPeerUINSigned) &&
            has(MFQQDisplayCapabilityChatTypeSigned);
        _nicknameReady = has(MFQQDisplayCapabilityPeerName);
        _localAvatarReady = has(MFQQDisplayCapabilityAvatarPath);
        _nativeAvatarReady = has(MFQQDisplayCapabilityAvatarMemory) &&
            has(MFQQDisplayCapabilityAvatarPathProvider);
        _unreadReady = has(MFQQDisplayCapabilityUnreadCount);
        _listEventsReady = has(MFQQDisplayCapabilityCurrentWrapperSession) &&
            has(MFQQDisplayCapabilityRecentContactService) &&
            has(MFQQDisplayCapabilityAddRecentContactListener);
    }
    return self;
}

+ (instancetype)resolveCurrentRuntime {
    NSMutableDictionary<NSNumber *, NSValue *> *implementations =
        [NSMutableDictionary dictionary];
    NSMutableDictionary<NSNumber *, NSDictionary<NSString *, id> *> *decisions =
        [NSMutableDictionary dictionary];
    for (NSDictionary<NSString *, id> *descriptor in
            MFQQDisplayCapabilityDescriptors()) {
        IMP implementation = NULL;
        NSDictionary<NSString *, id> *decision = MFABICapabilityResolve(
            descriptor[@"class"], descriptor[@"selector"],
            [descriptor[@"classMethod"] boolValue], descriptor[@"owner"],
            descriptor[@"types"],
            [descriptor[@"arguments"] unsignedIntegerValue],
            descriptor[@"image"],
            (MFABICapabilityImagePolicy)
                [descriptor[@"imagePolicy"] unsignedIntegerValue],
            descriptor[@"diagnosticOffset"], &implementation);
        NSNumber *key = descriptor[@"key"];
        decisions[key] = decision ?: @{};
        if (implementation != NULL &&
            key.unsignedIntegerValue !=
                MFQQDisplayCapabilityAvatarAsyncProvider) {
            implementations[key] = [NSValue valueWithPointer:
                (const void *)implementation];
        }
    }
    return [[self alloc] initWithImplementations:implementations
                                        decisions:decisions];
}

- (IMP)implementationForCapability:(MFQQDisplayCapabilityKey)capability {
    return (IMP)self.implementations[@(capability)].pointerValue;
}

- (NSDictionary<NSString *, id> *)decisionForCapability:
        (MFQQDisplayCapabilityKey)capability {
    return self.decisions[@(capability)] ?: @{};
}

@end

#if defined(MF_QQ_DISPLAY_CAPABILITY_TESTING)
@implementation MFQQDisplayCapabilityRegistry (Testing)

+ (instancetype)registryForTestingImplementations:
        (NSDictionary<NSNumber *, NSValue *> *)implementations {
    return [[self alloc] initWithImplementations:implementations ?: @{}
                                        decisions:@{}];
}

@end
#endif
