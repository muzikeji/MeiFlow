#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_PROBE="$MF_PROJECT_DIR/SmallWindow/Scene/MFSceneOrientationAuthorityProbe.m"
MF_PROBE_HEADER="$MF_PROJECT_DIR/SmallWindow/Scene/MFSceneOrientationAuthorityProbe.h"
MF_WORKSPACE_OBSERVER="$MF_PROJECT_DIR/SmallWindow/Scene/MFWorkspaceRouteObserver.m"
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
    "171 orientation authority probe must be linked"
require "$MF_WORKSPACE_OBSERVER" \
    'MFSceneOrientationAuthorityProbe sharedProbe' \
    "native Workspace routes must feed the bounded 171 probe"
require "$MF_PROBE_HEADER" \
    'SpringBoard-only, bounded evidence' \
    "the probe responsibility must remain explicit"

for required in \
    'workspace-orientation-control-route-v171' \
    'workspace-orientation-control-sample-v171' \
    'workspace-orientation-class-contracts-v171' \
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
        "171 probe must preserve its bounded read-only evidence contract: $required"
done

reject "$MF_PROBE" 'requestGeometryUpdateWithPreferences:' \
    "171 must not restore the device-rejected public geometry request"
reject "$MF_PROBE" 'setFrameIMP(' \
    "171 must not mutate Scene frame"
reject "$MF_PROBE" 'setObject(' \
    "171 must not invoke an object setter"
reject "$MF_PROBE" 'UIScreen.mainScreen' \
    "171 must not touch UIScreen from a reusable App-loaded implementation"
reject "$MF_PROBE" 'dispatch_sync' \
    "171 evidence must not add a cross-queue blocking path"

echo "MFSceneOrientationAuthorityProbeSourceTests passed"
