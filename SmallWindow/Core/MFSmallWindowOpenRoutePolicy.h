#ifndef MF_SMALL_WINDOW_OPEN_ROUTE_POLICY_H
#define MF_SMALL_WINDOW_OPEN_ROUTE_POLICY_H

#include <stdbool.h>

typedef enum {
    MFSmallWindowOpenRouteRejected = 0,
    // Obtain or reuse a system-owned Scene without making the target App the
    // main Workspace owner. This is the only route that can preserve genuine
    // interaction with Home or another visible underlay App during startup.
    MFSmallWindowOpenRouteDirectSystemScene,
    // An exact background Scene whose declared aspect differs from the current
    // Home canvas is resumed by the normal system Workspace. A pre-armed
    // consumer acquires the first verified native source Presenter and returns
    // Home immediately after the floating target owner is live.
    MFSmallWindowOpenRouteCrossAspectBootstrapHandoff,
    // No target Scene/Handle exists. A bundle-level consumer is armed before
    // the normal Workspace cold launch, then frozen to the first authoritative
    // exact Scene identity before the existing handoff pipeline may activate.
    MFSmallWindowOpenRouteCrossAspectColdBootstrapHandoff,
    // Transfer an already-frontmost exact Scene to the floating owner. This
    // route is capability-gated and never serves as a generic cold-launch
    // fallback.
    MFSmallWindowOpenRouteExactOwnerHandoff,
    // Preserve an existing Scene's native settings and resume it without
    // submitting any application activation to the main Workspace.
    MFSmallWindowOpenRouteDirectExistingScene,
    MFSmallWindowOpenRouteDirectColdScene
} MFSmallWindowOpenRoute;

typedef struct {
    bool requestValid;
    bool ownerResolutionAuthoritative;
    bool targetIsCurrentWorkspaceOwner;
    bool exactSceneIdentityAvailable;
    bool exactOwnerHandoffCapabilityAvailable;
    bool interactiveUnderlayRequired;
    bool exactBackgroundCrossAspectBootstrapEligible;
    bool authoritativeColdCrossAspectBootstrapEligible;
    bool crossAspectWorkspaceBootstrapRequired;
    bool directExistingSceneContractAvailable;
    bool directColdSceneContractAvailable;
} MFSmallWindowOpenRouteInputs;

MFSmallWindowOpenRoute MFSmallWindowResolveOpenRoute(
    MFSmallWindowOpenRouteInputs inputs
);

/*
 * Handoff routes make the target owner live before source release. The
 * cross-aspect bootstrap route does not stage through this helper because its
 * source owner appears asynchronously after route selection. DirectSystemScene
 * may stage immediately only when there is no live source owner.
 */
bool MFSmallWindowOpenRouteCanStageTargetBeforeSourceRelease(
    MFSmallWindowOpenRoute route,
    bool sourceOwnerLive
);

// Direct/owner-handoff routes treat an unexpected target Workspace owner as a
// competing presentation. Cross-aspect bootstrap deliberately makes the
// target the Workspace owner while acquiring its native Presenter, so the
// same observation is part of that route's contract rather than an abort.
bool MFSmallWindowOpenRouteShouldAbortForTargetWorkspaceReacquisition(
    MFSmallWindowOpenRoute route,
    bool sourceOwnerReleased
);

const char *MFSmallWindowOpenRouteName(MFSmallWindowOpenRoute route);

#endif
