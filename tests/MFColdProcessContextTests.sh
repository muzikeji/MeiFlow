#!/bin/sh
set -eu
MF_CONTEXT_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_CONTEXT_TMP=$(mktemp -d /private/tmp/mf-cold-context.XXXXXX)
trap 'rm -rf "$MF_CONTEXT_TMP"' EXIT HUP INT TERM
python3 - "$MF_CONTEXT_ROOT" "$MF_CONTEXT_TMP/test.m" <<'PY'
from pathlib import Path
import sys
r,out=map(Path,sys.argv[1:])
s=(r/'SmallWindow/Scene/MFIOS17SceneSessionProvider.m').read_text()
a=s.index('            id (^executionContextProvider)(void) = [^id{')
b=s.index('} copy];',a)+len('} copy];')
out.write_text((r/'tests/MFColdProcessContextTests.m.in').read_text().replace('/* PROVIDER */',s[a:b]))
PY
cc -fobjc-arc -Wall -Wextra -Werror -framework Foundation "$MF_CONTEXT_TMP/test.m" -o "$MF_CONTEXT_TMP/test"
"$MF_CONTEXT_TMP/test"
