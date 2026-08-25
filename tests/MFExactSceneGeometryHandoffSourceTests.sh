#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_PROVIDER="$MF_PROJECT_DIR/SmallWindow/MFSceneSessionProviderIOS17.m"
MF_ENVIRONMENT="$MF_PROJECT_DIR/SmallWindow/MFSmallWindowEnvironment.m"

fail() {
    echo "MFExactSceneGeometryHandoffSourceTests failed: $1" >&2
    exit 1
}

require() {
    grep -Fq -- "$2" "$1" || fail "$3"
}

for required in \
    'MFSceneSessionCommitExactTargetGeometry' \
    '@"updateSettings:withTransitionContext:"' \
    '@"serverFrameReadback"' \
    '@"exactIdentity"' \
    '@"createsSecondScene": @NO' \
    '@"clientSurfaceRotationApplied": @NO' \
    'exact-background-geometry-commit-v131' \
    'exact-hot-update-completion-v131' \
    'exact-hot-lifecycle-ready-v131' \
    'exact-presenter-preflight-rejected-v131' \
    'exact-presenter-host-geometry-v131' \
    'exact-presenter-host-geometry-rejected-v131' \
    'self.exactHotReuseGeometryRequired' \
    'MFSceneSessionGeometrySnapshotMatchesFrame' \
    'CGSizeEqualToSize(hostSize, self.exactHotReuseTargetFrame.size)'; do
    require "$MF_PROVIDER" "$required" \
        "exact Scene handoff must commit and verify target-native geometry: $required"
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
