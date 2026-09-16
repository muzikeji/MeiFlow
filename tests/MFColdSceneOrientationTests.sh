#!/bin/sh
set -eu
MF_COLD_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_COLD_TMP=$(mktemp -d /private/tmp/mf-cold-orientation.XXXXXX)
trap 'rm -rf "$MF_COLD_TMP"' EXIT HUP INT TERM
cc -fobjc-arc -Wall -Wextra -Werror -framework Foundation -framework CoreGraphics \
    -I "$MF_COLD_ROOT/tests/fixtures/ExistingSceneUIKit" -I "$MF_COLD_ROOT" \
    -I "$MF_COLD_ROOT/SmallWindow/Geometry" \
    "$MF_COLD_ROOT/tests/MFColdSceneOrientationTests.m" -o "$MF_COLD_TMP/test"
"$MF_COLD_TMP/test"
