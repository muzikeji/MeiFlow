#import <Foundation/Foundation.h>

#import "../QuickReply/MFQuickSessionDockInteractionPolicy.h"

extern NSString * _Nullable MFQuickSessionDockNextPinnedHandle(
    NSString * _Nullable currentPinnedHandle,
    NSString *requestedHandle
);

extern NSString * _Nullable MFQuickSessionDockSelectionAfterCompletion(
    BOOL liveDisplayChannel,
    BOOL acknowledged,
    BOOL success,
    NSString * _Nullable targetHandle,
    NSString * _Nullable latestRemoteHandle,
    BOOL remoteSelectionObservedWhilePending
);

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

        MFAssert(MFQuickSessionDockUsesPlatformActivationTransport(
                     YES, YES),
                 @"a live WeChat item must activate through the same "
                  "platform transport that owns its opaque handle");
        MFAssert(!MFQuickSessionDockUsesPlatformActivationTransport(
                     NO, YES),
                 @"a legacy WeChat snapshot must retain its legacy "
                  "activation transport");
        MFAssert(MFQuickSessionDockUsesPlatformActivationTransport(
                     YES, NO),
                 @"other live platform items must use platform transport");
        MFAssert(MFQuickSessionDockUsesPlatformActivationTransport(
                     NO, NO),
                 @"existing non-WeChat platform items must keep using "
                  "platform transport");

        NSString *handleA = @"AAAAAAAA-AAAA-4AAA-8AAA-AAAAAAAAAAAA";
        NSString *handleB = @"BBBBBBBB-BBBB-4BBB-8BBB-BBBBBBBBBBBB";
        MFAssert(MFQuickSessionDockShouldApplyConfirmedPendingSelection(
                     YES, YES, handleB, handleB) &&
                 !MFQuickSessionDockShouldApplyConfirmedPendingSelection(
                     YES, YES, handleB, handleA) &&
                 !MFQuickSessionDockShouldApplyConfirmedPendingSelection(
                     YES, NO, handleB, handleB) &&
                 !MFQuickSessionDockShouldApplyConfirmedPendingSelection(
                     NO, YES, handleB, handleB) &&
                 !MFQuickSessionDockShouldApplyConfirmedPendingSelection(
                     YES, YES, nil, handleB) &&
                 !MFQuickSessionDockShouldApplyConfirmedPendingSelection(
                     YES, YES, handleB, nil),
                 @"only an authoritative exact pending-target selection may "
                  "move the blue ring before activation ACK");
        MFAssert([[MFQuickSessionDockNextPinnedHandle(nil, handleA)
                    uppercaseString] isEqualToString:handleA] &&
                 [MFQuickSessionDockNextPinnedHandle(handleA, handleA)
                    length] == 0 &&
                 [MFQuickSessionDockNextPinnedHandle(handleA, handleB)
                    isEqualToString:handleB],
                 @"legacy pin interaction is not the same toggle contract as QQ live-v2");
        MFAssert([MFQuickSessionDockSelectionAfterCompletion(
                        YES, YES, YES, handleB, handleA, YES)
                    isEqualToString:handleA] &&
                 MFQuickSessionDockSelectionAfterCompletion(
                        YES, YES, YES, handleB, nil, YES) == nil &&
                 [[MFQuickSessionDockSelectionAfterCompletion(
                        YES, YES, YES, handleB, nil, NO)
                    uppercaseString] isEqualToString:handleB] &&
                 [[MFQuickSessionDockSelectionAfterCompletion(
                        NO, YES, YES, handleB, handleA, YES)
                    uppercaseString] isEqualToString:handleB] &&
                 [[MFQuickSessionDockSelectionAfterCompletion(
                        YES, YES, NO, handleB, handleA, YES)
                    uppercaseString] isEqualToString:handleA],
                 @"activation ACK can overwrite a newer real visible-conversation selection");
        NSLog(@"MFQuickSessionDockInteractionPolicyTests passed");
    }
    return 0;
}
