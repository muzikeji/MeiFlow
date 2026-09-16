#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-dock-pin.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
python3 - "$MF_ROOT" "$MF_TMP/test.m" <<'PY'
from pathlib import Path
import sys
r,out=map(Path,sys.argv[1:]);s=(r/'QuickReply/MFQuickSessionDockCoordinator.m').read_text();a=s.index('- (BOOL)pinHandle:');b=s.index('\n- (',a+3)
out.write_text((r/'tests/MFDockPinPersistenceTests.m.in').read_text().replace('/* PREFERENCES */',(r/'QuickReply/MFQuickReplyDockPreferences.m').read_text()).replace('/* PIN */',s[a:b]))
PY
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation -I "$MF_ROOT/QuickReply" "$MF_TMP/test.m" "$MF_ROOT/QuickReply/MFQuickSessionDockInteractionPolicy.m" -o "$MF_TMP/test"
if [ "$#" -eq 0 ]; then set -- pin-failure unpin-failure invalid-handle pin-success unpin-success; fi
for MF_CASE in "$@"; do "$MF_TMP/test" "$MF_CASE"; done
