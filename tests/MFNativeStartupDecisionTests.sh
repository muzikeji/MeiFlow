#!/bin/sh
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
TMP=$(mktemp -d /private/tmp/mf-startup-decision.XXXXXX)
trap 'rm -rf "$TMP"' EXIT HUP INT TERM
python3 - "$ROOT" "$TMP/test.m" <<'PY'
from pathlib import Path
import sys
root,out=map(Path,sys.argv[1:])
source=(root/'SmallWindow/Scene/MFIOS17SceneSessionProvider.m').read_text()
start=source.index('- (void)recordNativeStartupOutcome:')
end=source.index('\n- (void)appendEvent:',start)
out.write_text((root/'tests/MFNativeStartupDecisionTests.m.in').read_text().replace('/* PRODUCTION */',source[start:end]))
PY
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation -framework CoreGraphics \
    -I "$ROOT" "$TMP/test.m" "$ROOT/Runtime/MFLiveObjects.m" -o "$TMP/test"
"$TMP/test"
