#import "../QuickReply/App/MFQQNotificationIdentityActivationPolicy.h"

#import <Foundation/Foundation.h>

static void MFAssert(BOOL condition, NSString *message) {
    if (!condition) {
        fprintf(stderr,
                "MFQQNotificationIdentityActivationPolicy test failed: %s\n",
                message.UTF8String);
        exit(1);
    }
}

int main(void) {
    @autoreleasepool {
        NSString *c2c = @"11111111-2222-3333-4444-555555555555";
        NSString *group = @"aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee";
        NSDictionary<NSString *, NSNumber *> *chatTypes = @{
            c2c: @1,
            group: @2
        };

        MFQQNotificationIdentityActivationDecision *c2cDecision =
            MFQQNotificationIdentityActivationPolicyDecision(
                c2c, @"matched", chatTypes);
        MFAssert(c2cDecision.activationAllowed &&
                     c2cDecision.matchedC2C &&
                     !c2cDecision.matchedGroup &&
                     [c2cDecision.clientRecordID isEqualToString:c2c] &&
                     [c2cDecision.reasonCode isEqualToString:@"matched"],
                 @"a unique C2C record must be admitted for the exact C2C route");

        MFQQNotificationIdentityActivationDecision *mismatchedPair =
            MFQQNotificationIdentityActivationPolicyDecision(
                c2c, @"ambiguous", chatTypes);
        MFAssert(!mismatchedPair.activationAllowed &&
                     mismatchedPair.clientRecordID == nil &&
                     [mismatchedPair.reasonCode
                        isEqualToString:@"invalid-records"],
                 @"a record ID paired with a negative resolver reason must fail closed");

        MFQQNotificationIdentityActivationDecision *groupDecision =
            MFQQNotificationIdentityActivationPolicyDecision(
                group, @"matched", chatTypes);
        MFAssert(groupDecision.activationAllowed &&
                     !groupDecision.matchedC2C &&
                     groupDecision.matchedGroup &&
                     [groupDecision.clientRecordID isEqualToString:group] &&
                     [groupDecision.reasonCode isEqualToString:@"matched"],
                 @"a unique group record must be admitted for the exact group route");

        MFQQNotificationIdentityActivationDecision *unknownDecision =
            MFQQNotificationIdentityActivationPolicyDecision(
                @"99999999-8888-7777-6666-555555555555",
                @"matched",
                chatTypes);
        MFAssert(!unknownDecision.activationAllowed &&
                     unknownDecision.clientRecordID == nil &&
                     [unknownDecision.reasonCode
                        isEqualToString:@"invalid-records"],
                 @"an unknown resolved record must fail closed");

        MFQQNotificationIdentityActivationDecision *ambiguousDecision =
            MFQQNotificationIdentityActivationPolicyDecision(
                nil, @"ambiguous", chatTypes);
        MFAssert(!ambiguousDecision.activationAllowed &&
                     ambiguousDecision.clientRecordID == nil &&
                     [ambiguousDecision.reasonCode
                        isEqualToString:@"ambiguous"],
                 @"an ambiguous resolver result must remain negative");

        MFQQNotificationIdentityActivationDecision *badReasonDecision =
            MFQQNotificationIdentityActivationPolicyDecision(
                nil, @"unexpected", chatTypes);
        MFAssert(!badReasonDecision.activationAllowed &&
                     [badReasonDecision.reasonCode
                        isEqualToString:@"not-ready"],
                 @"unknown negative reasons must normalize to not-ready");
        puts("MFQQNotificationIdentityActivationPolicy tests passed");
    }
    return 0;
}
