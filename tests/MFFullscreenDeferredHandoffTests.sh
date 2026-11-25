#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-deferred-shrink.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
python3 - "$MF_ROOT" "$MF_TMP/test.m" <<'PY'
from pathlib import Path
import sys
root,out=map(Path,sys.argv[1:]);s=(root/'SmallWindow/Service/MFSmallWindowService+Router.inc').read_text()
methods=[]
for sel in ['- (MFSmallWindowPendingOpenRequest *)fullscreenShrinkPendingRequestForBundleIdentifier:', '- (void)routeFullscreenShrinkBundleIdentifier:', '- (void)drainPendingRouterRequest {']:
 a=s.index(sel);b=s.index('\n- (',a+3);methods.append(s[a:b])
a=s.index('        self.pendingInteractiveReplacementBundleIdentifier =',s.index('- (void)routeOpenBundleIdentifier:'))
b=s.index('        victim.context.transitionInFlight = YES;',a)
replacement=s[a:b]
fullscreen=(root/'SmallWindow/Service/MFFullscreenShrinkTransition.m').read_text()
a=fullscreen.index('- (void)handleProgressForGesture:(MFFullscreenShrinkGestureRecognizer *)gesture {');a=fullscreen.index('{',a)+1
b=fullscreen.index('\n}\n',a)
block='^(MFFullscreenShrinkGestureRecognizer *gesture) {\n    __strong typeof(weakSelf) self = weakSelf;'+fullscreen[a:b]+'\n}'
out.write_text((root/'tests/MFFullscreenDeferredHandoffTests.m.in').read_text().replace('/* METHODS */','\n'.join(methods)).replace('/* BLOCK */',block).replace('/* REPLACEMENT */',replacement))
PY
cc -I "$(dirname -- "$0")/fixtures" -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation -framework CoreGraphics -framework QuartzCore -I "$MF_ROOT/SmallWindow/Geometry" -I "$MF_ROOT/SmallWindow/Core" "$MF_TMP/test.m" "$MF_ROOT/SmallWindow/Core/MFSmallWindowRequest.m" "$MF_ROOT/SmallWindow/Geometry/MFSmallWindowTransitionGeometry.c" -lm -o "$MF_TMP/test"
if [ "$#" -eq 0 ]; then set -- released-handoff takeover-interaction replacement changed-source unresolved-source home-source; fi
for MF_CASE in "$@"; do "$MF_TMP/test" "$MF_CASE"; done
