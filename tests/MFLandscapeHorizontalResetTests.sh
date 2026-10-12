#!/bin/sh
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
TMP=$(mktemp -d /private/tmp/mf-horizontal-reset.XXXXXX)
trap 'rm -rf "$TMP"' EXIT HUP INT TERM
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation \
    "$ROOT/tests/MFLandscapeHorizontalResetTests.m" \
    "$ROOT/SmallWindow/Geometry/MFSmallWindowPresentationGeometry.c" -o "$TMP/test"
"$TMP/test"
