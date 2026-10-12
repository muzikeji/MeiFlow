#!/bin/sh
# Read-only production-code witness for the 350 CB9413E5 trace.
# This intentionally proves the CURRENT defect; it is not a pass/fail release test.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
TMP=$(mktemp -d /private/tmp/mf-cb9413e5-witness.XXXXXX)
trap 'rm -rf "$TMP"' EXIT HUP INT TERM
python3 - "$ROOT" "$TMP/witness.m" <<'PY'
from pathlib import Path
import sys
root, out = map(Path, sys.argv[1:])
source = (root/'SmallWindow/Core/MFSmallWindowInteractiveShrink.m').read_text()
a = source.index('- (BOOL)captureSourceView:')
b = source.index('\n- (void)publishProgress:', a)
presenter = (root/'SmallWindow/Presentation/MFSmallWindowShellPresenter.m').read_text()
def assignment(name):
    a = presenter.index('    BOOL '+name+' =')
    return presenter[a:presenter.index(';',a)+1]
fixture = (root/'tools/audits/CB9413E5_continuity_witness.m.in').read_text()
fixture = fixture.replace('/* CAPTURE_METHOD */',source[a:b])
fixture = fixture.replace('/* OFFSCREEN_ASSIGNMENT */',assignment('restoringOffscreenGeometry'))
fixture = fixture.replace('/* VALIDITY_ASSIGNMENT */',assignment('liveSurfaceBindingValid'))
out.write_text(fixture)
PY
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation \
  -framework QuartzCore -framework CoreGraphics "$TMP/witness.m" -o "$TMP/witness"
"$TMP/witness"
