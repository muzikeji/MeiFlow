#import "../QuickReply/WeChat/MFWeChatNotificationIdentityActivationPolicy.h"

#import <Foundation/Foundation.h>

static void MFAssert(BOOL condition, NSString *message) {
    if (!condition) {
        fprintf(stderr,
                "MFWeChatNotificationIdentityActivationPolicy test failed: %s\n",
                message.UTF8String);
        exit(1);
    }
}

int main(void) {
    @autoreleasepool {
        NSString *recordID =
            @"11111111-2222-3333-4444-555555555555";
        MFWeChatNotificationIdentityActivationDecision *matched =
            MFWeChatNotificationIdentityActivationPolicyDecision(
                recordID, @"matched");
        MFAssert(matched.resolverMatched && matched.activationAllowed &&
                     [matched.clientRecordID isEqualToString:recordID] &&
                     [matched.reasonCode isEqualToString:@"matched"],
                 @"a unique current record must be admitted unchanged");

        MFWeChatNotificationIdentityActivationDecision *missing =
            MFWeChatNotificationIdentityActivationPolicyDecision(
                nil, @"not-found");
        MFAssert(!missing.resolverMatched && !missing.activationAllowed &&
                     missing.clientRecordID == nil &&
                     [missing.reasonCode isEqualToString:@"not-found"],
                 @"not-found must remain a terminal negative decision");

        MFWeChatNotificationIdentityActivationDecision *ambiguous =
            MFWeChatNotificationIdentityActivationPolicyDecision(
                nil, @"ambiguous");
        MFAssert(!ambiguous.resolverMatched &&
                     !ambiguous.activationAllowed &&
                     ambiguous.clientRecordID == nil &&
                     [ambiguous.reasonCode isEqualToString:@"ambiguous"],
                 @"an ambiguous resolution must fail closed");

        MFWeChatNotificationIdentityActivationDecision *mismatchedPair =
            MFWeChatNotificationIdentityActivationPolicyDecision(
                recordID, @"not-found");
        MFAssert(!mismatchedPair.resolverMatched &&
                     !mismatchedPair.activationAllowed &&
                     mismatchedPair.clientRecordID == nil &&
                     [mismatchedPair.reasonCode
                        isEqualToString:@"invalid-records"],
                 @"a record ID paired with a negative reason must fail closed");

        MFWeChatNotificationIdentityActivationDecision *missingRecord =
            MFWeChatNotificationIdentityActivationPolicyDecision(
                nil, @"matched");
        MFAssert(!missingRecord.resolverMatched &&
                     !missingRecord.activationAllowed &&
                     missingRecord.clientRecordID == nil &&
                     [missingRecord.reasonCode
                        isEqualToString:@"invalid-records"],
                 @"matched without a current UUID must fail closed");

        MFWeChatNotificationIdentityActivationDecision *malformedRecord =
            MFWeChatNotificationIdentityActivationPolicyDecision(
                @"not-a-uuid", @"not-found");
        MFAssert(!malformedRecord.resolverMatched &&
                     !malformedRecord.activationAllowed &&
                     malformedRecord.clientRecordID == nil &&
                     [malformedRecord.reasonCode
                        isEqualToString:@"invalid-records"],
                 @"a malformed nonempty record must never be ignored");

        MFWeChatNotificationIdentityActivationDecision *unknownReason =
            MFWeChatNotificationIdentityActivationPolicyDecision(
                nil, @"unexpected");
        MFAssert(!unknownReason.activationAllowed &&
                     [unknownReason.reasonCode
                        isEqualToString:@"not-ready"],
                 @"unknown negative reasons must normalize to not-ready");

        puts("MFWeChatNotificationIdentityActivationPolicy tests passed");
    }
    return 0;
}
