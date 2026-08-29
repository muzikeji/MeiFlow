#import <Foundation/Foundation.h>

#import "../SmallWindow/Core/MFSmallWindowWorkspaceIssuanceGate.h"

static void MFTestCancellationWins(void) {
    MFSmallWindowWorkspaceIssuanceGate *gate =
        [[MFSmallWindowWorkspaceIssuanceGate alloc]
            initWithGeneration:11
            reservationIdentifier:@"reservation-cancel"];
    NSCAssert([gate cancelBeforeIssuance], @"first cancellation must win");
    NSCAssert(gate.cancelled, @"cancelled state must be observable");
    NSCAssert(!gate.issuanceBegan, @"cancelled gate must not be issued");
    NSCAssert(![gate beginIssuance],
              @"a cancelled queued block must not issue Workspace");
    NSCAssert(![gate cancelBeforeIssuance],
              @"cancellation must be one-shot");
}

static void MFTestIssuanceWins(void) {
    MFSmallWindowWorkspaceIssuanceGate *gate =
        [[MFSmallWindowWorkspaceIssuanceGate alloc]
            initWithGeneration:12
            reservationIdentifier:@"reservation-issued"];
    NSCAssert([gate beginIssuance], @"first queue entry must issue once");
    NSCAssert(gate.issuanceBegan, @"issuance state must be observable");
    NSCAssert(!gate.cancelled, @"issued gate is not retroactively cancelled");
    NSCAssert(![gate beginIssuance], @"Workspace issuance must be one-shot");
    NSCAssert(![gate cancelBeforeIssuance],
              @"cancel cannot claim an already-issued operation");
    NSCAssert(gate.generation == 12, @"generation identity must be immutable");
    NSCAssert([gate.reservationIdentifier
        isEqualToString:@"reservation-issued"],
        @"reservation identity must be immutable");
}

static void MFTestConcurrentWinnerIsUnique(void) {
    for (NSUInteger iteration = 0; iteration < 100; iteration += 1) {
        MFSmallWindowWorkspaceIssuanceGate *gate =
            [[MFSmallWindowWorkspaceIssuanceGate alloc]
                initWithGeneration:iteration + 1
                reservationIdentifier:[NSString stringWithFormat:
                    @"reservation-%lu", (unsigned long)iteration]];
        dispatch_group_t group = dispatch_group_create();
        dispatch_queue_t queue = dispatch_get_global_queue(
            QOS_CLASS_USER_INITIATED, 0);
        __block BOOL began = NO;
        __block BOOL cancelled = NO;
        dispatch_group_async(group, queue, ^{
            began = [gate beginIssuance];
        });
        dispatch_group_async(group, queue, ^{
            cancelled = [gate cancelBeforeIssuance];
        });
        NSCAssert(dispatch_group_wait(group,
            dispatch_time(DISPATCH_TIME_NOW,
                (int64_t)(1.0 * NSEC_PER_SEC))) == 0,
            @"gate race must finish");
        NSCAssert(began != cancelled,
                  @"exactly one of issuance or cancellation must win");
        NSCAssert(gate.issuanceBegan != gate.cancelled,
                  @"terminal gate states must be mutually exclusive");
    }
}

int main(void) {
    @autoreleasepool {
        MFTestCancellationWins();
        MFTestIssuanceWins();
        MFTestConcurrentWinnerIsUnique();
    }
    puts("MFSmallWindowWorkspaceIssuanceGateTests passed");
    return 0;
}
