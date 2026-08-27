#include <assert.h>
#include <string.h>

#include "../SmallWindow/Core/MFSmallWindowOpenRoutePolicy.h"

static MFSmallWindowOpenRouteInputs MFValidInputs(void) {
    return (MFSmallWindowOpenRouteInputs){
        .requestValid = true,
        .ownerResolutionAuthoritative = true,
        .targetIsCurrentWorkspaceOwner = false,
        .exactSceneIdentityAvailable = false,
        .exactOwnerHandoffCapabilityAvailable = false,
        .interactiveUnderlayRequired = true
    };
}

int main(void) {
    MFSmallWindowOpenRouteInputs inputs = MFValidInputs();
    assert(MFSmallWindowResolveOpenRoute(inputs) ==
           MFSmallWindowOpenRouteDirectSystemScene);

    // Home -> cold App and another App -> target App must not make the target
    // a temporary full-screen input owner.
    inputs.exactSceneIdentityAvailable = true;
    inputs.exactOwnerHandoffCapabilityAvailable = true;
    assert(MFSmallWindowResolveOpenRoute(inputs) ==
           MFSmallWindowOpenRouteDirectSystemScene);

    // Only an exact Scene that is already the current Workspace owner may use
    // the owner-handoff backend.
    inputs.interactiveUnderlayRequired = false;
    inputs.targetIsCurrentWorkspaceOwner = true;
    assert(MFSmallWindowResolveOpenRoute(inputs) ==
           MFSmallWindowOpenRouteExactOwnerHandoff);

    inputs.exactOwnerHandoffCapabilityAvailable = false;
    assert(MFSmallWindowResolveOpenRoute(inputs) ==
           MFSmallWindowOpenRouteDirectSystemScene);

    // A current WorkspaceFull owner cannot use the direct provider until its
    // source owner has been authoritatively released.
    assert(!MFSmallWindowOpenRouteCanStageTargetBeforeSourceRelease(
        MFSmallWindowOpenRouteDirectSystemScene, true));
    assert(MFSmallWindowOpenRouteCanStageTargetBeforeSourceRelease(
        MFSmallWindowOpenRouteDirectSystemScene, false));
    assert(MFSmallWindowOpenRouteCanStageTargetBeforeSourceRelease(
        MFSmallWindowOpenRouteExactOwnerHandoff, true));
    assert(!MFSmallWindowOpenRouteCanStageTargetBeforeSourceRelease(
        MFSmallWindowOpenRouteExactOwnerHandoff, false));
    assert(!MFSmallWindowOpenRouteCanStageTargetBeforeSourceRelease(
        MFSmallWindowOpenRouteRejected, false));

    inputs = MFValidInputs();
    inputs.requestValid = false;
    assert(MFSmallWindowResolveOpenRoute(inputs) ==
           MFSmallWindowOpenRouteRejected);

    inputs = MFValidInputs();
    inputs.ownerResolutionAuthoritative = false;
    assert(MFSmallWindowResolveOpenRoute(inputs) ==
           MFSmallWindowOpenRouteRejected);

    assert(strcmp(MFSmallWindowOpenRouteName(
        MFSmallWindowOpenRouteDirectSystemScene),
        "direct-system-scene") == 0);
    assert(strcmp(MFSmallWindowOpenRouteName(
        MFSmallWindowOpenRouteExactOwnerHandoff),
        "exact-owner-handoff") == 0);
    return 0;
}
