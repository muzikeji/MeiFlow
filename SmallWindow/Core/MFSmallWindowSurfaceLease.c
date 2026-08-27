#include "MFSmallWindowSurfaceLease.h"

#include <stddef.h>

static bool MFSmallWindowSurfaceOwnerIsValid(
    MFSmallWindowSurfaceOwner owner
) {
    return owner == MFSmallWindowSurfaceOwnerNone ||
        owner == MFSmallWindowSurfaceOwnerMeiFlowFloating ||
        owner == MFSmallWindowSurfaceOwnerWorkspaceFull;
}

static bool MFSmallWindowSurfaceOwnerIsLive(
    MFSmallWindowSurfaceOwner owner
) {
    return owner == MFSmallWindowSurfaceOwnerMeiFlowFloating ||
        owner == MFSmallWindowSurfaceOwnerWorkspaceFull;
}

static bool MFSmallWindowUnderlayPolicyIsValid(
    MFSmallWindowUnderlayPolicy policy
) {
    return policy == MFSmallWindowUnderlayPolicyPreserveCurrentApp ||
        policy == MFSmallWindowUnderlayPolicyHome;
}

static void MFSmallWindowSurfaceLeaseClearTransfer(
    MFSmallWindowSurfaceLease *lease
) {
    lease->sourceOwner = MFSmallWindowSurfaceOwnerNone;
    lease->targetOwner = MFSmallWindowSurfaceOwnerNone;
    lease->targetUnderlayPolicy = lease->underlayPolicy;
    lease->transferPhase = MFSmallWindowSurfaceTransferPhaseIdle;
}

bool MFSmallWindowSurfaceLeaseCanTransition(
    MFSmallWindowSurfaceLeaseState fromState,
    MFSmallWindowSurfaceLeaseState toState
) {
    switch (fromState) {
        case MFSmallWindowSurfaceLeaseStateWaiting:
            return toState == MFSmallWindowSurfaceLeaseStateLive ||
                toState == MFSmallWindowSurfaceLeaseStateClosed;
        case MFSmallWindowSurfaceLeaseStateLive:
            return toState == MFSmallWindowSurfaceLeaseStateFrozen ||
                toState == MFSmallWindowSurfaceLeaseStateClosed;
        case MFSmallWindowSurfaceLeaseStateFrozen:
            return toState == MFSmallWindowSurfaceLeaseStateRebinding ||
                toState == MFSmallWindowSurfaceLeaseStateClosed;
        case MFSmallWindowSurfaceLeaseStateRebinding:
            return toState == MFSmallWindowSurfaceLeaseStateLive ||
                toState == MFSmallWindowSurfaceLeaseStateFrozen ||
                toState == MFSmallWindowSurfaceLeaseStateClosed;
        case MFSmallWindowSurfaceLeaseStateClosed:
            return toState == MFSmallWindowSurfaceLeaseStateWaiting;
    }
    return false;
}

MFSmallWindowSurfaceLease MFSmallWindowSurfaceLeaseMake(
    MFSmallWindowSurfaceOwner owner,
    MFSmallWindowUnderlayPolicy underlayPolicy
) {
    MFSmallWindowSurfaceLease lease = {
        .owner = owner,
        .sourceOwner = MFSmallWindowSurfaceOwnerNone,
        .targetOwner = MFSmallWindowSurfaceOwnerNone,
        .underlayPolicy = underlayPolicy,
        .targetUnderlayPolicy = underlayPolicy,
        .transferPhase = MFSmallWindowSurfaceTransferPhaseIdle,
        .generation = 0
    };
    return lease;
}

bool MFSmallWindowSurfaceLeaseIsValid(
    const MFSmallWindowSurfaceLease *lease
) {
    if (lease == NULL ||
        !MFSmallWindowSurfaceOwnerIsValid(lease->owner) ||
        !MFSmallWindowSurfaceOwnerIsValid(lease->sourceOwner) ||
        !MFSmallWindowSurfaceOwnerIsValid(lease->targetOwner) ||
        !MFSmallWindowUnderlayPolicyIsValid(lease->underlayPolicy) ||
        !MFSmallWindowUnderlayPolicyIsValid(lease->targetUnderlayPolicy)) {
        return false;
    }

    switch (lease->transferPhase) {
        case MFSmallWindowSurfaceTransferPhaseIdle:
            return lease->sourceOwner == MFSmallWindowSurfaceOwnerNone &&
                lease->targetOwner == MFSmallWindowSurfaceOwnerNone &&
                lease->targetUnderlayPolicy == lease->underlayPolicy;
        case MFSmallWindowSurfaceTransferPhasePrepared:
            return MFSmallWindowSurfaceOwnerIsLive(lease->owner) &&
                lease->sourceOwner == lease->owner &&
                MFSmallWindowSurfaceOwnerIsLive(lease->targetOwner) &&
                lease->targetOwner != lease->sourceOwner &&
                lease->generation != 0;
        case MFSmallWindowSurfaceTransferPhaseTargetAcquired:
            return MFSmallWindowSurfaceOwnerIsLive(lease->owner) &&
                lease->sourceOwner == lease->owner &&
                MFSmallWindowSurfaceOwnerIsLive(lease->targetOwner) &&
                lease->targetOwner != lease->sourceOwner &&
                lease->generation != 0;
        case MFSmallWindowSurfaceTransferPhaseSourceReleased:
            return lease->owner == MFSmallWindowSurfaceOwnerNone &&
                MFSmallWindowSurfaceOwnerIsLive(lease->targetOwner) &&
                lease->targetOwner != lease->sourceOwner &&
                lease->generation != 0;
    }
    return false;
}

bool MFSmallWindowSurfaceLeaseAcquireTarget(
    MFSmallWindowSurfaceLease *lease,
    uint64_t generation
) {
    if (!MFSmallWindowSurfaceLeaseIsValid(lease) ||
        lease->transferPhase != MFSmallWindowSurfaceTransferPhasePrepared ||
        generation != lease->generation) {
        return false;
    }
    lease->transferPhase = MFSmallWindowSurfaceTransferPhaseTargetAcquired;
    return MFSmallWindowSurfaceLeaseIsValid(lease);
}

bool MFSmallWindowSurfaceLeaseHasLiveOwner(
    const MFSmallWindowSurfaceLease *lease
) {
    return MFSmallWindowSurfaceLeaseIsValid(lease) &&
        MFSmallWindowSurfaceOwnerIsLive(lease->owner);
}

bool MFSmallWindowSurfaceLeaseCanStageTarget(
    const MFSmallWindowSurfaceLease *lease,
    MFSmallWindowSurfaceOwner expectedTargetOwner
) {
    return MFSmallWindowSurfaceLeaseIsValid(lease) &&
        MFSmallWindowSurfaceOwnerIsLive(expectedTargetOwner) &&
        lease->targetOwner == expectedTargetOwner &&
        (lease->transferPhase == MFSmallWindowSurfaceTransferPhasePrepared ||
         lease->transferPhase ==
            MFSmallWindowSurfaceTransferPhaseSourceReleased);
}

MFSmallWindowSurfaceCommitDisposition
MFSmallWindowSurfaceLeaseCommitDisposition(
    const MFSmallWindowSurfaceLease *lease,
    MFSmallWindowSurfaceOwner expectedTargetOwner,
    bool allowsMakeBeforeBreakWait
) {
    if (!MFSmallWindowSurfaceLeaseIsValid(lease) ||
        !MFSmallWindowSurfaceOwnerIsLive(expectedTargetOwner) ||
        lease->targetOwner != expectedTargetOwner) {
        return MFSmallWindowSurfaceCommitDispositionReject;
    }
    if (lease->transferPhase ==
            MFSmallWindowSurfaceTransferPhaseSourceReleased) {
        return MFSmallWindowSurfaceCommitDispositionCommit;
    }
    if (allowsMakeBeforeBreakWait &&
        lease->transferPhase ==
            MFSmallWindowSurfaceTransferPhaseTargetAcquired) {
        return
            MFSmallWindowSurfaceCommitDispositionWaitForSourceRelease;
    }
    return MFSmallWindowSurfaceCommitDispositionReject;
}

bool MFSmallWindowSurfaceLeaseBeginTransfer(
    MFSmallWindowSurfaceLease *lease,
    MFSmallWindowSurfaceOwner targetOwner,
    MFSmallWindowUnderlayPolicy targetUnderlayPolicy,
    uint64_t generation
) {
    if (!MFSmallWindowSurfaceLeaseIsValid(lease) ||
        lease->transferPhase != MFSmallWindowSurfaceTransferPhaseIdle ||
        !MFSmallWindowSurfaceOwnerIsLive(targetOwner) ||
        !MFSmallWindowUnderlayPolicyIsValid(targetUnderlayPolicy) ||
        targetOwner == lease->owner ||
        generation == 0 ||
        generation <= lease->generation) {
        return false;
    }

    lease->sourceOwner = lease->owner;
    lease->targetOwner = targetOwner;
    lease->targetUnderlayPolicy = targetUnderlayPolicy;
    lease->transferPhase = MFSmallWindowSurfaceOwnerIsLive(lease->owner)
        ? MFSmallWindowSurfaceTransferPhasePrepared
        : MFSmallWindowSurfaceTransferPhaseSourceReleased;
    lease->generation = generation;
    return MFSmallWindowSurfaceLeaseIsValid(lease);
}

bool MFSmallWindowSurfaceLeaseReleaseSource(
    MFSmallWindowSurfaceLease *lease,
    uint64_t generation
) {
    if (!MFSmallWindowSurfaceLeaseIsValid(lease) ||
        (lease->transferPhase != MFSmallWindowSurfaceTransferPhasePrepared &&
         lease->transferPhase !=
            MFSmallWindowSurfaceTransferPhaseTargetAcquired) ||
        generation != lease->generation) {
        return false;
    }

    lease->owner = MFSmallWindowSurfaceOwnerNone;
    lease->transferPhase = MFSmallWindowSurfaceTransferPhaseSourceReleased;
    return MFSmallWindowSurfaceLeaseIsValid(lease);
}

bool MFSmallWindowSurfaceLeaseCommitTarget(
    MFSmallWindowSurfaceLease *lease,
    uint64_t generation
) {
    if (!MFSmallWindowSurfaceLeaseIsValid(lease) ||
        lease->transferPhase != MFSmallWindowSurfaceTransferPhaseSourceReleased ||
        generation != lease->generation) {
        return false;
    }

    lease->owner = lease->targetOwner;
    lease->underlayPolicy = lease->targetUnderlayPolicy;
    MFSmallWindowSurfaceLeaseClearTransfer(lease);
    return MFSmallWindowSurfaceLeaseIsValid(lease);
}

bool MFSmallWindowSurfaceLeaseCancelTransfer(
    MFSmallWindowSurfaceLease *lease,
    uint64_t generation
) {
    if (!MFSmallWindowSurfaceLeaseIsValid(lease) ||
        lease->transferPhase == MFSmallWindowSurfaceTransferPhaseIdle ||
        generation != lease->generation) {
        return false;
    }

    if (lease->transferPhase == MFSmallWindowSurfaceTransferPhaseSourceReleased) {
        lease->owner = MFSmallWindowSurfaceOwnerNone;
    }
    MFSmallWindowSurfaceLeaseClearTransfer(lease);
    return MFSmallWindowSurfaceLeaseIsValid(lease);
}

bool MFSmallWindowSurfaceLeaseClose(
    MFSmallWindowSurfaceLease *lease,
    MFSmallWindowSurfaceOwner expectedOwner,
    uint64_t generation
) {
    if (!MFSmallWindowSurfaceLeaseIsValid(lease) ||
        lease->transferPhase != MFSmallWindowSurfaceTransferPhaseIdle ||
        !MFSmallWindowSurfaceOwnerIsLive(expectedOwner) ||
        lease->owner != expectedOwner ||
        generation == 0 ||
        generation <= lease->generation) {
        return false;
    }

    lease->owner = MFSmallWindowSurfaceOwnerNone;
    lease->generation = generation;
    return MFSmallWindowSurfaceLeaseIsValid(lease);
}
