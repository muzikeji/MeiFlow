#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-visual-transition.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
cc -fobjc-arc -Wall -Wextra -Werror -framework Foundation -framework CoreGraphics -framework QuartzCore \
 -I "$MF_ROOT" -I "$MF_ROOT/tests/fixtures/ExistingSceneUIKit" -I "$MF_ROOT/SmallWindow/Geometry" -I "$MF_ROOT/SmallWindow/Presentation" \
 "$MF_ROOT/tests/MFVisualTransitionScheduler.m" "$MF_ROOT/SmallWindow/Geometry/MFSmallWindowTransitionGeometry.c" "$MF_ROOT/tests/MFVisualTransitionTests.m" -o "$MF_TMP/test"
"$MF_TMP/test"
