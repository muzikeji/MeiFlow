#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-form-position.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
python3 - "$MF_ROOT" "$MF_TMP/test.m" <<'PY'
from pathlib import Path
import sys
r = Path(sys.argv[1]); s = (r / 'SmallWindow/Presentation/MFSmallWindowShellPresenter.m').read_text()
start = s.index('@implementation MFSmallWindowShellPresenter')
def method(signature, optional=False):
    a = s.find(signature, start)
    if a < 0:
        assert optional, signature
        return ''
    b = min(x for x in (s.find(end, a + 2) for end in ('\n- (', '\nstatic ', '\n@end')) if x >= 0)
    return s[a:b]
profile = s[s.index('static NSString *MFShellLandscapeGeometryComponent('):s.index('static CGRect MFShellIndicatorFrame')]
aa = s.index('- (CGFloat)minimumCompactPhysicalCenterY {')
anchors = s[aa:s.index('\n- (void)handleSystemMiniGesture:', aa)]
ga = s.index('    BOOL hideLeft = intent == MFSystemMiniGestureIntentHideLeft;', s.index('- (void)handleSystemMiniGesture:'))
gesture = ('- (void)endMiniDragWithIntent:(MFSystemMiniGestureIntent)intent releasedCenter:(CGPoint)releasedCenter {\n'
           '    CGPoint velocity = CGPointZero; NSUInteger generation = 1;\n'
           + s[ga:s.index('\n- (void)handleTopDrag:', ga)])
body = '\n'.join([
    method('- (BOOL)hasStableGeometryCoordinateSpace {'),
    method('- (MFSmallWindowPresentationGeometry)currentPresentationGeometryForDisplayBounds:'),
    method('- (CGFloat)physicalMiniCenterYRatio {'),
    method('- (void)persistGeometry {'),
    method('- (void)persistLightweightGeometry {', True),
    method('- (void)persistMiniAnchor {', True),
    anchors,
    method('- (BOOL)minimizeHostViewForRequest:'),
    method('- (void)setNextMiniAnchorOnLeft:'),
    method('- (BOOL)isMiniAnchoredLeft'),
    method('- (BOOL)restoreMinimizedHostViewForRequest:'),
    method('- (BOOL)hideHostViewAtEdgeForRequest:'),
    gesture,
])
m = (r / 'SmallWindow/Geometry/MFSmallWindowDisplayCoordinateMapper.m').read_text()
m = m[m.index('CGPoint MFSmallWindowPhysicalPointForView('):]
fixture = (r / 'tests/MFSmallWindowFormPositionTests.m.in').read_text()
Path(sys.argv[2]).write_text(fixture.replace('/* PROFILE */', profile).replace('/* MAPPER */', m).replace('/* PRODUCTION */', body))
PY
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation -framework CoreGraphics \
 -I "$MF_ROOT/SmallWindow/Geometry" "$MF_ROOT/SmallWindow/Geometry/MFSmallWindowPresentationGeometry.c" "$MF_TMP/test.m" -o "$MF_TMP/test"
"$MF_TMP/test"
