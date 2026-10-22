#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-handoff-workspace.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
cc -fobjc-arc -Wall -Wextra -Werror -Wno-incomplete-implementation -Wno-nullability-completeness -framework Foundation -framework CoreGraphics -framework QuartzCore \
 -I "$MF_ROOT/tests/fixtures/ExistingSceneUIKit" -I "$MF_ROOT" \
 -I "$MF_ROOT/SmallWindow/Core" -I "$MF_ROOT/SmallWindow/Geometry" -I "$MF_ROOT/SmallWindow/Scene" \
 -I "$MF_ROOT/SmallWindow/Presentation" -I "$MF_ROOT/SmallWindow/Service" -I "$MF_ROOT/SmallWindow/System" \
 "$MF_ROOT/tests/MFHandoffWorkspaceLifecycleTests.m" \
 "$MF_ROOT/SmallWindow/Core/MFSmallWindowCoordinator.m" "$MF_ROOT/SmallWindow/Core/MFSmallWindowRequest.m" \
 "$MF_ROOT/SmallWindow/Scene/MFSceneSurfaceHandoff.m" "$MF_ROOT/SmallWindow/Scene/MFScenePresentationLease.m" \
 "$MF_ROOT/SmallWindow/Scene/MFSceneExecutionLease.m" "$MF_ROOT/SmallWindow/Scene/MFScenePreservationResult.m" "$MF_ROOT/Runtime/MFLiveObjects.m" -o "$MF_TMP/test"
"$MF_TMP/test"
