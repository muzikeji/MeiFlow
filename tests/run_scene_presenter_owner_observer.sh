#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_TEST_BINARY=$(mktemp /private/tmp/mf-scene-presenter-owner.XXXXXX)
trap 'rm -f "$MF_TEST_BINARY"' EXIT HUP INT TERM

cc -fobjc-arc -Wall -Wextra -Werror \
    -DMF_SCENE_PRESENTER_OWNER_OBSERVER_ENABLE_TEST_API=1 \
    -DMF_SMALL_WINDOW_TASK_BRIDGE_POLICY_ONLY=1 \
    -framework Foundation \
    "$MF_PROJECT_DIR/SmallWindow/MFScenePresenterOwnerObserver.m" \
    "$MF_TEST_DIR/MFScenePresenterOwnerObserverTests.m" \
    -o "$MF_TEST_BINARY"
"$MF_TEST_BINARY"
