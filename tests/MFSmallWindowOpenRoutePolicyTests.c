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
        .interactiveUnderlayRequired = true,
        .exactBackgroundCrossAspectBootstrapEligible = false,
        .authoritativeColdCrossAspectBootstrapEligible = false,
        .crossAspectWorkspaceBootstrapRequired = false
    };
}

int main(void) {
    MFSmallWindowOpenRouteInputs inputs = MFValidInputs();
    assert(MFSmallWindowResolveOpenRoute(inputs) ==
           MFSmallWindowOpenRouteDirectSystemScene);

    // 181 isolates only exact background cross-aspect requests. Same-aspect
    // background requests remain on DirectSystemScene.
    inputs.exactBackgroundCrossAspectBootstrapEligible = true;
    assert(MFSmallWindowResolveOpenRoute(inputs) ==
           MFSmallWindowOpenRouteCrossAspectBootstrapHandoff);
    assert(!MFSmallWindowOpenRouteCanStageTargetBeforeSourceRelease(
        MFSmallWindowOpenRouteCrossAspectBootstrapHandoff, false));
    inputs.exactBackgroundCrossAspectBootstrapEligible = false;

    // An already-existing exact Scene with its native resume contract must
    // stage directly, without deliberately acquiring the target workspace.
    inputs.exactBackgroundCrossAspectBootstrapEligible = true;
    inputs.exactSceneIdentityAvailable = true;
    inputs.directExistingSceneContractAvailable = true;
    MFSmallWindowOpenRoute directExisting = MFSmallWindowResolveOpenRoute(inputs);
    assert(strcmp(MFSmallWindowOpenRouteName(directExisting),
                  "direct-existing-scene") == 0);
    assert(MFSmallWindowOpenRouteCanStageTargetBeforeSourceRelease(directExisting, false));
    assert(!MFSmallWindowOpenRouteCanStageTargetBeforeSourceRelease(directExisting, true));
    assert(MFSmallWindowOpenRouteShouldAbortForTargetWorkspaceReacquisition(directExisting, false));
    inputs.exactSceneIdentityAvailable = false;
    assert(MFSmallWindowResolveOpenRoute(inputs) == MFSmallWindowOpenRouteRejected);
    inputs.directExistingSceneContractAvailable = false;
    inputs.exactBackgroundCrossAspectBootstrapEligible = false;

    // A cross-aspect request with an authoritative zero-Scene result uses the
    // normal Workspace cold launch, but cannot stage a Direct target.
    inputs.authoritativeColdCrossAspectBootstrapEligible = true;
    assert(MFSmallWindowResolveOpenRoute(inputs) ==
           MFSmallWindowOpenRouteCrossAspectColdBootstrapHandoff);
    assert(!MFSmallWindowOpenRouteCanStageTargetBeforeSourceRelease(
        MFSmallWindowOpenRouteCrossAspectColdBootstrapHandoff, false));
    assert(!MFSmallWindowOpenRouteCanStageTargetBeforeSourceRelease(
        MFSmallWindowOpenRouteCrossAspectColdBootstrapHandoff, true));
    assert(!MFSmallWindowOpenRouteShouldAbortForTargetWorkspaceReacquisition(
        MFSmallWindowOpenRouteCrossAspectColdBootstrapHandoff, false));
    assert(MFSmallWindowOpenRouteShouldAbortForTargetWorkspaceReacquisition(
        MFSmallWindowOpenRouteCrossAspectColdBootstrapHandoff, true));
    inputs.authoritativeColdCrossAspectBootstrapEligible = false;

    inputs.authoritativeColdCrossAspectBootstrapEligible = true;
    inputs.directColdSceneContractAvailable = true;
    MFSmallWindowOpenRoute directCold = MFSmallWindowResolveOpenRoute(inputs);
    assert(strcmp(MFSmallWindowOpenRouteName(directCold), "direct-cold-scene") == 0);
    assert(MFSmallWindowOpenRouteCanStageTargetBeforeSourceRelease(directCold, false));
    assert(!MFSmallWindowOpenRouteCanStageTargetBeforeSourceRelease(directCold, true));
    assert(MFSmallWindowOpenRouteShouldAbortForTargetWorkspaceReacquisition(directCold, false));
    inputs.exactSceneIdentityAvailable = true;
    assert(MFSmallWindowResolveOpenRoute(inputs) == MFSmallWindowOpenRouteRejected);
    inputs.exactSceneIdentityAvailable = false;
    inputs.authoritativeColdCrossAspectBootstrapEligible = false;
    inputs.directColdSceneContractAvailable = false;

    // Native capability is independent of cross-aspect bootstrap eligibility.
    inputs = MFValidInputs();
    inputs.directColdSceneContractAvailable = true;
    assert(MFSmallWindowResolveOpenRoute(inputs) == MFSmallWindowOpenRouteDirectColdScene);
    inputs.directColdSceneContractAvailable = false;
    inputs.directExistingSceneContractAvailable = true;
    inputs.exactSceneIdentityAvailable = true;
    assert(MFSmallWindowResolveOpenRoute(inputs) == MFSmallWindowOpenRouteDirectExistingScene);
    inputs = MFValidInputs();

    // In production the requirement and one admitted Bootstrap fact are true
    // together. Admission must win before the no-Direct rejection guard.
    inputs.crossAspectWorkspaceBootstrapRequired = true;
    inputs.exactBackgroundCrossAspectBootstrapEligible = true;
    assert(MFSmallWindowResolveOpenRoute(inputs) ==
           MFSmallWindowOpenRouteCrossAspectBootstrapHandoff);
    inputs.exactBackgroundCrossAspectBootstrapEligible = false;
    inputs.authoritativeColdCrossAspectBootstrapEligible = true;
    assert(MFSmallWindowResolveOpenRoute(inputs) ==
           MFSmallWindowOpenRouteCrossAspectColdBootstrapHandoff);
    inputs.authoritativeColdCrossAspectBootstrapEligible = false;

    // A constrained cross-aspect App underlay must never fall through to the
    // Direct backend that produced the 185 black Shell.
    inputs.crossAspectWorkspaceBootstrapRequired = true;
    assert(MFSmallWindowResolveOpenRoute(inputs) ==
           MFSmallWindowOpenRouteRejected);
    inputs.crossAspectWorkspaceBootstrapRequired = false;

    // Same-aspect interactive underlays continue to use Direct.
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

    // Cross-aspect bootstrap deliberately makes the exact target the system
    // Workspace owner long enough to obtain its native landscape Presenter.
    // That expected observation must not be treated as an external takeover.
    assert(!MFSmallWindowOpenRouteShouldAbortForTargetWorkspaceReacquisition(
        MFSmallWindowOpenRouteCrossAspectBootstrapHandoff, false));
    // Once Home and the exact source release have been authoritatively
    // observed, a second target Workspace acquisition is no longer bootstrap.
    assert(MFSmallWindowOpenRouteShouldAbortForTargetWorkspaceReacquisition(
        MFSmallWindowOpenRouteCrossAspectBootstrapHandoff, true));
    assert(MFSmallWindowOpenRouteShouldAbortForTargetWorkspaceReacquisition(
        MFSmallWindowOpenRouteDirectSystemScene, false));
    assert(!MFSmallWindowOpenRouteShouldAbortForTargetWorkspaceReacquisition(
        MFSmallWindowOpenRouteExactOwnerHandoff, false));
    assert(!MFSmallWindowOpenRouteShouldAbortForTargetWorkspaceReacquisition(
        MFSmallWindowOpenRouteRejected, true));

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
        MFSmallWindowOpenRouteCrossAspectBootstrapHandoff),
        "cross-aspect-bootstrap-handoff") == 0);
    assert(strcmp(MFSmallWindowOpenRouteName(
        MFSmallWindowOpenRouteCrossAspectColdBootstrapHandoff),
        "cross-aspect-cold-bootstrap-handoff") == 0);
    assert(strcmp(MFSmallWindowOpenRouteName(
        MFSmallWindowOpenRouteExactOwnerHandoff),
        "exact-owner-handoff") == 0);
    /* A newly visible live preview still overlaps the source owner. A route
     * update for that source is not evidence of a NEW fullscreen takeover. */
    assert(!MFSmallWindowOpenRouteShouldAbortForTargetWorkspaceReacquisition(MFSmallWindowOpenRouteExactOwnerHandoff, false));
    assert(MFSmallWindowOpenRouteShouldAbortForTargetWorkspaceReacquisition(MFSmallWindowOpenRouteExactOwnerHandoff, true));
    return 0;
}
