#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-shrink-replica.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
python3 - "$MF_ROOT" "$MF_TMP/test.m" <<'PY'
from pathlib import Path
import re,sys
root,out=map(Path,sys.argv[1:]);s=(root/'SmallWindow/Presentation/MFFullscreenShrinkTakeover.m').read_text()
constants='\n'.join(l for l in s.splitlines() if re.match(r'static .*MFFullscreenShrinkTakeover(Trajectory\w*|PositionKey|TransformKey) =',l))
def method(name):
 a=s.index(name,s.index('@implementation MFFullscreenShrinkTakeover\n'));b=s.find('\n- (',a+2);return s[a:b if b>=0 else len(s)]
body='\n'.join(method(n) for n in ['- (BOOL)trajectorySampleAtElapsed:', '- (void)resolveTrajectoryAnchorAtTime:',
 '- (BOOL)drawnReplicaCenter:(CGPoint *)centerOut width:(CGFloat *)widthOut atTime:', '- (void)retargetReplicaAtTime:'])
out.write_text((root/'tests/MFFullscreenShrinkReplicaTests.m.in').read_text().replace('/* CONSTANTS */',constants).replace('/* METHODS */',body))
PY
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation -framework CoreGraphics -framework QuartzCore \
 "$MF_TMP/test.m" -lm -o "$MF_TMP/test"
if [ "$#" -eq 0 ]; then set -- before-commit after-commit; fi
for MF_CASE in "$@"; do "$MF_TMP/test" "$MF_CASE"; done
