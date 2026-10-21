#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-lock-callback.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
python3 - "$MF_ROOT" "$MF_TMP/test.m" <<'PY'
from pathlib import Path
import sys
r,out=map(Path,sys.argv[1:]);s=(r/'SmallWindow/Service/MFSmallWindowService+LockRecovery.inc').read_text()
a=s.index('    self.routingComponent.lockStateRecoveryInFlight = YES;',s.index('- (void)attemptLockStateRecoveryForSequence:'));b=s.index('\n- (BOOL)thawLockStateRecoveryVisualForWorker:',a)
start=s[a:b];start=start[:start.rfind('\n}')]
a=s.index('    if (rebindError == nil && sameIdentityAfter && attempt < 6)');b=s.index('    NSLog(',a);retry=s[a:b]
a=s.index('- (void)clearLockStateRecoveryWitness {');clear=s[a:]
out.write_text((r/'tests/MFLockRecoveryCallbackLifetimeTests.m.in').read_text().replace('/* START */',start).replace('/* RETRY */',retry).replace('/* CLEAR */',clear))
PY
cc -I "$(dirname -- "$0")/fixtures" -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation "$MF_TMP/test.m" -o "$MF_TMP/test"
if [ "$#" -eq 0 ]; then set -- stale-rebind stale-readiness idle-completion current current-retry duplicate-completion; fi
for MF_CASE in "$@"; do "$MF_TMP/test" "$MF_CASE"; done
