#!/bin/sh
set -eu
MF_DOCK_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_DOCK_TMP=$(mktemp -d /private/tmp/mf-landscape-dock.XXXXXX)
trap 'rm -rf "$MF_DOCK_TMP"' EXIT HUP INT TERM
python3 - "$MF_DOCK_ROOT" "$MF_DOCK_TMP/test.m" <<'PYTEST'
from pathlib import Path
import sys
r,out=map(Path,sys.argv[1:]);s=(r/'QuickReply/SpringBoard/MFQuickSessionDockView.m').read_text()
def method(name):
 a=s.index(name);b=s.index('\n- (',a+2);return s[a:b]
methods='\n'.join(method(x) for x in ('- (BOOL)pointInside:','- (void)handleBlacklistGesture:','- (BOOL)gestureRecognizerShouldBegin:','- (void)scrollViewWillEndDragging:'))
a=s.index('- (void)layoutSubviews {',s.index('@implementation MFQuickSessionDockView'));b=s.index('    MFQuickSessionAvatarControl *firstControl',a)
methods+=s[a:b]+'}\n'
a=s.index('NSUInteger const MFQuickSessionDockVisibleSlotCount');b=s.index('@interface MFQuickSessionDockItem',a)
out.write_text((r/'tests/MFLandscapeDockLayoutTests.m.in').read_text().replace('/* HELPERS */',s[a:b]).replace('/* METHODS */',methods))
PYTEST
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation -framework CoreGraphics \
 -I "$MF_DOCK_ROOT/SmallWindow/Geometry" "$MF_DOCK_TMP/test.m" -o "$MF_DOCK_TMP/test"
"$MF_DOCK_TMP/test"
