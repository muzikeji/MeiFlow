#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_PROVIDER="$MF_PROJECT_DIR/SmallWindow/MFSceneSessionProviderIOS17.m"
MF_ENVIRONMENT="$MF_PROJECT_DIR/SmallWindow/MFSmallWindowEnvironment.m"
MF_OPEN="$MF_PROJECT_DIR/SmallWindow/MFSmallWindowService+OwnerResolution-02-Open.inc"

fail() {
    echo "MFExactSceneGeometryHandoffSourceTests failed: $1" >&2
    exit 1
}

require() {
    grep -Fq -- "$2" "$1" || fail "$3"
}

for required in \
    'MFSceneSessionRequestExactTargetGeometry' \
    '@"updateSettings:withTransitionContext:"' \
    '@"frameSetterReadback"' \
    '@"displayConfigurationReadback"' \
    '@"requestIssued"' \
    '@"immediateServerFrameReadback"' \
    '@"exactIdentity"' \
    '@"createsSecondScene": @NO' \
    '@"clientSurfaceRotationApplied": @NO' \
    'exact-background-geometry-request-v132' \
    'exact-background-geometry-next-turn-v132' \
    '@"deferredUntilNextMainQueueTurn": @YES' \
    'exact-hot-update-completion-v132' \
    'exact-hot-lifecycle-ready-v132' \
    'exact-presenter-preflight-rejected-v132' \
    'exact-presenter-host-geometry-v132' \
    'exact-presenter-host-geometry-rejected-v132' \
    'self.exactHotReuseGeometryRequired' \
    'MFSceneSessionGeometrySnapshotMatchesFrame' \
    'CGSizeEqualToSize(hostSize, self.exactHotReuseTargetFrame.size)'; do
    require "$MF_PROVIDER" "$required" \
        "exact Scene handoff must commit and verify target-native geometry: $required"
done

for required in \
    'exactExistingBackgroundTask' \
    '@"existing-background-exact"' \
    'owner-route-decision-v132' \
    'unique-system-background-scene-will-use-exact-owner-resume-without-workspace-reactivation' \
    'if (exactRetainedBackgroundTask || exactExistingBackgroundTask)' \
    'exactSceneOnly:YES'; do
    require "$MF_OPEN" "$required" \
        "a unique exact background task must bypass Workspace reactivation: $required"
done

require "$MF_ENVIRONMENT" 'MFEnvironmentReadRect' \
    "shared lifecycle evidence must safely read the server Scene frame"
require "$MF_ENVIRONMENT" '@"sceneFrameReadable"' \
    "shared lifecycle evidence must report frame readability"
require "$MF_ENVIRONMENT" '@"sceneFrame"' \
    "shared lifecycle evidence must report the scalar Scene frame"

if grep -Fq 'CGAffineTransformMakeRotation' "$MF_PROVIDER"; then
    fail "the Scene provider must not rotate a stale presentation surface"
fi

echo "MFExactSceneGeometryHandoffSourceTests passed"
