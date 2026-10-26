#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-close-deadline.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
python3 - "$MF_ROOT" "$MF_TMP/test.m" <<'PY'
from pathlib import Path
import sys
r,out=map(Path,sys.argv[1:]);s=(r/'SmallWindow/Service/MFSmallWindowBundleSession+Close.inc').read_text();a=s.index('- (void)beginKeepAliveCloseForCoordinator:');b=s.index('    NSString *bundleIdentifier =',a)
out.write_text((r/'tests/MFCloseVisualDeadlineTests.m.in').read_text().replace('/* PREFIX */',s[a:b]+'    self.nativeCleanupCount++;\n}\n'))
PY
cc -I "$(dirname -- "$0")/fixtures" -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation "$MF_TMP/test.m" -o "$MF_TMP/test"
"$MF_TMP/test"
