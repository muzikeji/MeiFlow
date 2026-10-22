#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-preparation-isolation.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
cc -fobjc-arc -Wall -Wextra -Werror -framework Foundation -framework QuartzCore \
 -I "$MF_ROOT" -I "$MF_ROOT/SmallWindow/Core" -I "$MF_ROOT/SmallWindow/Geometry" \
 -I "$MF_ROOT/SmallWindow/Scene" -I "$MF_ROOT/SmallWindow/Presentation" -I "$MF_ROOT/SmallWindow/Service" -I "$MF_ROOT/SmallWindow/System" \
 -DMF_SCENE_OWNER_HANDOFF_CONTROLLER_ENABLE_TEST_API=1 -DMF_SMALL_WINDOW_TASK_BRIDGE_POLICY_ONLY=1 \
 "$MF_ROOT/SmallWindow/Scene/MFSceneOwnerHandoffController.m" "$MF_ROOT/Runtime/MFPrivateABI.m" \
 "$MF_ROOT/SmallWindow/Core/MFOpenTimeline.m" \
 "$MF_ROOT/SmallWindow/Scene/MFSceneOwnerHandoffRuntimeProbe.m" \
 "$MF_ROOT/tests/MFScenePreparationIsolationTests.m" -o "$MF_TMP/test"
"$MF_TMP/test"
