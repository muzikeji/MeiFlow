#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_CONTROL="$MF_PROJECT_DIR/control"
MF_SERVICE="$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowService.m"
MF_OPEN="$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowService+OpenPipeline.inc"
MF_BOOTSTRAP="$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowService+BootstrapHandoff.inc"
MF_UNDERLAY="$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowService+UnderlayHandoff.inc"
MF_WORKSPACE_LAUNCH="$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowService+BootstrapWorkspaceLaunch.inc"
MF_CONTEXT="$MF_PROJECT_DIR/SmallWindow/Core/MFSmallWindowSessionContext.h"
MF_POLICY="$MF_PROJECT_DIR/SmallWindow/Core/MFSmallWindowOpenRoutePolicy.c"
MF_REGISTRY_H="$MF_PROJECT_DIR/SmallWindow/Scene/MFSceneSurfaceHandoffRegistry.h"
MF_REGISTRY_M="$MF_PROJECT_DIR/SmallWindow/Scene/MFSceneSurfaceHandoffRegistry.m"
MF_OWNER="$MF_PROJECT_DIR/SmallWindow/Scene/MFSceneOwnerHandoffController.m"
MF_FAILURE="$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowService+OpenFailure.inc"
MF_READINESS="$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowService+SurfaceReadiness.inc"

fail() {
    echo "MFBootstrapHandoff182SourceTests failed: $1" >&2
    exit 1
}

require() {
    grep -Fq -- "$2" "$1" || fail "$3"
}

reject() {
    if grep -Fq -- "$2" "$1"; then
        fail "$3"
    fi
}

grep -Fxq -- 'Version: 0.8.8-192' "$MF_CONTROL" ||
    fail "191 must retain the 182 Bootstrap handoff contract"
require "$MF_SERVICE" '#import "MFSceneSurfaceHandoffRegistry.h"' \
    "the worker must use the exact handoff registry"
require "$MF_SERVICE" \
    '#include "MFSmallWindowService+BootstrapHandoff.inc"' \
    "scheme A must remain a dedicated Service responsibility slice"

for required in \
    'MFSmallWindowOpenRouteCrossAspectBootstrapHandoff' \
    'exactBackgroundCrossAspectBootstrapEligible' \
    'return MFSmallWindowOpenRouteCrossAspectBootstrapHandoff;' \
    'cross-aspect-bootstrap-handoff'; do
    require "$MF_POLICY" "$required" \
        "the route policy must isolate cross-aspect warm evidence: $required"
done

for required in \
    'exactExistingBackgroundTask && uniqueIdentity' \
    'bootstrapUnderlayCaptured' \
    'crossAspectWorkspaceBootstrapRequired' \
    'targetOrientationConstrained' \
    'targetOrientationAspect != currentMainAspect' \
    'workspaceWarmActivationRequired' \
    'stage=selected-v182' \
    'assignmentTimeHandoff=1' \
    '[self beginBootstrapHandoffForBundleIdentifier:bundleIdentifier'; do
    require "$MF_OPEN" "$required" \
        "only an exact underlay/background cross-aspect request may enter scheme A: $required"
done

for required in \
    'activeOpenUsesBootstrapHandoff' \
    'bootstrapHandoffGeneration' \
    'bootstrapHandoffScheduleGeneration' \
    'bootstrapHandoffReservationIdentifier' \
    'bootstrapHandoffAssignmentSourceOffered' \
    'bootstrapHandoffRestoreUnderlayAfterTargetAcquired'; do
    require "$MF_CONTEXT" "$required" \
        "181 state must remain per-bundle and generation-scoped: $required"
done

for required in \
    'reserveHandoffForScene:' \
    'sourceOfferHandler:' \
    'offerAssignmentSourceForReservedScene:' \
    'cancelReservationIdentifier:'; do
    require "$MF_REGISTRY_H" "$required" \
        "the registry must expose a bounded pre-arm contract: $required"
done
for required in \
    'reservation-armed-v181' \
    'reservation-expired-v181' \
    'assignment-source-offered-v182' \
    'reservation-promoted-to-waiter-v182' \
    'assignmentActivationScheduled' \
    'reservation-published-v181' \
    'MIN(MAX(timeout, 0.5), 10.0)' \
    'reservationCount'; do
    require "$MF_REGISTRY_M" "$required" \
        "pre-arm lifecycle must be bounded and observable: $required"
done

for required in \
    'assignment-source-admission-v182' \
    'assignment-activation-authorized-v182' \
    'offerAssignmentSourceForReservedScene:' \
    'attemptActiveOwnerHandoffV162ForTransitionID:' \
    'waiterArmedBeforeActivation=1'; do
    require "$MF_OWNER" "$required" \
        "owner assignment must offer and authorize the exact native source: $required"
done

for required in \
    'bootstrap-handoff-prearmed-v182' \
    'reservationPrecedesWorkspaceActivation' \
    'bootstrap-handoff-activation-returned-v182' \
    'bootstrap-handoff-watchdog-sample-v182' \
    'bridgeBelongsToActivation' \
    'exactIdentity' \
    'workspacePrimary' \
    'mainDisplayAspectMatches' \
    'bootstrap-handoff-assignment-source-ready-v182' \
    'waitedForMainDisplayReady' \
    'waitedForBridgeReady' \
    'MFSmallWindowSurfaceOwnerWorkspaceFull' \
    'MFSmallWindowSurfaceOwnerMeiFlowFloating' \
    'self.context.activeOpenUsesSceneSurfaceHandoff = YES' \
    'exactSceneOnly:YES' \
    'bootstrap-handoff-assignment-source-timeout-v182' \
    'fullScreenCoverUsed' \
    'largeStartupPlaceholderUsed' \
    'genericDirectPresenterAllowed'; do
    require "$MF_BOOTSTRAP" "$required" \
        "scheme A must expose the assignment-time bootstrap timeline: $required"
done
require "$MF_WORKSPACE_LAUNCH" 'MFOpenApplicationWithSystemWorkspace(' \
    "warm Bootstrap must issue Workspace only through the shared cancellable gate"
require "$MF_BOOTSTRAP" 'issueBootstrapWorkspaceOpenForBundleIdentifier:' \
    "warm Bootstrap must enter the shared cancellable issuance slice"

for required in \
    'bootstrap-handoff-target-acquired-v182' \
    'underlayRestoreAfterTargetAcquired' \
    'beginBootstrapUnderlayRestorationForBundleIdentifier:' \
    'startup-representation-skipped-for-bootstrap-handoff-v182'; do
    require "$MF_OPEN" "$required" \
        "the expected underlay must be restored only after target acquisition: $required"
done
require "$MF_UNDERLAY" 'bootstrap-underlay-restore-requested-v186' \
    "186 must restore Home or the exact App through the shared underlay slice"

require "$MF_FAILURE" 'restoreBootstrapHandoffUnderlay' \
    "a post-activation failure must restore the expected underlay rather than target fullscreen"
require "$MF_READINESS" \
    'bootstrap-handoff-floating-committed-v182' \
    "a successful handoff must have an explicit final marker"

reject "$MF_BOOTSTRAP" 'CGAffineTransformMakeRotation' \
    "scheme A must not rotate an old client Surface"
reject "$MF_BOOTSTRAP" 'setInterfaceOrientation:' \
    "scheme A must not mutate App orientation"
reject "$MF_BOOTSTRAP" 'requestGeometryUpdate' \
    "scheme A must not use public client geometry requests"
reject "$MF_BOOTSTRAP" 'snapshotViewAfterScreenUpdates:' \
    "scheme A must not simulate Home with a fullscreen snapshot"
reject "$MF_BOOTSTRAP" 'showStartupPlaceholderForBundleIdentifier:' \
    "bootstrap handoff must not display the rejected large launch placeholder"
reject "$MF_BOOTSTRAP" 'warm-handoff-evidence-source-ready-v181' \
    "the old Main Display/Bridge ready path must not remain as a fallback"

echo "MFBootstrapHandoff182SourceTests passed"
