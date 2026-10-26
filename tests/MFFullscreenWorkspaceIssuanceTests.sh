#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-fullscreen-issuance.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
python3 - "$MF_ROOT" "$MF_TMP/test.m" <<'PYCODE'
from pathlib import Path
import sys
r,out=map(Path,sys.argv[1:])
s=(r/'SmallWindow/Service/MFSmallWindowBundleSession+FullscreenHandoff.inc').read_text()
a=s.index('    [transaction markRequestIssued];');b=s.index('\n- (BOOL)yieldFullscreenCanvasWithEvidence:',a)
submission=s[a:b];submission=submission[:submission.rfind('\n}')]
poll=s[b:].strip()
ctx=(r/'SmallWindow/Core/MFSmallWindowSessionContext.m').read_text()
selector='- (void)setActiveWorkspaceHandoff:'
setter=''
if selector in ctx:
 a=ctx.index(selector);b=ctx.index('\n- (',a+2);setter=ctx[a:b]
fixture=(r/'tests/MFFullscreenWorkspaceIssuanceTests.m.in').read_text()
out.write_text(fixture.replace('/* SUBMISSION */',submission).replace('/* POLL */',poll).replace('/* HANDOFF_SETTER */',setter))
PYCODE
cc -I "$(dirname -- "$0")/fixtures" -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation \
 -I "$MF_ROOT/SmallWindow/Core" "$MF_TMP/test.m" \
 "$MF_ROOT/SmallWindow/Core/MFSmallWindowWorkspaceIssuanceGate.m" \
 "$MF_ROOT/SmallWindow/Core/MFSmallWindowSurfaceLease.c" -o "$MF_TMP/test"
if [ "$#" -eq 0 ]; then set -- current cleared same-assignment replacement deadline adopted adopted-relayout recover-underlay recover-foreign issued-late-return adopted-source-only adopted-target-only target-wait target-deadline early-yield; fi
for MF_CASE in "$@"; do "$MF_TMP/test" "$MF_CASE"; done
