#!/bin/sh
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
TMP=$(mktemp -d /private/tmp/mf-transition351.XXXXXX)
trap 'rm -rf "$TMP"' EXIT HUP INT TERM
python3 - "$ROOT" "$TMP/test.m" <<'PY'
from pathlib import Path
import sys
r,out=map(Path,sys.argv[1:])
s=(r/'SmallWindow/Presentation/MFSmallWindowInteractiveShrink.m').read_text()
a=s.index('+ (BOOL)measureSourceView:');b=s.index('\n- (void)publishProgress:',a)
p=(r/'SmallWindow/Presentation/MFSmallWindowShellPresenter.m').read_text()
def assignment(name):
 a=p.index('    BOOL '+name+' =');return p[a:p.index(';',a)+1]
t=(r/'tests/MFSceneTransition351Tests.m.in').read_text()
t=t.replace('/* CAPTURE */',s[a:b]).replace('/* OFFSCREEN */',assignment('restoringOffscreenGeometry')).replace('/* BINDING */',assignment('liveSurfaceBindingValid'))
out.write_text(t)
PY
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation \
 -framework QuartzCore -framework CoreGraphics "$TMP/test.m" -o "$TMP/test"
"$TMP/test"
