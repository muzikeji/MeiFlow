#import <Foundation/Foundation.h>
#import "QuickReply/App/MFPlatformObservedABIContracts.h"
#import "QuickReply/App/MFQQDisplayCapabilityRegistry.h"
#include <assert.h>

int main(void) {
    @autoreleasepool {
        // The diagnostic gate is intentionally mapped to the capability that
        // production consumes, independently of the two descriptor builders.
        NSDictionary<NSNumber *, NSString *> *gates = @{
            @(MFQQDisplayCapabilityListPart): @"qq-list-part",
            @(MFQQDisplayCapabilitySessionRawData): @"qq-list-raw-data",
            @(MFQQDisplayCapabilityPeerUID): @"qq-contact-peer-uid",
            @(MFQQDisplayCapabilityPeerUINSigned): @"qq-contact-peer-uin-signed",
            @(MFQQDisplayCapabilityChatTypeSigned): @"qq-contact-chat-type",
            @(MFQQDisplayCapabilityPeerName): @"qq-contact-peer-name",
            @(MFQQDisplayCapabilityAvatarPath): @"qq-contact-avatar-path",
            @(MFQQDisplayCapabilityUnreadCount): @"qq-contact-unread-count",
            @(MFQQDisplayCapabilityAvatarMemory): @"qq-avatar-memory",
            @(MFQQDisplayCapabilityAvatarPathProvider): @"qq-avatar-path",
            @(MFQQDisplayCapabilityAvatarAsyncProvider): @"qq-avatar-async-load",
            @(MFQQDisplayCapabilityAvatarListBind): @"qq-avatar-list-bind",
            @(MFQQDisplayCapabilityAvatarLoad): @"qq-avatar-view-load",
            @(MFQQDisplayCapabilityAvatarShownImage): @"qq-avatar-shown-image",
            @(MFQQDisplayCapabilityCurrentWrapperSession): @"qq-current-wrapper-session",
            @(MFQQDisplayCapabilityRecentContactService): @"qq-recent-contact-service",
            @(MFQQDisplayCapabilityAddRecentContactListener): @"qq-recent-add-listener",
        };
        NSArray<NSDictionary *> *catalog =
            MFPlatformABI189ExpectedContracts(MFQuickReplyPlatformQQ);
        NSArray<NSDictionary *> *descriptors = MFQQDisplayCapabilityDescriptors();
        NSMutableSet *seen = [NSMutableSet set];
        for (NSDictionary *descriptor in descriptors) {
            NSNumber *key = descriptor[@"key"];
            NSString *gate = gates[key];
            assert(gate != nil && ![seen containsObject:key]);
            [seen addObject:key];
            NSDictionary *matched = nil;
            for (NSDictionary *row in catalog) {
                if ([row[@"gate"] isEqual:gate]) {
                    assert(matched == nil && "diagnostic gate must be unique");
                    matched = row;
                }
            }
            assert(matched != nil && "active registry capability needs a diagnostic row");
            for (NSString *field in @[@"class", @"selector", @"classMethod",
                                      @"owner", @"types", @"arguments", @"image"]) {
                if (![matched[field] isEqual:descriptor[field]]) {
                    fprintf(stderr, "ABI catalog mismatch: %s field=%s\n",
                        gate.UTF8String, field.UTF8String);
                    abort();
                }
            }
            assert([matched[@"offset"] isEqual:descriptor[@"diagnosticOffset"]] &&
                "diagnostic offset must match registry metadata without gating admission");
        }
        assert(seen.count == gates.count && "all mapped capabilities must be verified");
        assert(MFPlatformABI189ExpectedContracts(MFQuickReplyPlatformUnknown).count == 0);
        puts("MFPlatformABIRegistryBindingTests passed: 17 active QQ capabilities");
    }
    return 0;
}
