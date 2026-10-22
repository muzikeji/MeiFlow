#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-shrink-delivery.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
python3 - "$MF_ROOT" "$MF_TMP/test.m" <<'PY'
from pathlib import Path
import sys
r,out=map(Path,sys.argv[1:]);s=(r/'SmallWindow/Service/MFSmallWindowService+Lifecycle.inc').read_text()
fs=(r/'SmallWindow/Service/MFSmallWindowService+FullscreenHandoff.inc').read_text()
a=fs.index('- (void)handleFullscreenShrinkProgressForGesture:(MFFullscreenShrinkGestureRecognizer *)gesture {');a=fs.index('{',a)+1;b=fs.index('\n}\n',a)
block='^(MFFullscreenShrinkGestureRecognizer *gesture) {\n    __strong typeof(weakSelf) self = weakSelf;'+fs[a:b]+'\n}'
out.write_text((r/'tests/MFFullscreenGestureDeliveryTests.m.in').read_text().replace('/* BLOCK */',block))
PY
cc -I "$(dirname -- "$0")/fixtures" -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation -framework CoreGraphics -framework QuartzCore -I "$MF_ROOT/SmallWindow/Geometry" "$MF_TMP/test.m" "$MF_ROOT/SmallWindow/Geometry/MFSmallWindowTransitionGeometry.c" -lm -o "$MF_TMP/test"
if [ "$#" -eq 0 ]; then set -- ended deferred cancelled; fi
for MF_CASE in "$@"; do "$MF_TMP/test" "$MF_CASE"; done
