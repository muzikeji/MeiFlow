#!/bin/sh
set -eu
MF_PANDA_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_PANDA_TMP=$(mktemp -d /private/tmp/mf-panda-input.XXXXXX)
trap 'rm -rf "$MF_PANDA_TMP"' EXIT HUP INT TERM
python3 - "$MF_PANDA_ROOT" "$MF_PANDA_TMP/test.m" <<'PYTEST'
from pathlib import Path
import sys
r,out=map(Path,sys.argv[1:]);s=(r/'SmallWindow/Interaction/MFSmallWindowLauncherController.m').read_text()
def method(name):
 a=s.index(name,s.index('@implementation MFSmallWindowLauncherController'));b=s.index('\n- (',a+3);return s[a:b]
methods='\n'.join(method(x) for x in ('- (BOOL)appSelectionExpanded','- (void)updatePandaSelectionState:','- (void)setLandscapeRailRequestedVisible:','- (void)handlePandaOrbPan:','- (void)ensurePandaOutsideObserverInstalled'))
a=s.index('@interface MFLauncherOutsideTouchObserver');b=s.index('static UIImage *MFLauncherPandaImage',a)
assert 'pandaOrbTapped:' not in s
out.write_text((r/'tests/MFLauncherPandaInteractionTests.m.in').read_text().replace('/* OBSERVER */',s[a:b]).replace('/* METHODS */',methods))
PYTEST
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation -framework CoreGraphics -framework QuartzCore \
 -I "$MF_PANDA_ROOT/SmallWindow/Interaction" "$MF_PANDA_TMP/test.m" -o "$MF_PANDA_TMP/test"
"$MF_PANDA_TMP/test"
