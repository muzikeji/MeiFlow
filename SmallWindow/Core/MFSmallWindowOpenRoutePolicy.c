#include "MFSmallWindowOpenRoutePolicy.h"

MFSmallWindowOpenRoute MFSmallWindowResolveOpenRoute(
    MFSmallWindowOpenRouteInputs inputs
) {
    if (!inputs.requestValid || !inputs.ownerResolutionAuthoritative) {
        return MFSmallWindowOpenRouteRejected;
    }

    // Native capability includes exact retained background Scenes. A retained
    // Scene without this capability does not gain a Workspace bootstrap path.
    if (inputs.directExistingSceneContractAvailable) {
        return inputs.exactSceneIdentityAvailable &&
            inputs.interactiveUnderlayRequired && !inputs.targetIsCurrentWorkspaceOwner
            ? MFSmallWindowOpenRouteDirectExistingScene : MFSmallWindowOpenRouteRejected;
    }
    if (inputs.directColdSceneContractAvailable) {
        return !inputs.exactSceneIdentityAvailable && inputs.interactiveUnderlayRequired &&
            !inputs.targetIsCurrentWorkspaceOwner ? MFSmallWindowOpenRouteDirectColdScene : MFSmallWindowOpenRouteRejected;
    }
    if (inputs.exactBackgroundCrossAspectBootstrapEligible) return MFSmallWindowOpenRouteCrossAspectBootstrapHandoff;
    if (inputs.authoritativeColdCrossAspectBootstrapEligible) return MFSmallWindowOpenRouteCrossAspectColdBootstrapHandoff;

    if (inputs.crossAspectWorkspaceBootstrapRequired) {
        return MFSmallWindowOpenRouteRejected;
    }

    // Same-aspect requests preserve the real underlay with direct Scene
    // acquisition. A mandatory cross-aspect request has already selected a
    // Bootstrap backend or failed closed above; Direct is never its fallback.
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
        case MFSmallWindowOpenRouteDirectExistingScene:
        case MFSmallWindowOpenRouteDirectColdScene:
            return !sourceOwnerLive;
        case MFSmallWindowOpenRouteCrossAspectBootstrapHandoff:
        case MFSmallWindowOpenRouteCrossAspectColdBootstrapHandoff:
            return false;
        case MFSmallWindowOpenRouteExactOwnerHandoff:
            return sourceOwnerLive;
        case MFSmallWindowOpenRouteRejected:
            return false;
    }
    return false;
}

bool MFSmallWindowOpenRouteShouldAbortForTargetWorkspaceReacquisition(
    MFSmallWindowOpenRoute route,
    bool sourceOwnerReleased
) {
    switch (route) {
        case MFSmallWindowOpenRouteDirectSystemScene:
        case MFSmallWindowOpenRouteDirectExistingScene:
        case MFSmallWindowOpenRouteDirectColdScene:
            return true;
        case MFSmallWindowOpenRouteExactOwnerHandoff:
        case MFSmallWindowOpenRouteCrossAspectBootstrapHandoff:
        case MFSmallWindowOpenRouteCrossAspectColdBootstrapHandoff:
            return sourceOwnerReleased;
        case MFSmallWindowOpenRouteRejected:
            return false;
    }
    return false;
}

const char *MFSmallWindowOpenRouteName(MFSmallWindowOpenRoute route) {
    switch (route) {
        case MFSmallWindowOpenRouteDirectSystemScene:
            return "direct-system-scene";
        case MFSmallWindowOpenRouteDirectExistingScene:
            return "direct-existing-scene";
        case MFSmallWindowOpenRouteDirectColdScene:
            return "direct-cold-scene";
        case MFSmallWindowOpenRouteCrossAspectBootstrapHandoff:
            return "cross-aspect-bootstrap-handoff";
        case MFSmallWindowOpenRouteCrossAspectColdBootstrapHandoff:
            return "cross-aspect-cold-bootstrap-handoff";
        case MFSmallWindowOpenRouteExactOwnerHandoff:
            return "exact-owner-handoff";
        case MFSmallWindowOpenRouteRejected:
            return "rejected";
    }
    return "rejected";
}
