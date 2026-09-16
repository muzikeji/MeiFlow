#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-launcher-sync.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
python3 - "$MF_ROOT" "$MF_TMP/test.m" <<'PY'
from pathlib import Path
import sys
r,out=map(Path,sys.argv[1:]);s=(r/'SmallWindow/Interaction/MFSmallWindowLauncherController.m').read_text()
methods=[]
for name in ['- (void)synchronizeLandscapeRailCatalog {','- (void)rebuildLandscapeRailButtons {','- (void)landscapeRailButtonTapped:']:
 a=s.index(name,s.index('@implementation MFSmallWindowLauncherController'));b=s.index('\n- (',a+2);methods.append(s[a:b])
out.write_text((r/'tests/MFLauncherCatalogSynchronizationTests.m.in').read_text().replace('/* METHODS */','\n'.join(methods)))
PY
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation -framework CoreGraphics "$MF_TMP/test.m" -o "$MF_TMP/test"
"$MF_TMP/test"
