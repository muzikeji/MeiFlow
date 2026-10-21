#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-white-bar-completion.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
python3 - "$MF_ROOT" "$MF_TMP/test.m" <<'PYCODE'
from pathlib import Path
import sys
root,out=map(Path,sys.argv[1:])
s=(root/'SmallWindow/Presentation/MFSmallWindowShellPresenter.m').read_text()
a=s.index('- (void)handleLightweightSystemGesture:(MFSystemLightweightGestureRecognizer *)gesture {')
b=s.index('\n- (',a+3)
template=(root/'tests/MFSmallWindowWhiteBarCompletionTests.m.in').read_text().replace('/* PRODUCTION_HANDLER */',s[a:b])
implementation=s.index('@implementation MFSmallWindowShellPresenter')
for token,signature in [('PREVIEW','- (BOOL)updateWhiteBarPreviewForGesture:'),('CONTINUATION','- (BOOL)continueWhiteBarTransitionToPose:')]:
 a=s.index(signature,implementation);b=s.index('\n- (',a+3)
 template=template.replace('/* PRODUCTION_'+token+' */',s[a:b])
out.write_text(template)
PYCODE
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation -framework CoreGraphics -framework QuartzCore \
 -I "$MF_ROOT" -I "$MF_ROOT/tests/fixtures/ExistingSceneUIKit" -I "$MF_ROOT/SmallWindow/Geometry" -I "$MF_ROOT/SmallWindow/Presentation" "$MF_TMP/test.m" "$MF_ROOT/tests/MFVisualTransitionScheduler.m" "$MF_ROOT/SmallWindow/Geometry/MFSmallWindowTransitionGeometry.c" -o "$MF_TMP/test"
if [ "$#" -eq 0 ]; then set -- cross-midpoint short-mini accepted-mini tap-jitter outside-deferred-yield outside-double-tap-close accepted-fullscreen rejected-fullscreen rejected-minimize anchor-right anchor-left cancelled; fi
for MF_CASE in "$@"; do "$MF_TMP/test" "$MF_CASE"; done
