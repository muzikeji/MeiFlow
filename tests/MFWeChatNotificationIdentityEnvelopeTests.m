#import "../QuickReply/MFWeChatNotificationIdentityEnvelope.h"
#import "../QuickReply/MFWeChatNotificationIdentityMaterial.h"

#import <Foundation/Foundation.h>

#include <string.h>

static void MFAssert(BOOL condition, NSString *message) {
    if (!condition) {
        fprintf(stderr,
                "MFWeChatNotificationIdentityEnvelope test failed: %s\n",
                message.UTF8String);
        exit(1);
    }
}

@interface MFFakeWeChatNotificationContent : NSObject <NSMutableCopying>
@property (nonatomic, copy) NSDictionary<NSString *, id> *userInfo;
@end

@implementation MFFakeWeChatNotificationContent
- (id)mutableCopyWithZone:(NSZone *)zone {
    MFFakeWeChatNotificationContent *copy =
        [[MFFakeWeChatNotificationContent allocWithZone:zone] init];
    copy.userInfo = self.userInfo;
    return copy;
}
@end

@interface MFFakeWeChatNotificationNode : NSObject
@property (nonatomic, strong) id content;
@end
@implementation MFFakeWeChatNotificationNode
@end

static NSData *MFPseudonym(uint8_t byte) {
    NSMutableData *data = [NSMutableData dataWithLength:32];
    memset(data.mutableBytes, byte, data.length);
    return data;
}

static NSString *const MFKeyID =
    @"11111111-2222-3333-4444-555555555555";

int main(void) {
    @autoreleasepool {
        NSDictionary *original = @{
            @"aps": @1,
            @"content": @"PRIVATE-MESSAGE-BODY"
        };
        NSDictionary *updated =
            MFWeChatNotificationUserInfoByAddingIdentityEnvelope(
                original, MFKeyID, MFPseudonym(0x41));
        MFAssert(updated != nil && updated != original &&
                     original.count == 2 && updated.count == 5 &&
                     original[MFWeChatNotificationIdentityVersionKey] == nil,
                 @"the exact envelope did not preserve the original dictionary");
        NSString *candidate =
            MFWeChatNotificationPseudonymCandidateFromUserInfo(updated);
        MFAssert([candidate isEqualToString:
                     MFWeChatNotificationPseudonymCandidateString(
                         MFKeyID, MFPseudonym(0x41))] &&
                     [candidate rangeOfString:@"PRIVATE-MESSAGE-BODY"].location ==
                         NSNotFound,
                 @"producer and consumer candidate schemas diverged");

        NSDictionary *unknown = @{
            MFWeChatNotificationIdentityVersionKey: @1,
            MFWeChatNotificationIdentityKeyIDKey: MFKeyID,
            MFWeChatNotificationIdentityPseudonymKey: MFPseudonym(0x41),
            @"com.xcode.meiflow.wechat.notificationIdentity.extra": @1
        };
        MFAssert(MFWeChatNotificationPseudonymCandidateFromUserInfo(unknown) ==
                     nil,
                 @"an unknown namespaced field was accepted");

        MFFakeWeChatNotificationContent *content =
            [MFFakeWeChatNotificationContent new];
        content.userInfo = original;
        MFFakeWeChatNotificationContent *copy =
            MFWeChatNotificationContentCopyByAddingIdentityEnvelope(
                content, MFKeyID, MFPseudonym(0x42));
        MFAssert(copy != nil && copy != content &&
                     content.userInfo.count == 2 &&
                     copy.userInfo.count == 5,
                 @"the notification content was not copied before mutation");

        MFFakeWeChatNotificationNode *root =
            [MFFakeWeChatNotificationNode new];
        root.content = copy;
        MFWeChatNotificationIdentityEnvelopeResolution *resolution =
            MFWeChatResolveNotificationIdentityEnvelope(root);
        MFAssert(resolution.envelopeCount == 1 &&
                     resolution.validEnvelopeCount == 1 &&
                     !resolution.ambiguous &&
                     resolution.candidate.length > 0,
                 @"one nested exact envelope did not resolve");
        MFAssert([resolution.description rangeOfString:
                     resolution.candidate].location == NSNotFound,
                 @"the resolution diagnostic leaked its candidate");

        NSDictionary *second =
            MFWeChatNotificationUserInfoByAddingIdentityEnvelope(
                @{}, MFKeyID, MFPseudonym(0x43));
        MFWeChatNotificationIdentityEnvelopeResolution *ambiguous =
            MFWeChatResolveNotificationIdentityEnvelope(@[
                copy.userInfo, second
            ]);
        MFAssert(ambiguous.validEnvelopeCount == 2 &&
                     ambiguous.ambiguous && ambiguous.candidate == nil,
                 @"multiple valid envelopes did not fail closed");
        puts("MFWeChatNotificationIdentityEnvelope tests passed");
    }
    return 0;
}
