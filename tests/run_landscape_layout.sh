#!/bin/sh
set -eu
MF_LAYOUT_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_LAYOUT_TMP=$(mktemp -d /private/tmp/mf-landscape-layout.XXXXXX)
trap 'rm -rf "$MF_LAYOUT_TMP"' EXIT HUP INT TERM
cc -std=c11 -Wall -Wextra -Werror \
 "$MF_LAYOUT_ROOT/SmallWindow/Geometry/MFSmallWindowPresentationGeometry.c" \
 "$MF_LAYOUT_ROOT/SmallWindow/Geometry/MFSmallWindowStartupRoleGeometry.c" \
 "$MF_LAYOUT_ROOT/tests/MFSmallWindowLandscapeLayoutTests.c" -lm -o "$MF_LAYOUT_TMP/test"
"$MF_LAYOUT_TMP/test"
