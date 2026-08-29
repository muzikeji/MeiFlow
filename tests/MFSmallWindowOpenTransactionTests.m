#import "../SmallWindow/Core/MFSmallWindowOpenTransaction.h"

#import <Foundation/Foundation.h>
#include <assert.h>
#include <stdio.h>

static NSDate *MFDate(NSTimeInterval value) {
    return [NSDate dateWithTimeIntervalSinceReferenceDate:value];
}

static MFSmallWindowOpenBeginDisposition MFBegin(
    MFSmallWindowOpenTransaction *transaction,
    NSString *bundleIdentifier,
    NSString *handleToken,
    NSDate *date
) {
    return [transaction
        beginWithBundleIdentifier:bundleIdentifier
          expectedSceneIdentifier:@"sceneID:target"
               expectedSceneToken:@"scene-token"
              expectedHandleToken:handleToken
       expectedClientProcessToken:@"process-token"
                           atDate:date
                          timeout:5.0];
}

int main(void) {
    @autoreleasepool {
        MFSmallWindowOpenTransaction *transaction =
            [[MFSmallWindowOpenTransaction alloc]
                initWithInitialGeneration:40];
        assert(transaction.state == MFSmallWindowOpenTransactionStateIdle);
        assert(transaction.generation == 40);
        assert(transaction.launcherShouldUnlock);
        assert(!transaction.isInFlight);
        assert(!transaction.isTerminal);

        NSDate *startedAt = MFDate(100.0);
        assert(MFBegin(transaction, @"app.a", @"handle-token", startedAt) ==
            MFSmallWindowOpenBeginDispositionStarted);
        assert(transaction.generation == 41);
        assert(transaction.token.length > 0);
        NSString *firstToken = transaction.token;
        NSDate *firstDeadline = transaction.deadline;
        assert(transaction.state ==
            MFSmallWindowOpenTransactionStatePreparingUnderlay);
        assert(transaction.isInFlight);
        assert(!transaction.launcherShouldUnlock);

        assert(MFBegin(transaction, @"app.a", @"handle-token",
                       MFDate(101.0)) ==
            MFSmallWindowOpenBeginDispositionCoalesced);
        assert(transaction.generation == 41);
        assert([transaction.token isEqualToString:firstToken]);
        assert([transaction.deadline isEqualToDate:firstDeadline]);
        assert(transaction.coalescedRequestCount == 1);

        assert(MFBegin(transaction, @"app.b", @"handle-token",
                       MFDate(101.5)) ==
            MFSmallWindowOpenBeginDispositionRejectedBusy);
        assert(MFBegin(transaction, @"app.a", @"different-handle",
                       MFDate(101.6)) ==
            MFSmallWindowOpenBeginDispositionRejectedBusy);
        assert(transaction.generation == 41);
        assert([transaction.token isEqualToString:firstToken]);
        assert(transaction.rejectedRequestCount == 2);

        assert(![transaction advanceToState:
            MFSmallWindowOpenTransactionStateWaitingSurface
                                      atDate:MFDate(102.0)]);
        assert([transaction advanceToState:
            MFSmallWindowOpenTransactionStateWaitingWorkspaceRelease
                                     atDate:MFDate(102.0)]);
        assert([transaction advanceToState:
            MFSmallWindowOpenTransactionStatePreparingPresenter
                                     atDate:MFDate(102.5)]);
        assert([transaction advanceToState:
            MFSmallWindowOpenTransactionStateWaitingSurface
                                     atDate:MFDate(103.0)]);
        assert(![transaction failIfExpiredAtDate:MFDate(104.9)]);
        assert([transaction markCommittedAtDate:MFDate(105.0)]);
        assert(transaction.isTerminal);
        assert(!transaction.isInFlight);
        assert(!transaction.launcherShouldUnlock);

        NSDictionary<NSString *, id> *snapshot =
            [transaction diagnosticSnapshotAtDate:MFDate(106.0)];
        assert([snapshot[@"state"] isEqualToString:@"committed"]);
        assert([snapshot[@"token"] isEqualToString:firstToken]);
        assert([snapshot[@"generation"] unsignedIntegerValue] == 41);
        assert([snapshot[@"launcherShouldUnlock"] boolValue] == NO);
        assert([snapshot[@"expectedHandleToken"]
            isEqualToString:@"handle-token"]);
        assert([snapshot[@"stateEnteredAt"] count] == 5);

        assert(MFBegin(transaction, @"app.a", @"handle-token",
                       MFDate(107.0)) ==
            MFSmallWindowOpenBeginDispositionRejectedCommitted);
        assert(transaction.generation == 41);
        assert([transaction.token isEqualToString:firstToken]);
        assert([transaction resetToIdle]);
        assert(transaction.launcherShouldUnlock);
        assert(transaction.token.length == 0);
        assert(MFBegin(transaction, @"app.a", @"handle-token",
                       MFDate(108.0)) ==
            MFSmallWindowOpenBeginDispositionStarted);
        assert(transaction.generation == 42);
        assert([transaction markCancelledWithReason:@"test-terminal-report"
                                             atDate:MFDate(109.0)]);
        NSDictionary<NSString *, id> *terminalSnapshot =
            [transaction diagnosticSnapshotAtDate:MFDate(109.0)];
        assert([terminalSnapshot[@"state"] isEqualToString:@"cancelled"]);
        assert([transaction resetToIdle]);
        assert(transaction.state == MFSmallWindowOpenTransactionStateIdle);
        assert(transaction.launcherShouldUnlock);

        assert(MFBegin(transaction, @"app.a", @"handle-token",
                       MFDate(200.0)) ==
            MFSmallWindowOpenBeginDispositionStarted);
        assert(transaction.generation == 43);
        assert(![transaction.token isEqualToString:firstToken]);
        assert([transaction markFailedWithReason:@"presenter-failed"
                                          atDate:MFDate(201.0)]);
        assert(transaction.state ==
            MFSmallWindowOpenTransactionStateFailed);
        assert(transaction.launcherShouldUnlock);
        assert([transaction.terminalReason
            isEqualToString:@"presenter-failed"]);

        assert(MFBegin(transaction, @"app.a", @"handle-token",
                       MFDate(300.0)) ==
            MFSmallWindowOpenBeginDispositionStarted);
        assert(transaction.generation == 44);
        assert([transaction markCancelledWithReason:@"scene-destroyed"
                                             atDate:MFDate(301.0)]);
        assert(transaction.state ==
            MFSmallWindowOpenTransactionStateCancelled);
        assert(transaction.launcherShouldUnlock);

        assert(MFBegin(transaction, @"app.a", @"handle-token",
                       MFDate(400.0)) ==
            MFSmallWindowOpenBeginDispositionStarted);
        assert(transaction.generation == 45);
        assert(![transaction failIfExpiredAtDate:MFDate(404.999)]);
        assert([transaction failIfExpiredAtDate:MFDate(405.0)]);
        assert(transaction.state ==
            MFSmallWindowOpenTransactionStateFailed);
        assert(transaction.launcherShouldUnlock);
        assert([transaction.terminalReason
            isEqualToString:@"deadline-expired"]);

        NSUInteger generation = transaction.generation;
        assert([transaction
            beginWithBundleIdentifier:@""
              expectedSceneIdentifier:@""
                   expectedSceneToken:@""
                  expectedHandleToken:@""
           expectedClientProcessToken:@""
                               atDate:MFDate(500.0)
                              timeout:5.0] ==
            MFSmallWindowOpenBeginDispositionRejectedInvalid);
        assert(transaction.generation == generation);

        MFSmallWindowOpenTransaction *cold =
            [[MFSmallWindowOpenTransaction alloc] init];
        assert([cold
            beginWithBundleIdentifier:@"app.cold"
              expectedSceneIdentifier:@""
                   expectedSceneToken:@""
                  expectedHandleToken:@""
           expectedClientProcessToken:@""
                               atDate:MFDate(600.0)
                              timeout:22.0] ==
            MFSmallWindowOpenBeginDispositionStarted);
        assert(![cold bindExpectedSceneIdentifier:@""
                                      sceneToken:@"scene-token"
                                     handleToken:@"handle-token"
                              clientProcessToken:@"process-token"]);
        assert([cold bindExpectedSceneIdentifier:@"sceneID:app.cold-default"
                                      sceneToken:@"scene-token"
                                     handleToken:@"handle-token"
                              clientProcessToken:@"process-token"]);
        assert([cold.expectedSceneIdentifier
            isEqualToString:@"sceneID:app.cold-default"]);
        assert(![cold bindExpectedSceneIdentifier:@"sceneID:replacement"
                                       sceneToken:@"replacement-scene"
                                      handleToken:@"replacement-handle"
                               clientProcessToken:@"replacement-process"]);
        assert([cold advanceToState:
            MFSmallWindowOpenTransactionStateWaitingWorkspaceRelease
                                  atDate:MFDate(601.0)]);
        assert(![cold bindExpectedSceneIdentifier:@"sceneID:late"
                                       sceneToken:@"late-scene"
                                      handleToken:@"late-handle"
                               clientProcessToken:@"late-process"]);

        // 185 pre-arms the bundle reservation, advances to
        // WaitingWorkspaceRelease, and only then receives the first exact
        // Scene identity. Characterize the existing one-time bind contract in
        // that state without changing the production API.
        MFSmallWindowOpenTransaction *coldWaiting =
            [[MFSmallWindowOpenTransaction alloc] init];
        assert([coldWaiting
            beginWithBundleIdentifier:@"app.cold-waiting"
              expectedSceneIdentifier:@""
                   expectedSceneToken:@""
                  expectedHandleToken:@""
           expectedClientProcessToken:@""
                               atDate:MFDate(700.0)
                              timeout:22.0] ==
            MFSmallWindowOpenBeginDispositionStarted);
        assert([coldWaiting advanceToState:
            MFSmallWindowOpenTransactionStateWaitingWorkspaceRelease
                                         atDate:MFDate(701.0)]);
        assert([coldWaiting
            bindExpectedSceneIdentifier:
                @"sceneID:app.cold-waiting-default"
                              sceneToken:@"waiting-scene"
                             handleToken:@"waiting-handle"
                      clientProcessToken:@"waiting-process"]);
        assert([coldWaiting.expectedHandleToken
            isEqualToString:@"waiting-handle"]);
        assert(![coldWaiting
            bindExpectedSceneIdentifier:
                @"sceneID:app.cold-waiting-default"
                              sceneToken:@"waiting-scene"
                             handleToken:@"waiting-handle"
                      clientProcessToken:@"waiting-process"]);
    }
    puts("MFSmallWindowOpenTransactionTests passed");
    return 0;
}
