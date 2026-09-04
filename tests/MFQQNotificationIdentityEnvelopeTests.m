#import "../QuickReply/MFQQNotificationIdentityEnvelope.h"
#import "../QuickReply/MFQQNotificationIdentityMaterial.h"

#import <Foundation/Foundation.h>

#include <string.h>

static void MFAssert(BOOL condition, NSString *message) {
    if (!condition) {
        fprintf(stderr,
                "MFQQNotificationIdentityEnvelope test failed: %s\n",
                message.UTF8String);
        exit(1);
    }
}

@interface MFFakeNotificationContent : NSObject <NSMutableCopying>
@property (nonatomic, copy) NSDictionary<NSString *, id> *userInfo;
@end

@implementation MFFakeNotificationContent
- (id)mutableCopyWithZone:(NSZone *)zone {
    MFFakeNotificationContent *copy =
        [[MFFakeNotificationContent allocWithZone:zone] init];
    copy.userInfo = self.userInfo;
    return copy;
}
@end

@interface MFFakeNotificationNode : NSObject
@property (nonatomic, strong) id content;
@end
@implementation MFFakeNotificationNode
@end

static NSData *MFPseudonym(uint8_t value) {
    NSMutableData *data = [NSMutableData dataWithLength:32];
    memset(data.mutableBytes, value, data.length);
    return data;
}

static NSString *const MFKeyID =
    @"11111111-2222-3333-4444-555555555555";

static void MFTestEnvelopePreservesOriginalUserInfo(void) {
    NSDictionary<NSString *, id> *original = @{
        @"aps": @{@"alert": @"PRIVATE-BODY"},
        @"acme": @"PRIVATE-IDENTITY"
    };
    NSDictionary<NSString *, id> *updated =
        MFQQNotificationUserInfoByAddingIdentityEnvelope(
            original, MFKeyID, MFPseudonym(0x41));

    MFAssert(updated != nil && updated != original,
             @"envelope production must return a new dictionary");
    MFAssert(original.count == 2 &&
                 original[MFQQNotificationIdentityVersionKey] == nil,
             @"envelope production mutated the original dictionary");
    MFAssert(updated.count == 5 &&
                 [updated[MFQQNotificationIdentityVersionKey]
                    isEqual:@1] &&
                 [updated[MFQQNotificationIdentityKeyIDKey]
                    isEqualToString:MFKeyID] &&
                 [updated[MFQQNotificationIdentityPseudonymKey]
                    isEqualToData:MFPseudonym(0x41)],
             @"the exact three-field envelope was not appended");

    NSString *candidate =
        MFQQNotificationPseudonymCandidateFromUserInfo(updated);
    MFAssert([candidate isEqualToString:
        MFQQNotificationPseudonymCandidateString(
            MFKeyID, MFPseudonym(0x41))],
        @"producer and consumer candidate schemas diverged");
}

static void MFTestNamespaceConflictsAndMalformedValuesFailClosed(void) {
    NSDictionary *conflict = @{
        MFQQNotificationIdentityVersionKey: @9
    };
    MFAssert(MFQQNotificationUserInfoByAddingIdentityEnvelope(
                 conflict, MFKeyID, MFPseudonym(0x41)) == nil,
             @"an existing namespace key was overwritten");

    NSDictionary *unknownNamespaceKey = @{
        MFQQNotificationIdentityVersionKey: @1,
        MFQQNotificationIdentityKeyIDKey: MFKeyID,
        MFQQNotificationIdentityPseudonymKey: MFPseudonym(0x41),
        @"com.xcode.meiflow.qq.notificationIdentity.extra": @1
    };
    MFAssert(MFQQNotificationPseudonymCandidateFromUserInfo(
                 unknownNamespaceKey) == nil,
             @"an unknown envelope namespace key was accepted");

    NSDictionary *wrongLength = @{
        MFQQNotificationIdentityVersionKey: @1,
        MFQQNotificationIdentityKeyIDKey: MFKeyID,
        MFQQNotificationIdentityPseudonymKey: [NSData data]
    };
    MFAssert(MFQQNotificationPseudonymCandidateFromUserInfo(
                 wrongLength) == nil,
             @"a malformed pseudonym was accepted");
}

static void MFTestContentIsCopiedBeforeEnvelopeMutation(void) {
    MFFakeNotificationContent *original = [MFFakeNotificationContent new];
    original.userInfo = @{@"aps": @1};
    MFFakeNotificationContent *copy =
        MFQQNotificationContentCopyByAddingIdentityEnvelope(
            original, MFKeyID, MFPseudonym(0x42));

    MFAssert(copy != nil && copy != original,
             @"the notification content must be copied");
    MFAssert(original.userInfo.count == 1 &&
                 original.userInfo[MFQQNotificationIdentityVersionKey] == nil,
             @"the original content userInfo was mutated");
    MFAssert([copy.userInfo[MFQQNotificationIdentityPseudonymKey]
                 isEqualToData:MFPseudonym(0x42)],
             @"the copied content did not receive the envelope");
}

static void MFTestObjectGraphRequiresOneUniqueEnvelope(void) {
    MFFakeNotificationContent *content = [MFFakeNotificationContent new];
    content.userInfo = MFQQNotificationUserInfoByAddingIdentityEnvelope(
        @{@"aps": @1}, MFKeyID, MFPseudonym(0x43));
    MFFakeNotificationNode *root = [MFFakeNotificationNode new];
    root.content = content;

    MFQQNotificationIdentityEnvelopeResolution *resolution =
        MFQQResolveNotificationIdentityEnvelope(root);
    MFAssert(resolution.validEnvelopeCount == 1 &&
                 resolution.envelopeCount == 1 &&
                 resolution.candidate.length > 0 &&
                 !resolution.ambiguous,
             @"one exact nested envelope did not resolve");
    MFAssert([resolution.description rangeOfString:
                 resolution.candidate].location == NSNotFound,
             @"resolution description leaked the pseudonym candidate");

    NSDictionary *second = MFQQNotificationUserInfoByAddingIdentityEnvelope(
        @{}, MFKeyID, MFPseudonym(0x44));
    MFQQNotificationIdentityEnvelopeResolution *ambiguous =
        MFQQResolveNotificationIdentityEnvelope(@[
            content.userInfo, second
        ]);
    MFAssert(ambiguous.validEnvelopeCount == 2 &&
                 ambiguous.candidate == nil && ambiguous.ambiguous,
             @"multiple valid envelopes did not fail closed");
}

static void MFTestDepthBoundaryDistinguishesLeafFromHiddenChildren(void) {
    NSDictionary *envelope = MFQQNotificationUserInfoByAddingIdentityEnvelope(
        @{}, MFKeyID, MFPseudonym(0x45));
    id leafChain = @{};
    for (NSUInteger index = 0; index < 4; index += 1) {
        leafChain = @[leafChain];
    }
    MFQQNotificationIdentityEnvelopeResolution *leafResolution =
        MFQQResolveNotificationIdentityEnvelope(@[envelope, leafChain]);
    MFAssert(!leafResolution.traversalTruncated &&
                 leafResolution.candidate.length > 0,
             @"a childless object at the depth boundary is not truncation");

    id hiddenEnvelope = envelope;
    for (NSUInteger index = 0; index < 6; index += 1) {
        hiddenEnvelope = @[hiddenEnvelope];
    }
    MFQQNotificationIdentityEnvelopeResolution *hiddenResolution =
        MFQQResolveNotificationIdentityEnvelope(hiddenEnvelope);
    MFAssert(hiddenResolution.traversalTruncated &&
                 hiddenResolution.candidate == nil,
             @"a traversable child beyond the depth boundary must fail closed");
}

int main(void) {
    @autoreleasepool {
        MFTestEnvelopePreservesOriginalUserInfo();
        MFTestNamespaceConflictsAndMalformedValuesFailClosed();
        MFTestContentIsCopiedBeforeEnvelopeMutation();
        MFTestObjectGraphRequiresOneUniqueEnvelope();
        MFTestDepthBoundaryDistinguishesLeafFromHiddenChildren();
        puts("MFQQNotificationIdentityEnvelope tests passed");
    }
    return 0;
}
