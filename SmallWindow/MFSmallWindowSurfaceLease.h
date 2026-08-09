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
 * A task has exactly one live surface owner. targetOwner is only a transfer
 * intent; it never becomes live until the source owner has been released.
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
