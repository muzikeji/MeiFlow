#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-keyboard-mount.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
python3 - "$MF_ROOT" "$MF_TMP/test.m" <<'PY'
from pathlib import Path
import sys
r,out=map(Path,sys.argv[1:]);s=(r/'SmallWindow/Presentation/MFKeyboardCarrierController.m').read_text()
methods=[]
for selector in ['- (void)handleExternalizationStateNotification:', '- (void)invalidateCarrierManipulation {', '- (void)scheduleSystemReclaimStabilityResetForHost:', '- (void)applyCarrierTopDragState:(UIGestureRecognizerState)state\n', '- (void)handleCarrierCornerResize:', '- (void)teardownCarrierInteractionChrome {', '- (void)restoreMountedHostForReason:', '- (BOOL)dismissMountedKeyboardIfDisplayMappingStale:', '- (BOOL)handleDisplayChangeForReason:']:
 a=s.index(selector,s.index('@implementation MFKeyboardCarrierController'));b=s.index('\n- (',a+3);methods.append(s[a:b])
out.write_text((r/'tests/MFKeyboardMountLifetimeTests.m.in').read_text().replace('/* METHODS */','\n'.join(methods)))
PY
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation -framework CoreGraphics "$MF_TMP/test.m" -o "$MF_TMP/test"
if [ "$#" -eq 0 ]; then set -- stale-stability stale-drag revoked-drag rebased-drag cancelled-drag cancelled-resize cancelled-drag-custom cancelled-resize-custom current-stability valid-drag generation-keeps-host window-change-clears-host restore-keeps-host restore-reclaimed-host stale-mapping-dismiss display-change-schedule; fi
for MF_CASE in "$@"; do "$MF_TMP/test" "$MF_CASE"; done
