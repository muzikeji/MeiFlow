#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-dock-visibility.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
python3 - "$MF_ROOT" "$MF_TMP/test.m" <<'PY'
from pathlib import Path
import sys
r,out=map(Path,sys.argv[1:]);s=(r/'SmallWindow/Presentation/MFSmallWindowShellPresenter.m').read_text()
a=s.index('- (void)updateQuickSessionDockVisibilityAndLayout {');b=s.index('- (CGRect)quickSessionDockHitFrame',a)
body=s[a:b]
needle='- (void)commitQuickSessionDockVisibility:'
if needle in s:
 a=s.index(needle);b=s.index('\n- (',a+2);body=s[a:b]+body
a=s.index('- (BOOL)isQuickSessionDockInteractionAvailable {');b=s.index('\n- (',a+2);availability=s[a:b]
l=(r/'SmallWindow/Interaction/MFSmallWindowLauncherController.m').read_text()
a=l.index('- (void)setLandscapeQuickSessionDockVisible:');b=l.index('\n- (',a+2);setter=l[a:b]
a=l.index('    BOOL visible = self.landscapeRailRequestedVisible &&');b=l.index('\n}',a);policy=l[a:b]
out.write_text((r/'tests/MFDockVisibilityCommitTests.m.in').read_text().replace('/* VISIBILITY */',body+availability).replace('/* LAUNCHER_SETTER */',setter).replace('/* LAUNCHER_POLICY */',policy))
PY
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation -framework CoreGraphics \
 -I "$MF_ROOT/SmallWindow/Geometry" "$MF_TMP/test.m" -o "$MF_TMP/test"
if [ "$#" -eq 0 ]; then set -- mapping-failed visible-then-failed recovery valid portrait-invalid; fi
for MF_CASE in "$@"; do "$MF_TMP/test" "$MF_CASE"; done
