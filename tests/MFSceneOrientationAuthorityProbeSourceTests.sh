#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_PROBE="$MF_PROJECT_DIR/SmallWindow/Scene/MFSceneOrientationAuthorityProbe.m"
MF_PROBE_HEADER="$MF_PROJECT_DIR/SmallWindow/Scene/MFSceneOrientationAuthorityProbe.h"
MF_WORKSPACE_OBSERVER="$MF_PROJECT_DIR/SmallWindow/Scene/MFWorkspaceRouteObserver.m"
MF_SERVICE="$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowService.m"
MF_LIFECYCLE="$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowService+Lifecycle.inc"
MF_ENVIRONMENT="$MF_PROJECT_DIR/SmallWindow/System/MFSmallWindowOverlayState.m"
MF_POLICY="$MF_PROJECT_DIR/SmallWindow/Scene/MFSceneOrientationEvidencePolicy.c"
MF_MAKEFILE="$MF_PROJECT_DIR/Makefile"

fail() {
    echo "MFSceneOrientationAuthorityProbeSourceTests failed: $1" >&2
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

require "$MF_MAKEFILE" \
    'SmallWindow/Scene/MFSceneOrientationAuthorityProbe.m' \
    "173 orientation authority probe must be linked"
require "$MF_MAKEFILE" \
    'SmallWindow/Scene/MFSceneOrientationEvidencePolicy.c' \
    "173 rendezvous policy must be linked"
require "$MF_WORKSPACE_OBSERVER" \
    'MFSceneOrientationAuthorityProbe sharedProbe' \
    "native Workspace routes must feed the bounded 173 probe"
require "$MF_PROBE_HEADER" \
    'SpringBoard-only, bounded evidence' \
    "the probe responsibility must remain explicit"
require "$MF_SERVICE" 'MFSceneOrientationAuthorityProbe.h' \
    "SmallWindow service must see the explicit evidence-only probe"
require "$MF_LIFECYCLE" '[orientationAuthorityProbe start];' \
    "the exact MainTransition observer must be installed"
require "$MF_LIFECYCLE" 'observeFrontDisplay:frontDisplay' \
    "the real icon-launch front display must feed the rendezvous"
require "$MF_PROBE" 'MFSystemMainTransitionPrepareDidObserveNotification' \
    "173 must reuse the exact existing MainTransition Prepare authority"
require "$MF_ENVIRONMENT" '@"fromInterfaceOrientation"' \
    "173 must preserve the exact transition source orientation"
require "$MF_ENVIRONMENT" '@"targetInterfaceOrientation"' \
    "173 must preserve the exact transition target orientation"
require "$MF_PROBE" 'transitionFromPortrait' \
    "173 must admit the system event's portrait source without resolver races"
require "$MF_POLICY" 'MFSceneOrientationEvidenceRendezvousAllowed' \
    "Prepare/front-display rendezvous must remain a pure value policy"

for required in \
    'orientation-main-transition-prepare-v173' \
    'orientation-rendezvous-admitted-v173' \
    'orientation-rendezvous-rejected-v173' \
    'orientation-route-observed-v173' \
    'orientation-class-contract-v173' \
    'orientation-sample-plan-v173' \
    'orientation-sample-core-v173' \
    'orientation-sample-presentation-v173' \
    'orientation-sample-client-v173' \
    'orientation-sample-cancelled-v173' \
    'orientation-sample-plan-complete-v173' \
    '@"front-display-rendezvous"' \
    '@"workspace-route"' \
    'scheduledSampleCount' \
    'cancelledSampleCount' \
    'generationScheduledSampleCount' \
    'generationCancelledSampleCount' \
    'MFSceneOrientationProbeMaximumRejectedLogs' \
    'MFSmallWindowInstalledOrientationPolicy' \
    'MFResolveUniqueApplicationSceneIdentity' \
    'MFApplicationSceneLifecycleSnapshot' \
    'MFSceneStateBridge latestForegroundState' \
    '@"setterInvoked": @NO' \
    '@"sceneMutationInvoked": @NO' \
    '@"layoutMutationInvoked": @NO' \
    '@"presentationMutationInvoked": @NO' \
    '@"businessMutation": @NO'; do
    require "$MF_PROBE" "$required" \
        "173 probe must preserve its compact read-only evidence contract: $required"
done

reject "$MF_PROBE" 'json=%@' \
    "173 decisive syslog must not serialize unbounded object trees"
reject "$MF_PROBE" 'MFSceneOrientationProbeJSONString' \
    "173 must remove the obsolete large-JSON syslog serializer"
reject "$MF_PROBE" 'objectValueForDescription' \
    "173 must not call arbitrary private-object descriptions"

reject "$MF_PROBE" 'requestGeometryUpdateWithPreferences:' \
    "173 must not restore the device-rejected public geometry request"
reject "$MF_PROBE" 'setFrameIMP(' \
    "173 must not mutate Scene frame"
reject "$MF_PROBE" 'setObject(' \
    "173 must not invoke an object setter"
reject "$MF_PROBE" 'UIScreen.mainScreen' \
    "173 must not touch UIScreen from a reusable App-loaded implementation"
reject "$MF_PROBE" 'dispatch_sync' \
    "173 evidence must not add a cross-queue blocking path"

echo "MFSceneOrientationAuthorityProbeSourceTests passed"
