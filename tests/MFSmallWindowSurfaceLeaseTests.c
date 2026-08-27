#include "../SmallWindow/Core/MFSmallWindowSurfaceLease.h"

#include <assert.h>
#include <stdio.h>

static void testReadinessTransitions(void) {
    assert(MFSmallWindowSurfaceLeaseCanTransition(
        MFSmallWindowSurfaceLeaseStateWaiting,
        MFSmallWindowSurfaceLeaseStateLive));
    assert(MFSmallWindowSurfaceLeaseCanTransition(
        MFSmallWindowSurfaceLeaseStateLive,
        MFSmallWindowSurfaceLeaseStateFrozen));
    assert(MFSmallWindowSurfaceLeaseCanTransition(
        MFSmallWindowSurfaceLeaseStateFrozen,
        MFSmallWindowSurfaceLeaseStateRebinding));
    assert(MFSmallWindowSurfaceLeaseCanTransition(
        MFSmallWindowSurfaceLeaseStateRebinding,
        MFSmallWindowSurfaceLeaseStateLive));
    assert(MFSmallWindowSurfaceLeaseCanTransition(
        MFSmallWindowSurfaceLeaseStateRebinding,
        MFSmallWindowSurfaceLeaseStateFrozen));
    assert(MFSmallWindowSurfaceLeaseCanTransition(
        MFSmallWindowSurfaceLeaseStateLive,
        MFSmallWindowSurfaceLeaseStateClosed));
    assert(MFSmallWindowSurfaceLeaseCanTransition(
        MFSmallWindowSurfaceLeaseStateClosed,
        MFSmallWindowSurfaceLeaseStateWaiting));

    assert(!MFSmallWindowSurfaceLeaseCanTransition(
        MFSmallWindowSurfaceLeaseStateWaiting,
        MFSmallWindowSurfaceLeaseStateRebinding));
    assert(!MFSmallWindowSurfaceLeaseCanTransition(
        MFSmallWindowSurfaceLeaseStateLive,
        MFSmallWindowSurfaceLeaseStateRebinding));
    assert(!MFSmallWindowSurfaceLeaseCanTransition(
        MFSmallWindowSurfaceLeaseStateFrozen,
        MFSmallWindowSurfaceLeaseStateLive));
}

static void testColdAcquisition(void) {
    MFSmallWindowSurfaceLease lease = MFSmallWindowSurfaceLeaseMake(
        MFSmallWindowSurfaceOwnerNone,
        MFSmallWindowUnderlayPolicyPreserveCurrentApp);

    assert(MFSmallWindowSurfaceLeaseIsValid(&lease));
    assert(!MFSmallWindowSurfaceLeaseHasLiveOwner(&lease));
    assert(MFSmallWindowSurfaceLeaseBeginTransfer(
        &lease,
        MFSmallWindowSurfaceOwnerMeiFlowFloating,
        MFSmallWindowUnderlayPolicyPreserveCurrentApp,
        1));
    assert(lease.transferPhase == MFSmallWindowSurfaceTransferPhaseSourceReleased);
    assert(lease.owner == MFSmallWindowSurfaceOwnerNone);
    assert(!MFSmallWindowSurfaceLeaseReleaseSource(&lease, 1));
    assert(MFSmallWindowSurfaceLeaseCommitTarget(&lease, 1));
    assert(lease.owner == MFSmallWindowSurfaceOwnerMeiFlowFloating);
    assert(MFSmallWindowSurfaceLeaseHasLiveOwner(&lease));
}

static void testOwnerTransferRequiresRelease(void) {
    MFSmallWindowSurfaceLease lease = MFSmallWindowSurfaceLeaseMake(
        MFSmallWindowSurfaceOwnerWorkspaceFull,
        MFSmallWindowUnderlayPolicyPreserveCurrentApp);

    assert(MFSmallWindowSurfaceLeaseBeginTransfer(
        &lease,
        MFSmallWindowSurfaceOwnerMeiFlowFloating,
        MFSmallWindowUnderlayPolicyHome,
        7));
    assert(lease.transferPhase == MFSmallWindowSurfaceTransferPhasePrepared);
    assert(lease.owner == MFSmallWindowSurfaceOwnerWorkspaceFull);
    assert(lease.targetOwner == MFSmallWindowSurfaceOwnerMeiFlowFloating);
    assert(lease.underlayPolicy == MFSmallWindowUnderlayPolicyPreserveCurrentApp);
    assert(lease.targetUnderlayPolicy == MFSmallWindowUnderlayPolicyHome);

    /* A pending target is not acquired and cannot be committed over source. */
    assert(!MFSmallWindowSurfaceLeaseCommitTarget(&lease, 7));
    assert(lease.owner == MFSmallWindowSurfaceOwnerWorkspaceFull);

    assert(MFSmallWindowSurfaceLeaseAcquireTarget(&lease, 7));
    assert(lease.transferPhase ==
        MFSmallWindowSurfaceTransferPhaseTargetAcquired);
    assert(lease.owner == MFSmallWindowSurfaceOwnerWorkspaceFull);
    assert(!MFSmallWindowSurfaceLeaseCommitTarget(&lease, 7));
    assert(MFSmallWindowSurfaceLeaseReleaseSource(&lease, 7));
    assert(lease.owner == MFSmallWindowSurfaceOwnerNone);
    assert(!MFSmallWindowSurfaceLeaseHasLiveOwner(&lease));
    assert(!MFSmallWindowSurfaceLeaseBeginTransfer(
        &lease,
        MFSmallWindowSurfaceOwnerWorkspaceFull,
        MFSmallWindowUnderlayPolicyPreserveCurrentApp,
        8));

    assert(MFSmallWindowSurfaceLeaseCommitTarget(&lease, 7));
    assert(lease.owner == MFSmallWindowSurfaceOwnerMeiFlowFloating);
    assert(lease.underlayPolicy == MFSmallWindowUnderlayPolicyHome);
    assert(lease.transferPhase == MFSmallWindowSurfaceTransferPhaseIdle);
}

static void testReverseTransfer(void) {
    MFSmallWindowSurfaceLease lease = MFSmallWindowSurfaceLeaseMake(
        MFSmallWindowSurfaceOwnerMeiFlowFloating,
        MFSmallWindowUnderlayPolicyPreserveCurrentApp);

    assert(MFSmallWindowSurfaceLeaseBeginTransfer(
        &lease,
        MFSmallWindowSurfaceOwnerWorkspaceFull,
        MFSmallWindowUnderlayPolicyHome,
        11));
    assert(MFSmallWindowSurfaceLeaseReleaseSource(&lease, 11));
    assert(MFSmallWindowSurfaceLeaseCommitTarget(&lease, 11));
    assert(lease.owner == MFSmallWindowSurfaceOwnerWorkspaceFull);
    assert(lease.underlayPolicy == MFSmallWindowUnderlayPolicyHome);
}

static void testCancellationBoundaries(void) {
    MFSmallWindowSurfaceLease beforeRelease = MFSmallWindowSurfaceLeaseMake(
        MFSmallWindowSurfaceOwnerWorkspaceFull,
        MFSmallWindowUnderlayPolicyPreserveCurrentApp);
    assert(MFSmallWindowSurfaceLeaseBeginTransfer(
        &beforeRelease,
        MFSmallWindowSurfaceOwnerMeiFlowFloating,
        MFSmallWindowUnderlayPolicyHome,
        20));
    assert(MFSmallWindowSurfaceLeaseAcquireTarget(&beforeRelease, 20));
    assert(MFSmallWindowSurfaceLeaseCancelTransfer(&beforeRelease, 20));
    assert(beforeRelease.owner == MFSmallWindowSurfaceOwnerWorkspaceFull);
    assert(beforeRelease.underlayPolicy ==
        MFSmallWindowUnderlayPolicyPreserveCurrentApp);

    MFSmallWindowSurfaceLease afterRelease = MFSmallWindowSurfaceLeaseMake(
        MFSmallWindowSurfaceOwnerWorkspaceFull,
        MFSmallWindowUnderlayPolicyPreserveCurrentApp);
    assert(MFSmallWindowSurfaceLeaseBeginTransfer(
        &afterRelease,
        MFSmallWindowSurfaceOwnerMeiFlowFloating,
        MFSmallWindowUnderlayPolicyHome,
        21));
    assert(MFSmallWindowSurfaceLeaseReleaseSource(&afterRelease, 21));
    assert(MFSmallWindowSurfaceLeaseCancelTransfer(&afterRelease, 21));
    assert(afterRelease.owner == MFSmallWindowSurfaceOwnerNone);
    assert(!MFSmallWindowSurfaceLeaseHasLiveOwner(&afterRelease));
    assert(afterRelease.underlayPolicy ==
        MFSmallWindowUnderlayPolicyPreserveCurrentApp);
}

static void testTargetAcquireGuards(void) {
    MFSmallWindowSurfaceLease lease = MFSmallWindowSurfaceLeaseMake(
        MFSmallWindowSurfaceOwnerWorkspaceFull,
        MFSmallWindowUnderlayPolicyHome);
    assert(!MFSmallWindowSurfaceLeaseAcquireTarget(&lease, 1));
    assert(MFSmallWindowSurfaceLeaseBeginTransfer(
        &lease,
        MFSmallWindowSurfaceOwnerMeiFlowFloating,
        MFSmallWindowUnderlayPolicyHome,
        4));
    assert(!MFSmallWindowSurfaceLeaseAcquireTarget(&lease, 3));
    assert(MFSmallWindowSurfaceLeaseAcquireTarget(&lease, 4));
    assert(!MFSmallWindowSurfaceLeaseAcquireTarget(&lease, 4));
    assert(MFSmallWindowSurfaceLeaseReleaseSource(&lease, 4));
    assert(!MFSmallWindowSurfaceLeaseAcquireTarget(&lease, 4));
}

static void testTargetStagingAdmission(void) {
    MFSmallWindowSurfaceLease cold = MFSmallWindowSurfaceLeaseMake(
        MFSmallWindowSurfaceOwnerNone,
        MFSmallWindowUnderlayPolicyPreserveCurrentApp);
    assert(!MFSmallWindowSurfaceLeaseCanStageTarget(
        &cold, MFSmallWindowSurfaceOwnerMeiFlowFloating));
    assert(MFSmallWindowSurfaceLeaseBeginTransfer(
        &cold,
        MFSmallWindowSurfaceOwnerMeiFlowFloating,
        MFSmallWindowUnderlayPolicyPreserveCurrentApp,
        1));
    assert(cold.transferPhase ==
        MFSmallWindowSurfaceTransferPhaseSourceReleased);
    assert(MFSmallWindowSurfaceLeaseCanStageTarget(
        &cold, MFSmallWindowSurfaceOwnerMeiFlowFloating));
    assert(!MFSmallWindowSurfaceLeaseCanStageTarget(
        &cold, MFSmallWindowSurfaceOwnerWorkspaceFull));

    MFSmallWindowSurfaceLease handoff = MFSmallWindowSurfaceLeaseMake(
        MFSmallWindowSurfaceOwnerWorkspaceFull,
        MFSmallWindowUnderlayPolicyHome);
    assert(MFSmallWindowSurfaceLeaseBeginTransfer(
        &handoff,
        MFSmallWindowSurfaceOwnerMeiFlowFloating,
        MFSmallWindowUnderlayPolicyHome,
        2));
    assert(handoff.transferPhase ==
        MFSmallWindowSurfaceTransferPhasePrepared);
    assert(MFSmallWindowSurfaceLeaseCanStageTarget(
        &handoff, MFSmallWindowSurfaceOwnerMeiFlowFloating));
    assert(MFSmallWindowSurfaceLeaseAcquireTarget(&handoff, 2));
    assert(!MFSmallWindowSurfaceLeaseCanStageTarget(
        &handoff, MFSmallWindowSurfaceOwnerMeiFlowFloating));
}

static void testCommitDispositionWaitsForSourceRelease(void) {
    MFSmallWindowSurfaceLease lease = MFSmallWindowSurfaceLeaseMake(
        MFSmallWindowSurfaceOwnerWorkspaceFull,
        MFSmallWindowUnderlayPolicyHome);
    assert(MFSmallWindowSurfaceLeaseBeginTransfer(
        &lease,
        MFSmallWindowSurfaceOwnerMeiFlowFloating,
        MFSmallWindowUnderlayPolicyHome,
        9));
    assert(MFSmallWindowSurfaceLeaseCommitDisposition(
        &lease,
        MFSmallWindowSurfaceOwnerMeiFlowFloating,
        true) == MFSmallWindowSurfaceCommitDispositionReject);
    assert(MFSmallWindowSurfaceLeaseAcquireTarget(&lease, 9));
    assert(MFSmallWindowSurfaceLeaseCommitDisposition(
        &lease,
        MFSmallWindowSurfaceOwnerMeiFlowFloating,
        false) == MFSmallWindowSurfaceCommitDispositionReject);
    assert(MFSmallWindowSurfaceLeaseCommitDisposition(
        &lease,
        MFSmallWindowSurfaceOwnerMeiFlowFloating,
        true) ==
            MFSmallWindowSurfaceCommitDispositionWaitForSourceRelease);
    assert(MFSmallWindowSurfaceLeaseReleaseSource(&lease, 9));
    assert(MFSmallWindowSurfaceLeaseCommitDisposition(
        &lease,
        MFSmallWindowSurfaceOwnerMeiFlowFloating,
        true) == MFSmallWindowSurfaceCommitDispositionCommit);
    assert(MFSmallWindowSurfaceLeaseCommitTarget(&lease, 9));
}

static void testGenerationAndOwnerGuards(void) {
    MFSmallWindowSurfaceLease lease = MFSmallWindowSurfaceLeaseMake(
        MFSmallWindowSurfaceOwnerMeiFlowFloating,
        MFSmallWindowUnderlayPolicyPreserveCurrentApp);

    assert(!MFSmallWindowSurfaceLeaseBeginTransfer(
        &lease,
        MFSmallWindowSurfaceOwnerMeiFlowFloating,
        MFSmallWindowUnderlayPolicyHome,
        1));
    assert(MFSmallWindowSurfaceLeaseBeginTransfer(
        &lease,
        MFSmallWindowSurfaceOwnerWorkspaceFull,
        MFSmallWindowUnderlayPolicyPreserveCurrentApp,
        2));
    assert(!MFSmallWindowSurfaceLeaseReleaseSource(&lease, 1));
    assert(!MFSmallWindowSurfaceLeaseCommitTarget(&lease, 1));
    assert(MFSmallWindowSurfaceLeaseCancelTransfer(&lease, 2));

    assert(MFSmallWindowSurfaceLeaseClose(
        &lease,
        MFSmallWindowSurfaceOwnerMeiFlowFloating,
        3));
    assert(lease.owner == MFSmallWindowSurfaceOwnerNone);
    assert(!MFSmallWindowSurfaceLeaseClose(
        &lease,
        MFSmallWindowSurfaceOwnerWorkspaceFull,
        4));
    assert(!MFSmallWindowSurfaceLeaseBeginTransfer(
        &lease,
        MFSmallWindowSurfaceOwnerWorkspaceFull,
        MFSmallWindowUnderlayPolicyHome,
        3));
}

static void testUnderlayIsIndependentFromOwner(void) {
    MFSmallWindowSurfaceLease preserve = MFSmallWindowSurfaceLeaseMake(
        MFSmallWindowSurfaceOwnerMeiFlowFloating,
        MFSmallWindowUnderlayPolicyPreserveCurrentApp);
    MFSmallWindowSurfaceLease home = MFSmallWindowSurfaceLeaseMake(
        MFSmallWindowSurfaceOwnerMeiFlowFloating,
        MFSmallWindowUnderlayPolicyHome);

    assert(MFSmallWindowSurfaceLeaseIsValid(&preserve));
    assert(MFSmallWindowSurfaceLeaseIsValid(&home));
    assert(preserve.owner == home.owner);
    assert(preserve.underlayPolicy != home.underlayPolicy);
}

static void testForgedDualOwnershipIsInvalid(void) {
    MFSmallWindowSurfaceLease forged = MFSmallWindowSurfaceLeaseMake(
        MFSmallWindowSurfaceOwnerWorkspaceFull,
        MFSmallWindowUnderlayPolicyPreserveCurrentApp);
    forged.sourceOwner = MFSmallWindowSurfaceOwnerMeiFlowFloating;
    forged.targetOwner = MFSmallWindowSurfaceOwnerWorkspaceFull;
    forged.targetUnderlayPolicy = MFSmallWindowUnderlayPolicyHome;
    forged.transferPhase = MFSmallWindowSurfaceTransferPhasePrepared;
    forged.generation = 30;

    assert(!MFSmallWindowSurfaceLeaseIsValid(&forged));
    assert(!MFSmallWindowSurfaceLeaseHasLiveOwner(&forged));
}

int main(void) {
    testReadinessTransitions();
    testColdAcquisition();
    testOwnerTransferRequiresRelease();
    testReverseTransfer();
    testCancellationBoundaries();
    testTargetAcquireGuards();
    testTargetStagingAdmission();
    testCommitDispositionWaitsForSourceRelease();
    testGenerationAndOwnerGuards();
    testUnderlayIsIndependentFromOwner();
    testForgedDualOwnershipIsInvalid();

    puts("MFSmallWindowSurfaceLeaseTests passed");
    return 0;
}
