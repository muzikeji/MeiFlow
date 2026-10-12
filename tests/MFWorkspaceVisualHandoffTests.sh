#!/bin/sh
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
TMP=$(mktemp -d /private/tmp/mf-visual-handoff351.XXXXXX)
trap 'rm -rf "$TMP"' EXIT HUP INT TERM
python3 - "$ROOT" "$TMP/test.m" <<'PY'
from pathlib import Path
import sys
r,out=map(Path,sys.argv[1:])
p=(r/'SmallWindow/Scene/MFWorkspaceVisualHandoff.m').read_text()
p='\n'.join(x for x in p.splitlines() if not x.startswith('#import'))
c=(r/'SmallWindow/Scene/MFSceneOwnerHandoffController.m').read_text()
a=c.index('- (id)currentNativePresenterForExactScene:');b=c.index('\n- (',a+2)
t=(r/'tests/MFWorkspaceVisualHandoffTests.m.in').read_text()
out.write_text(t.replace('/* PROBE */',p).replace('/* CANDIDATE */',c[a:b]))
PY
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation -framework QuartzCore \
 -framework CoreGraphics "$TMP/test.m" -o "$TMP/test"
"$TMP/test"
