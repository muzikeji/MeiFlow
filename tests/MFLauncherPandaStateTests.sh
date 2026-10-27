#!/bin/sh
# The launcher window-level state runs on the real controller on the phone
# (tests/device/MFLauncherPandaStateTests.m, 2026-10-27); only the refresh
# gate condition is still sliced here: its inputs come from the foreground
# orientation resolver, which fails closed in any process but SpringBoard.
set -eu
MF_PANDA_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_PANDA_TMP=$(mktemp -d /private/tmp/mf-panda-state.XXXXXX)
trap 'rm -rf "$MF_PANDA_TMP"' EXIT HUP INT TERM
python3 - "$MF_PANDA_ROOT" "$MF_PANDA_TMP/test.m" <<'PYTEST'
from pathlib import Path
import sys,re
r,out=map(Path,sys.argv[1:]);s=(r/'SmallWindow/Interaction/MFSmallWindowLauncherController.m').read_text()
a=s.index('- (void)refreshOrientationForReason:(NSString *)reason {');b=s.index('\n- (',a+3);refresh=s[a:b]
condition=re.search(r'if \(routeChanged \|\| boundsChanged[^)]*\)',refresh).group(0)
body=(r/'tests/MFLauncherPandaStateTests.m.in').read_text().replace('/* REFRESH_GATE */',condition+' { reconciled=YES; }')
out.write_text(body)
PYTEST
cc -fobjc-arc -Wall -Wextra -Werror -Wno-unused-variable -framework Foundation \
 -I "$MF_PANDA_ROOT/SmallWindow/Interaction" -I "$MF_PANDA_ROOT/SmallWindow/Core" "$MF_PANDA_TMP/test.m" -o "$MF_PANDA_TMP/test"
"$MF_PANDA_TMP/test"
