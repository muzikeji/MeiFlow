#include "MFSmallWindowOpenRoutePolicy.h"

MFSmallWindowOpenRoute MFSmallWindowResolveOpenRoute(
    MFSmallWindowOpenRouteInputs inputs
) {
    if (!inputs.requestValid || !inputs.ownerResolutionAuthoritative) {
        return MFSmallWindowOpenRouteRejected;
    }

    // A full-screen Workspace activation changes the real input owner. A
    // screenshot or transparent cover can preserve pixels, but it cannot keep
    // Home or another App genuinely interactive. Therefore every request that
    // promises an interactive underlay must use direct system Scene
    // acquisition.
    if (inputs.interactiveUnderlayRequired) {
        return MFSmallWindowOpenRouteDirectSystemScene;
    }

    if (inputs.targetIsCurrentWorkspaceOwner &&
        inputs.exactSceneIdentityAvailable &&
        inputs.exactOwnerHandoffCapabilityAvailable) {
        return MFSmallWindowOpenRouteExactOwnerHandoff;
    }

    // Direct acquisition is also the bounded fallback for an authoritative
    // owner state that cannot satisfy the exact handoff capability. It still
    // obtains a real system Scene; it is not a screenshot/synthetic Surface.
    return MFSmallWindowOpenRouteDirectSystemScene;
}

bool MFSmallWindowOpenRouteCanStageTargetBeforeSourceRelease(
    MFSmallWindowOpenRoute route,
    bool sourceOwnerLive
) {
    switch (route) {
        case MFSmallWindowOpenRouteDirectSystemScene:
            return !sourceOwnerLive;
        case MFSmallWindowOpenRouteExactOwnerHandoff:
            return sourceOwnerLive;
        case MFSmallWindowOpenRouteRejected:
            return false;
    }
    return false;
}

const char *MFSmallWindowOpenRouteName(MFSmallWindowOpenRoute route) {
    switch (route) {
        case MFSmallWindowOpenRouteDirectSystemScene:
            return "direct-system-scene";
        case MFSmallWindowOpenRouteExactOwnerHandoff:
            return "exact-owner-handoff";
        case MFSmallWindowOpenRouteRejected:
            return "rejected";
    }
    return "rejected";
}
