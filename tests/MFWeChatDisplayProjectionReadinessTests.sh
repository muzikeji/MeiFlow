#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-wechat-display-readiness.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
python3 - "$MF_ROOT" "$MF_TMP/test.m" <<'PYCODE'
from pathlib import Path
import sys
root,out=map(Path,sys.argv[1:])
source=(root/'QuickReply/WeChat/MFWeChatLiveDisplayProducer.m').read_text()
needle='static BOOL MFWeChatDisplayProjectionReady('
start=source.index(needle)
end=source.index('\n}\n',start)+3
required=(
    'return MFWeChatDisplayProjectionReady(\n                invalidCandidates, avatarUnavailable, NO);',
    'return MFWeChatDisplayProjectionReady(\n                invalidCandidates, avatarUnavailable, YES);',
    'return MFWeChatDisplayProjectionReady(\n        invalidCandidates, avatarUnavailable, submitted);',
    '@"avatarData": avatarData ?: [NSData data]',
)
for fragment in required:
    if fragment not in source:
        raise SystemExit('producer does not consume display readiness policy: '+fragment)
fixture=(root/'tests/MFWeChatDisplayProjectionReadinessTests.m.in').read_text()
out.write_text(fixture.replace('/* READINESS_HELPER */',source[start:end]))
PYCODE
cc -fobjc-arc -Wall -Wextra -Werror -framework Foundation \
    "$MF_TMP/test.m" -o "$MF_TMP/test"
"$MF_TMP/test"
