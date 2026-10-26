#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-system-input.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation -framework CoreGraphics \
 -I "$MF_ROOT/tests/fixtures/SystemGestureUIKit" -I "$MF_ROOT/SmallWindow/Interaction" -I "$MF_ROOT/SmallWindow/System" -I "$MF_ROOT/SmallWindow/Geometry" \
 "$MF_ROOT/SmallWindow/Interaction/MFSystemMiniGestureRecognizer.m" \
 "$MF_ROOT/SmallWindow/Interaction/MFSystemGestureAssertion.m" \
 "$MF_ROOT/SmallWindow/Interaction/MFSystemLightweightGestureRecognizer.m" \
 "$MF_ROOT/SmallWindow/Interaction/MFSystemMorePanelDismissGestureRecognizer.m" \
 "$MF_ROOT/SmallWindow/Geometry/MFSmallWindowInteractionGeometry.c" \
 "$MF_ROOT/SmallWindow/Geometry/MFSmallWindowInputPolicy.c" \
 "$MF_ROOT/tests/MFSmallWindowSystemInputTests.m" -lm -o "$MF_TMP/test"
"$MF_TMP/test"
