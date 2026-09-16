#!/bin/sh
set -eu
MF_PANDA_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_PANDA_TMP=$(mktemp -d /private/tmp/mf-panda-state.XXXXXX)
trap 'rm -rf "$MF_PANDA_TMP"' EXIT HUP INT TERM
python3 - "$MF_PANDA_ROOT" "$MF_PANDA_TMP/test.m" <<'PYTEST'
from pathlib import Path
import sys,re
r,out=map(Path,sys.argv[1:]);s=(r/'SmallWindow/Interaction/MFSmallWindowLauncherController.m').read_text()
a=s.index('- (MFSmallWindowLauncherWindowLevelState)launcherWindowLevelState {');b=s.index('\n- (',a+3);state=s[a:b]
a=s.index('- (void)refreshOrientationForReason:(NSString *)reason {');b=s.index('\n- (',a+3);refresh=s[a:b]
condition=re.search(r'if \(routeChanged \|\| boundsChanged[^)]*\)',refresh).group(0)
body=(r/'tests/MFLauncherPandaStateTests.m.in').read_text().replace('/* STATE */',state).replace('/* REFRESH_GATE */',condition+' { reconciled=YES; }')
out.write_text(body)
PYTEST
cc -fobjc-arc -Wall -Wextra -Werror -Wno-unused-variable -framework Foundation \
 -I "$MF_PANDA_ROOT/SmallWindow/Interaction" -I "$MF_PANDA_ROOT/SmallWindow/Core" "$MF_PANDA_TMP/test.m" -o "$MF_PANDA_TMP/test"
"$MF_PANDA_TMP/test"
