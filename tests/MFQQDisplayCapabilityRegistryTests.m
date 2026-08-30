#import <Foundation/Foundation.h>

#define MF_QQ_DISPLAY_CAPABILITY_TESTING 1
#import "../QuickReply/MFQQDisplayCapabilityRegistry+Private.h"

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
        MFAssert(descriptors.count == 16,
                 @"QQ display registry must expose the 16 proved contracts");
        NSMutableSet *keys = [NSMutableSet set];
        for (NSDictionary<NSString *, id> *descriptor in descriptors) {
            MFAssert(descriptor.count == 10 && descriptor[@"key"] != nil &&
                         descriptor[@"diagnosticOffset"] != nil &&
                         descriptor[@"requiredOffset"] == nil,
                     @"descriptors must have exact diagnostic-only shape");
            [keys addObject:descriptor[@"key"]];
        }
        MFAssert(keys.count == descriptors.count,
                 @"descriptor capability keys must be unique");

        MFQQDisplayCapabilityRegistry *ready =
            [MFQQDisplayCapabilityRegistry
                registryForTestingImplementations:MFImplementations(@[
                    @(MFQQDisplayCapabilityListPart),
                    @(MFQQDisplayCapabilitySessionRawData),
                    @(MFQQDisplayCapabilityPeerUID),
                    @(MFQQDisplayCapabilityPeerUINSigned),
                    @(MFQQDisplayCapabilityChatTypeSigned),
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
        NSLog(@"MFQQDisplayCapabilityRegistryTests passed");
    }
    return 0;
}
