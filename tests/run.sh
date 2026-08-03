#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_GEOMETRY_TEST_BINARY=$(mktemp /private/tmp/mf-barrage-geometry.XXXXXX)
MF_SMALL_WINDOW_TEST_BINARY=$(mktemp /private/tmp/mf-small-window-state.XXXXXX)
trap 'rm -f "$MF_GEOMETRY_TEST_BINARY" "$MF_SMALL_WINDOW_TEST_BINARY"' EXIT HUP INT TERM

cc -std=c11 -Wall -Wextra -Werror \
    "$MF_PROJECT_DIR/MFBarrageGeometry.c" \
    "$MF_TEST_DIR/MFBarrageGeometryTests.c" \
    -lm \
    -o "$MF_GEOMETRY_TEST_BINARY"
"$MF_GEOMETRY_TEST_BINARY"

cc -std=c11 -Wall -Wextra -Werror \
    "$MF_PROJECT_DIR/SmallWindow/MFSmallWindowState.c" \
    "$MF_TEST_DIR/MFSmallWindowStateTests.c" \
    -o "$MF_SMALL_WINDOW_TEST_BINARY"
"$MF_SMALL_WINDOW_TEST_BINARY"
