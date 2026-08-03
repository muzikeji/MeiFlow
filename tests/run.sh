#!/bin/sh
set -eu

NB_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
NB_PROJECT_DIR=$(dirname "$NB_TEST_DIR")
NB_TEST_BINARY=$(mktemp /private/tmp/nb-barrage-geometry.XXXXXX)
trap 'rm -f "$NB_TEST_BINARY"' EXIT HUP INT TERM

cc -std=c11 -Wall -Wextra -Werror \
    "$NB_PROJECT_DIR/NBBarrageGeometry.c" \
    "$NB_TEST_DIR/NBBarrageGeometryTests.c" \
    -lm \
    -o "$NB_TEST_BINARY"
"$NB_TEST_BINARY"
