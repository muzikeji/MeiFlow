#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_TEST_BINARY=$(mktemp /private/tmp/mf-scene-owner-handoff.XXXXXX)
trap 'rm -f "$MF_TEST_BINARY"' EXIT HUP INT TERM

cc -fobjc-arc -Wall -Wextra -Werror \
    -I"$MF_PROJECT_DIR" \
    -I"$MF_PROJECT_DIR/SmallWindow/Core" \
    -I"$MF_PROJECT_DIR/SmallWindow/Geometry" \
    -I"$MF_PROJECT_DIR/SmallWindow/Scene" \
    -I"$MF_PROJECT_DIR/SmallWindow/Presentation" \
    -I"$MF_PROJECT_DIR/SmallWindow/Service" \
    -I"$MF_PROJECT_DIR/SmallWindow/System" \
    -DMF_SCENE_OWNER_HANDOFF_CONTROLLER_ENABLE_TEST_API=1 \
    -DMF_SMALL_WINDOW_TASK_BRIDGE_POLICY_ONLY=1 \
    -framework Foundation -framework QuartzCore \
    "$MF_PROJECT_DIR/SmallWindow/Scene/MFSceneOwnerHandoffController.m" "$MF_PROJECT_DIR/Runtime/MFPrivateABI.m" \
 "$MF_PROJECT_DIR/SmallWindow/Core/MFOpenTimeline.m" \
    "$MF_PROJECT_DIR/SmallWindow/Scene/MFSceneOwnerHandoffRuntimeProbe.m" \
    "$MF_TEST_DIR/MFSceneOwnerHandoffControllerTests.m" \
    -o "$MF_TEST_BINARY"
"$MF_TEST_BINARY"
