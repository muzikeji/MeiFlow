#!/bin/sh
set -eu

MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-small-window-surface-probe.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM

cc -fobjc-arc -Wall -Wextra -Werror -framework Foundation \
    -framework CoreGraphics \
    -framework QuartzCore \
    -I "$MF_ROOT/tests/fixtures/SurfaceProbeUIKit" \
    -I "$MF_ROOT" \
    "$MF_ROOT/tests/MFSmallWindowSurfaceReaderTests.m" \
    "$MF_ROOT/SmallWindow/Presentation/MFSmallWindowSurfaceReader.m" \
    -o "$MF_TMP/test"
"$MF_TMP/test"
