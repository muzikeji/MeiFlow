#import <Foundation/Foundation.h>

#define MF_WECHAT_DISPLAY_CAPABILITY_TESTING 1
#import "../QuickReply/MFWeChatDisplayCapabilityRegistry+Private.h"

static void MFAssert(BOOL condition, NSString *message) {
    if (!condition) {
        NSLog(@"MFWeChatDisplayCapabilityRegistryTests failed: %@", message);
        exit(1);
    }
}

static void MFDummyImplementation(void) {
}

static NSDictionary<NSNumber *, NSValue *> *MFImplementations(
    NSArray<NSNumber *> *keys
) {
    NSMutableDictionary *result = [NSMutableDictionary dictionary];
    for (NSNumber *key in keys) {
        result[key] = [NSValue valueWithPointer:
            (const void *)(IMP)MFDummyImplementation];
    }
    return result;
}

int main(void) {
    @autoreleasepool {
        NSArray<NSDictionary<NSString *, id> *> *descriptors =
            MFWeChatDisplayCapabilityDescriptors();
        MFAssert(descriptors.count == 13,
                 @"WeChat registry must expose 13 display contracts");
        NSMutableSet *keys = [NSMutableSet set];
        for (NSDictionary *descriptor in descriptors) {
            MFAssert(descriptor.count == 10 &&
                     descriptor[@"diagnosticOffset"] != nil &&
                     descriptor[@"requiredOffset"] == nil,
                     @"WeChat descriptors are not diagnostic-offset-only");
            [keys addObject:descriptor[@"key"]];
        }
        MFAssert(keys.count == descriptors.count,
                 @"WeChat capability keys are not unique");

        NSArray *inventoryKeys = @[
            @(MFWeChatDisplayCapabilityDefaultCenter),
            @(MFWeChatDisplayCapabilityContextGetService),
            @(MFWeChatDisplayCapabilityWrapperMethodSignature),
            @(MFWeChatDisplayCapabilitySessionCount),
            @(MFWeChatDisplayCapabilitySessionAtIndex),
            @(MFWeChatDisplayCapabilitySessionInfoContact),
            @(MFWeChatDisplayCapabilitySessionInfoUsername),
            @(MFWeChatDisplayCapabilityIsChatSession),
            @(MFWeChatDisplayCapabilityIsHidden),
            @(MFWeChatDisplayCapabilityIsInChatBox)
        ];
        NSMutableArray *allKeys = [inventoryKeys mutableCopy];
        [allKeys addObject:@(MFWeChatDisplayCapabilityNickname)];
        [allKeys addObject:@(MFWeChatDisplayCapabilityAvatar)];
        MFWeChatDisplayCapabilityRegistry *ready =
            [MFWeChatDisplayCapabilityRegistry
                registryForTestingImplementations:
                    MFImplementations(allKeys)];
        MFAssert(ready.inventoryReady && ready.nicknameReady &&
                 ready.avatarReady,
                 @"complete WeChat groups are not ready");

        NSMutableArray *missingCount = [inventoryKeys mutableCopy];
        [missingCount removeObject:
            @(MFWeChatDisplayCapabilitySessionCount)];
        MFWeChatDisplayCapabilityRegistry *incomplete =
            [MFWeChatDisplayCapabilityRegistry
                registryForTestingImplementations:
                    MFImplementations(missingCount)];
        MFAssert(!incomplete.inventoryReady,
                 @"missing session count did not close inventory admission");

        MFWeChatDisplayCapabilityRegistry *inventoryOnly =
            [MFWeChatDisplayCapabilityRegistry
                registryForTestingImplementations:
                    MFImplementations(inventoryKeys)];
        MFAssert(inventoryOnly.inventoryReady &&
                 !inventoryOnly.nicknameReady &&
                 !inventoryOnly.avatarReady,
                 @"nickname/avatar incorrectly gate WeChat inventory");
        puts("MFWeChatDisplayCapabilityRegistry tests passed");
    }
    return 0;
}
