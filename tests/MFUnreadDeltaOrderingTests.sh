#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-unread-delta-ordering.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
python3 - "$MF_ROOT" "$MF_TMP/test.m" <<'PY'
from pathlib import Path
import sys
r,out=map(Path,sys.argv[1:]);s=(r/'QuickReply/App/MFQuickReplyUnreadPipeline.inc').read_text();a=s.index('- (void)publishUnreadChanges:');body=s[a:]
if '- (void)scheduleUnreadDeltaRetry' not in body:body+='\n- (void)scheduleUnreadDeltaRetry {}\n'
a=s.rfind('            if (session.opaqueHandle.length > 0',0,a);b=s.index('\n        }',a)
fixture=(r/'tests/MFUnreadDeltaOrderingTests.m.in').read_text();out.write_text(fixture.replace('/* CHANGE_DETECTION */',s[a:b]).replace('/* PUBLICATION_METHODS */',body))
PY
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation "$MF_TMP/test.m" -o "$MF_TMP/test"
if [ "$#" -gt 0 ]; then "$MF_TMP/test" "$1"; else
 for MF_CASE in revert-during-flight ack-loss replaced-session rebound-handle bounded-failure local-rejection success; do "$MF_TMP/test" "$MF_CASE"; done
fi
