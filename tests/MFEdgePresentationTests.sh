#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-edge-presentation.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
python3 - "$MF_ROOT" "$MF_TMP/test.m" <<'PY'
from pathlib import Path
import sys
r,out=map(Path,sys.argv[1:]);s=(r/'SmallWindow/Presentation/MFSmallWindowShellPresenter.m').read_text()
def method(name):
 a=s.index(name,s.index('@implementation MFSmallWindowShellPresenter'));b=s.find('\n- (',a+2);return s[a:b]
probe=(r/'SmallWindow/Presentation/MFSmallWindowSurfaceReader.m').read_text()
a=probe.index('BOOL MFSmallWindowSurfaceViewHasVisibleGeometry(');b=probe.index('\nBOOL MFSmallWindowSurfaceClassDescribesClientSurface',a)
surface=probe[a:b].replace('MFSmallWindowSurfaceViewHasVisibleGeometry','MFShellViewHasVisibleGeometry')
body=surface+'\n@implementation Presenter\n'+ '\n'.join(method(n) for n in ['- (NSDictionary<NSString *, id> *)surfaceBindingSnapshotForSession:', '- (BOOL)hideHostViewAtEdgeForRequest:', '- (BOOL)restoreMinimizedHostViewForRequest:'])+'\n@end\n'
for source, target in {
    'MFSmallWindowSurfaceViewHasVisibleGeometry': 'MFShellViewHasVisibleGeometry',
    'MFSmallWindowSurfaceObjectToken': 'MFShellObjectToken',
    'MFSmallWindowSurfaceLayerSnapshot': 'MFShellLayerSnapshot',
    'MFSmallWindowSurfaceReadPresentationView': 'MFShellReadPresentationView',
    'MFSmallWindowSurfaceClientSurfaceEvidence': 'MFShellClientSurfaceEvidence',
    'MFSmallWindowSurfaceClassDescribesClientSurface': 'MFShellClassDescribesClientSurface',
    'MFSmallWindowSurfaceSubviewClassNames': 'MFSubviewClassNames',
}.items():
    body=body.replace(source, target)
out.write_text((r/'tests/MFEdgePresentationTests.m.in').read_text().replace('/* PRODUCTION */',body))
PY
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation -framework QuartzCore -framework CoreGraphics \
 -I "$MF_ROOT/SmallWindow/Geometry" "$MF_TMP/test.m" -o "$MF_TMP/test"
if [ "$#" -eq 0 ]; then set -- hide surface; fi
for MF_CASE in "$@"; do "$MF_TMP/test" "$MF_CASE"; done
