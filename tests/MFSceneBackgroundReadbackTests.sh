#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-background-readback.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
python3 - "$MF_ROOT" "$MF_TMP/test.m" <<'PYCODE'
from pathlib import Path
import os,sys
r,out=map(Path,sys.argv[1:])
p=Path(os.environ.get('MF_BACKGROUND_SOURCE',str(r/'SmallWindow/Scene/MFSceneSystemBackgroundTransition.m')))
s=p.read_text()
s='\n'.join(x for x in s.splitlines() if not x.startswith('#import "') and x!='#import <UIKit/UIKit.h>')
out.write_text((r/'tests/MFSceneBackgroundReadbackTests.m.in').read_text().replace('/* PRODUCTION */',s))
PYCODE
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation \
 -I "$MF_ROOT" "$MF_TMP/test.m" -o "$MF_TMP/test"
if [ "$#" -eq 0 ]; then
 set -- normal observed-background copied-display pending-lifecycle \
   lifecycle-timeout identity-before identity-during still-foreground \
   exception diagnostic-unverified
fi
for MF_CASE in "$@"; do "$MF_TMP/test" "$MF_CASE"; done
