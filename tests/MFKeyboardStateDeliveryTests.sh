#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-keyboard-state-delivery.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
python3 - "$MF_ROOT" "$MF_TMP/test.m" <<'PY'
from pathlib import Path
import sys
r,out=map(Path,sys.argv[1:]);s=(r/'Runtime/MFKeyboardClientRuntime.m').read_text()
a=s.index('static BOOL MFKeyboardClientExternalizationActive(void)');b=s.index('static NSString *MFKeyboardClientSceneIdentifier',a)
registration=''
needle='    MFKeyboardClientForegroundObserver = [center'
if needle in s:
 ra=s.index(needle);rb=s.index('    }];',ra)+len('    }];');registration=s[ra:rb]
out.write_text((r/'tests/MFKeyboardStateDeliveryTests.m.in').read_text().replace('/* ACTIVE_PREDICATE */',s[a:b]).replace('/* FOREGROUND_REGISTRATION */',registration))
PY
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation -I "$MF_ROOT" "$MF_TMP/test.m" -o "$MF_TMP/test"
if [ "$#" -eq 0 ]; then set -- restart transient profile-busy bounded stall same-state foreground; fi
for MF_CASE in "$@"; do "$MF_TMP/test" "$MF_CASE"; done
