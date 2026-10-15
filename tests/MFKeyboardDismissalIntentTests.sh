#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-keyboard-dismiss.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
python3 - "$MF_ROOT" "$MF_TMP/test.m" <<'PYCODE'
from pathlib import Path
import sys
import os
root,out=map(Path,sys.argv[1:]);s=Path(os.environ.get('MF_KEYBOARD_CLIENT_SOURCE',str(root/'Runtime/MFKeyboardClientRuntime.m'))).read_text()
def part(start,end):
 a=s.index(start);return s[a:s.index(end,a)]
methods=part('static id MFKeyboardClientObjectGetter','static BOOL MFKeyboardClientExternalizationActive')+part('static NSString *MFKeyboardClientSceneIdentifier','static BOOL MFKeyboardClientTargetsAnotherContext')+part('static BOOL MFKeyboardClientMatchesScene','static void MFKeyboardClientRoundInputHostViews')+part('static void MFKeyboardClientHandleDismissal','@implementation MFKeyboardClientRuntime')
methods=methods.replace('static BOOL MFKeyboardClientMatchesScene','static __attribute__((unused)) BOOL MFKeyboardClientMatchesScene')
call='(void)note;MFKeyboardClientHandleDismissal();' if 'MFKeyboardClientHandleDismissal(void)' in s else 'MFKeyboardClientHandleDismissal(note);'
out.write_text((root/'tests/MFKeyboardDismissalIntentTests.m.in').read_text().replace('/* CLIENT_METHODS */',methods).replace('/* DISMISS_CALL */',call))
PYCODE
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation -framework CoreGraphics \
 -I "$MF_ROOT/tests/fixtures/SceneStateUIKit" -I "$MF_ROOT" "$MF_TMP/test.m" -o "$MF_TMP/test"
if [ "$#" -eq 0 ]; then set -- current retarget new-generation late-main duplicate fetch-failure expired server-replaced mid-dismiss-retarget fullscreen-shrink fullscreen-shrink-other-bundle; fi
for MF_CASE in "$@"; do "$MF_TMP/test" "$MF_CASE"; done
