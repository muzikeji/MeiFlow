#import <Foundation/Foundation.h>

#import "../SmallWindow/MFSmallWindowCrossAspectBootstrapTransaction.h"

static void MFAssert(BOOL condition, NSString *message) {
    if (!condition) {
        NSLog(@"FAIL: %@", message);
        abort();
    }
}

static void testRestoredUnderlayLifecycle(void) {
    MFSmallWindowCrossAspectBootstrapTransaction *transaction =
        [[MFSmallWindowCrossAspectBootstrapTransaction alloc]
            initWithGeneration:7
                  targetBundleIdentifier:@"portrait.target"
           sourceUnderlayBundleIdentifier:@"landscape.source"
                             targetAspect:
                MFSmallWindowOrientationAspectPortrait
                             sourceAspect:
                MFSmallWindowOrientationAspectLandscape];
    MFAssert(transaction.restorationRequired, @"source App must restore");
    MFAssert([transaction markTargetOpenRequestIssued], @"target request");
    [transaction markTargetOpenMethodReturned:YES exceptionName:nil];
    MFAssert([transaction markTargetWorkspaceReadyWithSceneIdentifier:@"scene"
                                                           sceneToken:@"s"
                                                          handleToken:@"h"
                                                         processToken:@"p"],
             @"target ready");
    MFAssert([transaction markTargetDemotionStarted], @"demotion");
    MFAssert([transaction markFloatingCommitted], @"floating commit");
    MFAssert(![transaction markCompleted], @"restore cannot be skipped");
    MFAssert([transaction markSourceRestoreRequestIssued], @"restore request");
    [transaction markSourceRestoreMethodReturned:YES exceptionName:nil];
    MFAssert([transaction markSourceUnderlayReady], @"source ready");
    MFAssert([transaction markCompleted], @"complete");
    MFAssert(transaction.isTerminal, @"terminal");
    MFAssert(transaction.stage ==
        MFSmallWindowCrossAspectBootstrapStageCompleted, @"completed stage");
}

static void testHomeUnderlayCompletesAfterFloating(void) {
    MFSmallWindowCrossAspectBootstrapTransaction *transaction =
        [[MFSmallWindowCrossAspectBootstrapTransaction alloc]
            initWithGeneration:8
                  targetBundleIdentifier:@"landscape.target"
           sourceUnderlayBundleIdentifier:@""
                             targetAspect:
                MFSmallWindowOrientationAspectLandscape
                             sourceAspect:
                MFSmallWindowOrientationAspectPortrait];
    MFAssert(!transaction.restorationRequired, @"Home needs no reopen");
    MFAssert([transaction markTargetOpenRequestIssued], @"target request");
    MFAssert([transaction markTargetWorkspaceReadyWithSceneIdentifier:@"scene"
                                                           sceneToken:@"s"
                                                          handleToken:@"h"
                                                         processToken:@"p"],
             @"target ready");
    MFAssert([transaction markTargetDemotionStarted], @"demotion");
    MFAssert([transaction markFloatingCommitted], @"floating commit");
    MFAssert([transaction markCompleted], @"Home completion");
}

static void testInvalidOrderAndFailureAreFailClosed(void) {
    MFSmallWindowCrossAspectBootstrapTransaction *transaction =
        [[MFSmallWindowCrossAspectBootstrapTransaction alloc]
            initWithGeneration:9
                  targetBundleIdentifier:@"target"
           sourceUnderlayBundleIdentifier:@"source"
                             targetAspect:
                MFSmallWindowOrientationAspectPortrait
                             sourceAspect:
                MFSmallWindowOrientationAspectLandscape];
    MFAssert(![transaction markFloatingCommitted], @"cannot skip target owner");
    MFAssert(![transaction markTargetWorkspaceReadyWithSceneIdentifier:@""
                                                            sceneToken:@"s"
                                                           handleToken:@"h"
                                                          processToken:@"p"],
             @"identity required");
    [transaction markFailedWithReason:@"timeout"];
    MFAssert(transaction.isTerminal, @"failed terminal");
    MFAssert(![transaction markTargetOpenRequestIssued], @"cannot revive");
    MFAssert([transaction.failureReason isEqualToString:@"timeout"],
             @"failure reason");
}

int main(void) {
    @autoreleasepool {
        testRestoredUnderlayLifecycle();
        testHomeUnderlayCompletesAfterFloating();
        testInvalidOrderAndFailureAreFailClosed();
        NSLog(@"MFSmallWindowCrossAspectBootstrapTransactionTests passed");
    }
    return 0;
}
