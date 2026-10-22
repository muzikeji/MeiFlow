#import <Foundation/Foundation.h>

#define MF_QQ_DISPLAY_CAPABILITY_TESTING 1
#import "../QuickReply/App/MFQQDisplayCapabilityRegistry+Private.h"

static void MFAssert(BOOL condition, NSString *message) {
    if (!condition) {
        NSLog(@"MFQQDisplayCapabilityRegistryTests failed: %@", message);
        exit(1);
    }
}

static void MFQQDummyImplementation(void) {
}

static NSValue *MFImplementationValue(void) {
    return [NSValue valueWithPointer:(const void *)(IMP)MFQQDummyImplementation];
}

static NSDictionary<NSNumber *, NSValue *> *MFImplementations(
    NSArray<NSNumber *> *keys
) {
    NSMutableDictionary<NSNumber *, NSValue *> *values =
        [NSMutableDictionary dictionary];
    for (NSNumber *key in keys) {
        values[key] = MFImplementationValue();
    }
    return values;
}

int main(void) {
    @autoreleasepool {
        NSArray<NSDictionary<NSString *, id> *> *descriptors =
            MFQQDisplayCapabilityDescriptors();
        MFAssert(descriptors.count == 17,
                 @"QQ display registry must expose the 17 proved contracts");
        NSMutableSet *keys = [NSMutableSet set];
        NSDictionary *peerNameDescriptor = nil;
        for (NSDictionary<NSString *, id> *descriptor in descriptors) {
            MFAssert(descriptor.count == 10 && descriptor[@"key"] != nil &&
                         descriptor[@"diagnosticOffset"] != nil &&
                         descriptor[@"requiredOffset"] == nil,
                     @"descriptors must have exact diagnostic-only shape");
            [keys addObject:descriptor[@"key"]];
            if ([descriptor[@"key"] unsignedIntegerValue] ==
                    MFQQDisplayCapabilityPeerName) {
                peerNameDescriptor = descriptor;
            }
        }
        MFAssert(keys.count == descriptors.count,
                 @"descriptor capability keys must be unique");
        MFAssert([peerNameDescriptor[@"class"]
                    isEqualToString:@"OCRecentContactInfo"] &&
                 [peerNameDescriptor[@"selector"]
                    isEqualToString:@"peerName"] &&
                 [peerNameDescriptor[@"owner"]
                    isEqualToString:@"OCRecentContactInfo"] &&
                 [peerNameDescriptor[@"types"]
                    isEqualToString:@"@16@0:8"] &&
                 ![peerNameDescriptor[@"classMethod"] boolValue] &&
                 [peerNameDescriptor[@"arguments"] unsignedIntegerValue] == 2,
                 @"peerName must use the exact versionless object-getter contract");

        MFQQDisplayCapabilityRegistry *ready =
            [MFQQDisplayCapabilityRegistry
                registryForTestingImplementations:MFImplementations(@[
                    @(MFQQDisplayCapabilityListPart),
                    @(MFQQDisplayCapabilitySessionRawData),
                    @(MFQQDisplayCapabilityPeerUID),
                    @(MFQQDisplayCapabilityPeerUINSigned),
                    @(MFQQDisplayCapabilityChatTypeSigned),
                    @(MFQQDisplayCapabilityPeerName),
                    @(MFQQDisplayCapabilityAvatarPath),
                    @(MFQQDisplayCapabilityUnreadCount),
                    @(MFQQDisplayCapabilityAvatarMemory),
                    @(MFQQDisplayCapabilityAvatarPathProvider),
                    @(MFQQDisplayCapabilityAvatarAsyncProvider),
                    @(MFQQDisplayCapabilityCurrentWrapperSession),
                    @(MFQQDisplayCapabilityRecentContactService),
                    @(MFQQDisplayCapabilityAddRecentContactListener)
                ])];
        MFAssert(ready.inventoryReady && ready.identityReady &&
                     ready.nicknameReady &&
                     ready.localAvatarReady && ready.nativeAvatarReady &&
                     ready.unreadReady && ready.listEventsReady,
                 @"complete test implementation groups must be ready");
        MFAssert([ready implementationForCapability:
                           MFQQDisplayCapabilityAvatarAsyncProvider] == NULL,
                 @"async block ABI must stay HOLD even when an IMP exists");

        MFQQDisplayCapabilityRegistry *missingIdentity =
            [MFQQDisplayCapabilityRegistry
                registryForTestingImplementations:MFImplementations(@[
                    @(MFQQDisplayCapabilityPeerUID),
                    @(MFQQDisplayCapabilityPeerUINSigned)
                ])];
        MFAssert(!missingIdentity.identityReady,
                 @"identity group must fail when chatType is missing");
        MFQQDisplayCapabilityRegistry *missingNickname =
            [MFQQDisplayCapabilityRegistry
                registryForTestingImplementations:MFImplementations(@[
                    @(MFQQDisplayCapabilityPeerUID),
                    @(MFQQDisplayCapabilityPeerUINSigned),
                    @(MFQQDisplayCapabilityChatTypeSigned)
                ])];
        MFAssert(missingNickname.identityReady &&
                     !missingNickname.nicknameReady,
                 @"nickname capability must be optional for live Dock identity");
        NSLog(@"MFQQDisplayCapabilityRegistryTests passed");
    }
    return 0;
}
