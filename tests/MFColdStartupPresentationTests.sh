#!/bin/sh
set -eu
MF_VISUAL_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_VISUAL_TMP=$(mktemp -d /private/tmp/mf-cold-visual.XXXXXX)
trap 'rm -rf "$MF_VISUAL_TMP"' EXIT HUP INT TERM
python3 - "$MF_VISUAL_ROOT" "$MF_VISUAL_TMP/test.m" <<'PYTEST'
from pathlib import Path
import sys
r,out=map(Path,sys.argv[1:])
s=(r/'SmallWindow/Service/MFSmallWindowBundleSession+OpenPipeline.inc').read_text()
a=s.index('    self.context.workspaceRouteReacquiredDuringFloatingOpen = NO;')
b=s.index('    id<MFSceneSessionProviding> openingProvider = nil;',a)
visual=s[a:b]+'    return presenter;\n'
s=(r/'SmallWindow/Presentation/MFSmallWindowShellPresenter.m').read_text()
a=s.index('- (BOOL)revealHostViewForRequest:');b=s.index('\n- (BOOL)replaceHostView:',a)
out.write_text((r/'tests/MFColdStartupPresentationTests.m.in').read_text().replace('/* OPEN_VISUAL */',visual).replace('/* REVEAL */',s[a:b]))
PYTEST
cc -I "$(dirname -- "$0")/fixtures" -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation -framework CoreGraphics \
 -I "$MF_VISUAL_ROOT/SmallWindow/Core" -I "$MF_VISUAL_ROOT/SmallWindow/Geometry" \
 "$MF_VISUAL_TMP/test.m" -o "$MF_VISUAL_TMP/test"
if [ "$#" -eq 0 ]; then set -- cold hot bootstrap legacy reveal; fi
for MF_VISUAL_CASE in "$@"; do "$MF_VISUAL_TMP/test" "$MF_VISUAL_CASE"; done
