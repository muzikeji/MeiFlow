#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-shrink-candidate.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
python3 - "$MF_ROOT" "$MF_TMP/test.m" <<'PY'
from pathlib import Path
import sys
r,out=map(Path,sys.argv[1:]);s=(r/'SmallWindow/Interaction/MFFullscreenShrinkGestureRecognizer.m').read_text()
methods=[]
for selector in ['- (CGAffineTransform)currentDisplayToFixedTransform', '- (CGRect)currentMainDisplayBounds', '- (void)updateDisplayPointForTouch:', '- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer\n       shouldReceiveTouch:', '- (void)evaluateCurrentMotion', '- (void)acquireDeferredSystemGestureAssertion', '- (void)touchesBegan:', '- (void)touchesMoved:', '- (void)touchesEnded:', '- (void)touchesCancelled:']:
 a=s.find(selector)
 if a<0:continue
 b=s.index('\n- (',a+3);methods.append(s[a:b])
out.write_text((r/'tests/MFFullscreenCandidateLifetimeTests.m.in').read_text().replace('/* METHODS */','\n'.join(methods)))
PY
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation -framework CoreGraphics -I "$MF_ROOT/SmallWindow/Interaction" "$MF_TMP/test.m" "$MF_ROOT/SmallWindow/Interaction/MFFullscreenShrinkGestureGeometry.c" -lm -o "$MF_TMP/test"
if [ "$#" -eq 0 ]; then set -- rotate-quarter rotate-half changed-target lost-target valid-diagonal deferred-assertion ordinary-home committed-rotation; fi
for MF_CASE in "$@"; do "$MF_TMP/test" "$MF_CASE"; done
