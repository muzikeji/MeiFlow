#import <Foundation/Foundation.h>

#import "../QuickReply/MFQuickSessionDockInteractionPolicy.h"

static void MFAssert(BOOL condition, NSString *message) {
    if (!condition) {
        NSLog(@"MFQuickSessionDockInteractionPolicyTests failed: %@", message);
        exit(1);
    }
}

int main(void) {
    @autoreleasepool {
        MFQuickSessionDockInteractionDecision disabled =
            MFQuickSessionDockInteractionDecisionMake(YES, NO, NO, NO);
        MFAssert(!disabled.activationEnabled &&
                     !disabled.preferenceActionsEnabled,
                 @"QQ live avatar must be visible but inert");

        MFQuickSessionDockInteractionDecision activationOnly =
            MFQuickSessionDockInteractionDecisionMake(YES, NO, YES, NO);
        MFAssert(activationOnly.activationEnabled &&
                     !activationOnly.preferenceActionsEnabled,
                 @"activation and preference capabilities must be independent");

        MFQuickSessionDockInteractionDecision pending =
            MFQuickSessionDockInteractionDecisionMake(YES, YES, YES, YES);
        MFAssert(!pending.activationEnabled &&
                     !pending.preferenceActionsEnabled,
                 @"pending single-flight must disable all item actions");

        MFQuickSessionDockInteractionDecision rebinding =
            MFQuickSessionDockInteractionDecisionMake(NO, NO, YES, YES);
        MFAssert(!rebinding.activationEnabled &&
                     !rebinding.preferenceActionsEnabled,
                 @"global generation gate must dominate item capabilities");
        NSLog(@"MFQuickSessionDockInteractionPolicyTests passed");
    }
    return 0;
}
