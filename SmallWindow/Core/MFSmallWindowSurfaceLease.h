#ifndef MF_SMALL_WINDOW_SURFACE_LEASE_H
#define MF_SMALL_WINDOW_SURFACE_LEASE_H

#include <stdbool.h>
#include <stdint.h>

typedef enum {
    MFSmallWindowSurfaceLeaseStateWaiting = 0,
    MFSmallWindowSurfaceLeaseStateLive,
    MFSmallWindowSurfaceLeaseStateFrozen,
    MFSmallWindowSurfaceLeaseStateRebinding,
    MFSmallWindowSurfaceLeaseStateClosed
} MFSmallWindowSurfaceLeaseState;

bool MFSmallWindowSurfaceLeaseCanTransition(
    MFSmallWindowSurfaceLeaseState fromState,
    MFSmallWindowSurfaceLeaseState toState
);

/*
 * owner is the currently authoritative route. During TargetAcquired the
 * target presenter and execution lease are live before the source route is
 * released; targetOwner becomes authoritative only after commit.
 */
typedef enum {
    MFSmallWindowSurfaceOwnerNone = 0,
    MFSmallWindowSurfaceOwnerMeiFlowFloating,
    MFSmallWindowSurfaceOwnerWorkspaceFull
} MFSmallWindowSurfaceOwner;

/*
 * Underlay is a presentation decision, not a surface owner. Keeping it
 * separate prevents a Home transition from being mistaken for owner release.
 */
typedef enum {
    MFSmallWindowUnderlayPolicyPreserveCurrentApp = 0,
    MFSmallWindowUnderlayPolicyHome
} MFSmallWindowUnderlayPolicy;

typedef enum {
    MFSmallWindowSurfaceTransferPhaseIdle = 0,
    MFSmallWindowSurfaceTransferPhasePrepared,
    // The new owner and execution lease are live while the source remains
    // authoritative. This is the make-before-break overlap boundary.
    MFSmallWindowSurfaceTransferPhaseTargetAcquired,
    MFSmallWindowSurfaceTransferPhaseSourceReleased
} MFSmallWindowSurfaceTransferPhase;

typedef struct {
    MFSmallWindowSurfaceOwner owner;
    MFSmallWindowSurfaceOwner sourceOwner;
    MFSmallWindowSurfaceOwner targetOwner;
    MFSmallWindowUnderlayPolicy underlayPolicy;
    MFSmallWindowUnderlayPolicy targetUnderlayPolicy;
    MFSmallWindowSurfaceTransferPhase transferPhase;
    uint64_t generation;
} MFSmallWindowSurfaceLease;

typedef enum {
    MFSmallWindowSurfaceCommitDispositionReject = 0,
    MFSmallWindowSurfaceCommitDispositionWaitForSourceRelease,
    MFSmallWindowSurfaceCommitDispositionCommit
} MFSmallWindowSurfaceCommitDisposition;

MFSmallWindowSurfaceLease MFSmallWindowSurfaceLeaseMake(
    MFSmallWindowSurfaceOwner owner,
    MFSmallWindowUnderlayPolicy underlayPolicy
);

bool MFSmallWindowSurfaceLeaseIsValid(
    const MFSmallWindowSurfaceLease *lease
);

bool MFSmallWindowSurfaceLeaseHasLiveOwner(
    const MFSmallWindowSurfaceLease *lease
);

/*
 * A target presenter may be staged while a live source is still prepared, or
 * after the source is already absent/released. TargetAcquired is deliberately
 * excluded because that phase already represents a staged target.
 */
bool MFSmallWindowSurfaceLeaseCanStageTarget(
    const MFSmallWindowSurfaceLease *lease,
    MFSmallWindowSurfaceOwner expectedTargetOwner
);

MFSmallWindowSurfaceCommitDisposition
MFSmallWindowSurfaceLeaseCommitDisposition(
    const MFSmallWindowSurfaceLease *lease,
    MFSmallWindowSurfaceOwner expectedTargetOwner,
    bool allowsMakeBeforeBreakWait
);

/*
 * Begin keeps the current owner live. A lease with no owner skips directly to
 * SourceReleased so a cold task can acquire its first owner without a fake
 * release event.
 */
bool MFSmallWindowSurfaceLeaseBeginTransfer(
    MFSmallWindowSurfaceLease *lease,
    MFSmallWindowSurfaceOwner targetOwner,
    MFSmallWindowUnderlayPolicy targetUnderlayPolicy,
    uint64_t generation
);

/* Records the verified target owner/execution overlap without releasing source. */
bool MFSmallWindowSurfaceLeaseAcquireTarget(
    MFSmallWindowSurfaceLease *lease,
    uint64_t generation
);

/* The target cannot be committed until this boundary has cleared owner. */
bool MFSmallWindowSurfaceLeaseReleaseSource(
    MFSmallWindowSurfaceLease *lease,
    uint64_t generation
);

bool MFSmallWindowSurfaceLeaseCommitTarget(
    MFSmallWindowSurfaceLease *lease,
    uint64_t generation
);

/*
 * Cancelling before release preserves the source. Cancelling after release
 * fails closed with no live owner; it never resurrects an unobserved surface.
 */
bool MFSmallWindowSurfaceLeaseCancelTransfer(
    MFSmallWindowSurfaceLease *lease,
    uint64_t generation
);

/* Close a stable owner without preparing another one. */
bool MFSmallWindowSurfaceLeaseClose(
    MFSmallWindowSurfaceLease *lease,
    MFSmallWindowSurfaceOwner expectedOwner,
    uint64_t generation
);

#endif
