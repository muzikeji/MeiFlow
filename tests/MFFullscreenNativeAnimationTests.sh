#!/bin/sh
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
TMP=$(mktemp -d /private/tmp/mf-fullscreen-native-animation.XXXXXX)
trap 'rm -rf "$TMP"' EXIT HUP INT TERM
python3 - "$ROOT" "$TMP/test.m" <<'PY'
from pathlib import Path
import sys
r,out=map(Path,sys.argv[1:])
s=(r/'SmallWindow/Scene/MFWorkspaceHandoffTransaction.m').read_text()
helpers=s[s.index('static NSString *MFHandoffObjectToken'):s.index('static NSDictionary<NSString *, id> *MFHandoffOwnershipSnapshot(')]  # audit R15: the integer reader is gone
a=s.index('- (NSDictionary<NSString *, id> *)prepareNativeFullscreenRequest:')
b=s.index('\n- (BOOL)observeWorkspaceRoute:',a)
t=(r/'SmallWindow/Service/MFSmallWindowService+NativeApplication.inc').read_text()
a2=t.index('- (void)prepareOwnedFullscreenTransitionRequest:');b2=t.index('\n- (BOOL)acceptsNativeApplicationSource:',a2)
out.write_text((r/'tests/MFFullscreenNativeAnimationTests.m.in').read_text().replace('/* HELPERS */',helpers).replace('/* POLICY */',s[a:b]).replace('/* HOST */',t[a2:b2]))
PY
cc -I "$(dirname -- "$0")/fixtures" -fobjc-arc -fblocks -Wall -Wextra -Werror -Wno-unused-function -framework Foundation \
  -I "$ROOT" "$ROOT/Runtime/MFNativeApplicationRouter.m" "$TMP/test.m" -o "$TMP/test"
"$TMP/test"
