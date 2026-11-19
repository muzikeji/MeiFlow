#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-initial-layout.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
python3 - "$MF_ROOT" "$MF_TMP/test.m" <<'PY'
from pathlib import Path
import sys
r,out=map(Path,sys.argv[1:]);s=(r/'SmallWindow/Presentation/MFSmallWindowShellPresenter.m').read_text()
def method(signature):
 a=s.index(signature,s.index('@implementation MFSmallWindowShellPresenter'));b=s.find('\n- (',a+2);return s[a:b if b>=0 else len(s)]
body='\n'.join(method(x) for x in ['- (BOOL)hasStableGeometryCoordinateSpace {', '- (CGPoint)clampedCenter:', '- (void)reconcileQuickSessionDockJointEnvelopeAnimated:', '- (void)rememberContentLayoutProfile {','- (void)persistGeometry {','- (void)persistLightweightGeometry {','- (void)persistMiniAnchor {','- (void)reloadGlobalLightweightGeometry {','- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer\n        shouldReceiveTouch:'])
m=(r/'SmallWindow/Geometry/MFSmallWindowDisplayCoordinateMapper.m').read_text();m=m[m.index('CGPoint MFSmallWindowPhysicalPointForView('):]
e=(r/'SmallWindow/System/MFSmallWindowPreferences.m').read_text();a=e.index('CGFloat MFSmallWindowGlobalGeometryPreferenceCGFloat(');b=e.index('\nvoid MFSetSmallWindowGlobalGeometryPreferenceCGFloat',a);pref=e[a:b]
p=s[s.index('static NSString *MFShellLandscapeGeometryComponent('):s.index('static CGRect MFShellIndicatorFrame')]
fixture=(r/'tests/MFSmallWindowInitialLayoutTests.m.in').read_text()
out.write_text(fixture.replace('/* PRODUCTION_MAPPER */',m).replace('/* PRODUCTION_PREF */',pref).replace('/* PROFILE */',p).replace('/* METHODS */',body))
PY
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation -framework CoreGraphics \
 -I "$MF_ROOT/SmallWindow/Geometry" "$MF_TMP/test.m" \
 "$MF_ROOT/SmallWindow/Geometry/MFSmallWindowPresentationGeometry.c" \
 "$MF_ROOT/SmallWindow/Geometry/MFSmallWindowInteractionGeometry.c" -o "$MF_TMP/test"
if [ "$#" -eq 0 ]; then set -- unattached top-reachable touch-root-offset drag-settle-persistence gesture-owns-pose profiles; fi
for MF_CASE in "$@"; do "$MF_TMP/test" "$MF_CASE"; done
