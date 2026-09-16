#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-fullscreen-coordinates.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
python3 - "$MF_ROOT" "$MF_TMP/test.m" <<'PY'
from pathlib import Path
import sys
root,out=map(Path,sys.argv[1:])
source=(root/'SmallWindow/Interaction/MFFullscreenShrinkGestureRecognizer.m').read_text()
start=source.index('- (CGRect)currentMainDisplayBounds {')
end=source.index('- (void)updateDisplayPointForTouch:',start)
out.write_text((root/'tests/MFFullscreenDisplayCoordinatesTests.m.in').read_text().replace('/* PRODUCTION_COORDINATES */',source[start:end]))
PY
cc -fobjc-arc -Wall -Wextra -Werror -framework Foundation -framework CoreGraphics "$MF_TMP/test.m" -o "$MF_TMP/test"
"$MF_TMP/test"
