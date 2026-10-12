#!/bin/sh
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
TMP=$(mktemp -d /private/tmp/mf-presentation-continuity.XXXXXX)
trap 'rm -rf "$TMP"' EXIT HUP INT TERM
python3 - "$ROOT" "$TMP/test.m" <<'PY'
from pathlib import Path
import sys
r,out=map(Path,sys.argv[1:])
s=(r/'SmallWindow/Presentation/MFSmallWindowShellPresenter.m').read_text()
def method(marker):
    a=s.index(marker,s.index('@implementation MFSmallWindowShellPresenter\n'))
    b=s.find('\n- (',a+2)
    return s[a:b if b>=0 else len(s)]
reload=method('- (void)reloadGlobalLightweightGeometry {')
reflow=method('- (void)updateForSceneSize:(CGSize)size reason:')
# Execute the entire final coordinate/scale/profile/visibility commit sequence,
# including the branch AFTER restore that was missing from the 348 tests.
a=reflow.index('    self.shellView.center = shellCenter;')
b=reflow.index('    self.lastInteraction = @"native-presentation-reflow-v129";',a)
commit=reflow[a:b]
attach=method('- (BOOL)attachHostView:')
a=attach.index('    window.hidden = NO;')
b=attach.index('    rootController.sizeTransitionHandler',a)
attached=attach[a:b]
component=s[s.index('static NSString *MFShellLandscapeGeometryComponent('):s.index('static CGRect MFShellIndicatorFrame')]
m=(r/'SmallWindow/Geometry/MFSmallWindowDisplayCoordinateMapper.m').read_text()
m=m[m.index('CGPoint MFSmallWindowPhysicalPointForView('):]
template=(r/'tests/MFPresentationContinuityTests.m.in').read_text()
for marker,value in {'COMPONENT':component,'MAPPER':m,'RESTORE':reload,
    'FINAL_REFLOW':commit,'ATTACHED':attached,
    'STAGE':method('- (BOOL)stageNativeStartupView:'),
    'LAYOUT_STARTUP':method('- (void)layoutNativeStartupView {'),
    'SNAPSHOT':method('- (NSDictionary<NSString *, id> *)presentationContinuitySnapshot {'),
    'REPLACE':method('- (BOOL)replaceHostView:')}.items():
    template=template.replace('/* '+marker+' */',value)
out.write_text(template)
PY
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -Wno-unused-function -Wno-unused-variable \
  -framework Foundation -framework CoreGraphics -I "$ROOT" -I "$ROOT/SmallWindow/Geometry" \
  "$ROOT/SmallWindow/Geometry/MFSmallWindowPresentationGeometry.c" "$TMP/test.m" -o "$TMP/test"
if [ "$#" -eq 0 ]; then set -- reflow startup visibility replacement diagnostics; fi
for CASE in "$@"; do "$TMP/test" "$CASE"; done
