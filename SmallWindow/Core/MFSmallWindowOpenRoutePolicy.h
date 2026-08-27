#ifndef MF_SMALL_WINDOW_OPEN_ROUTE_POLICY_H
#define MF_SMALL_WINDOW_OPEN_ROUTE_POLICY_H

#include <stdbool.h>

typedef enum {
    MFSmallWindowOpenRouteRejected = 0,
    // Obtain or reuse a system-owned Scene without making the target App the
    // main Workspace owner. This is the only route that can preserve genuine
    // interaction with Home or another visible underlay App during startup.
    MFSmallWindowOpenRouteDirectSystemScene,
    // Transfer an already-frontmost exact Scene to the floating owner. This
    // route is capability-gated and never serves as a generic cold-launch
    // fallback.
    MFSmallWindowOpenRouteExactOwnerHandoff
} MFSmallWindowOpenRoute;

typedef struct {
    bool requestValid;
    bool ownerResolutionAuthoritative;
    bool targetIsCurrentWorkspaceOwner;
    bool exactSceneIdentityAvailable;
    bool exactOwnerHandoffCapabilityAvailable;
    bool interactiveUnderlayRequired;
} MFSmallWindowOpenRouteInputs;

MFSmallWindowOpenRoute MFSmallWindowResolveOpenRoute(
    MFSmallWindowOpenRouteInputs inputs
);

/*
 * ExactOwnerHandoff is the only make-before-break route. DirectSystemScene may
 * stage immediately only when there is no live source owner; an existing
 * WorkspaceFull source must be released before the direct presenter is built.
 */
bool MFSmallWindowOpenRouteCanStageTargetBeforeSourceRelease(
    MFSmallWindowOpenRoute route,
    bool sourceOwnerLive
);

const char *MFSmallWindowOpenRouteName(MFSmallWindowOpenRoute route);

#endif
