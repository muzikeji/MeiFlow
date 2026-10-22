#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-wechat-selection-recovery.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
python3 - "$MF_ROOT" "$MF_TMP/test.m" <<'PY'
from pathlib import Path
import sys
r,out=map(Path,sys.argv[1:]);s=(r/'QuickReply/WeChat/MFWeChatLiveDisplayProducer.m').read_text()
a=s.index('- (void)drainSelectionDelta {');b=s.index('\n@end',a)
gs=s.index('    if (self.lastPublicationConfirmed &&')+len('    if (');ge=s.index(') {',gs);gate=s[gs:ge]
fixture=(r/'tests/MFWeChatSelectionRecoveryTests.m.in').read_text()
connection='- (void)clientConnectionDidChange:(NSNotification*)notification {(void)notification;}'
if '- (void)clientConnectionDidChange:' in s:
 ca=s.index('- (void)clientConnectionDidChange:');cb=s.index('\n}\n',ca)+3;connection=s[ca:cb]
out.write_text(fixture.replace('/* SELECTION_METHODS */',s[a:b]).replace('/* DEDUP_GATE */',gate).replace('/* CONNECTION_CHANGED */',connection))
PY
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation \
    -I "$MF_ROOT/QuickReply/Shared" -I "$MF_ROOT/QuickReply/SpringBoard" -I "$MF_ROOT/QuickReply/WeChat" -I "$MF_ROOT/QuickReply/App" -I "$MF_ROOT/QuickReply/Extension" "$MF_TMP/test.m" \
    "$MF_ROOT/QuickReply/Shared/MFQuickReplyLiveDisplayState.m" -o "$MF_TMP/test"
"$MF_TMP/test"
