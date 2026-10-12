#!/bin/sh
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
TMP=$(mktemp -d /private/tmp/mf-stored-placement.XXXXXX)
trap 'rm -rf "$TMP"' EXIT HUP INT TERM
python3 - "$ROOT" "$TMP" <<'PY'
from pathlib import Path
import sys
r,t=map(Path,sys.argv[1:]);s=(r/'SmallWindow/Presentation/MFSmallWindowShellPresenter.m').read_text()
def body(marker):
    start=s.index(marker);a=s.index('{',start);depth=1;i=a+1
    while depth:
        if s[i]=='{':depth+=1
        elif s[i]=='}':depth-=1
        i+=1
    return s[start:i]
template=(r/'tests/MFLandscapeStoredPlacementTests.m.in').read_text()
template=template.replace('/* LANDSCAPE_COMPONENT */',body('static NSString *MFShellLandscapeGeometryComponent('))
template=template.replace('/* RELOAD_METHOD */',body('- (void)reloadGlobalLightweightGeometry {'))
(t/'test.m').write_text(template)
PY
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -Wno-unused-function -framework Foundation -framework CoreGraphics \
  -I "$ROOT/SmallWindow/Geometry" "$ROOT/SmallWindow/Geometry/MFSmallWindowPresentationGeometry.c" "$TMP/test.m" -o "$TMP/test"
"$TMP/test"
