#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-wechat-binding-refresh.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
python3 - "$MF_ROOT" "$MF_TMP/test.m" <<'PYCODE'
from pathlib import Path
import sys
r,out=map(Path,sys.argv[1:]);s=(r/'QuickReply/WeChat/MFWeChatLiveDisplayProducer.m').read_text()
a=s.index('    if (self.lastPublicationConfirmed &&');b=s.index('\n- (void)drainPendingInventory',a)
body=s[a:b];body=body[:body.rfind('\n}')]
a=s.index('        commandHandler:^(NSString *opaqueHandle,')
b=s.index('    }];',a)
command=s[a:b].replace('        commandHandler:','',1)+'    }'
helper=''
needle='static NSDictionary<NSString *, id> *MFWeChatLiveContactsByHandle('
if needle in s:
 a=s.index(needle);b=s.index('\n}\n',a)+3;helper=s[a:b]
needle='static BOOL MFWeChatDisplayProjectionReady('
if needle in s:
 a=s.index(needle);b=s.index('\n}\n',a)+3;helper=s[a:b]+'\n'+helper
out.write_text((r/'tests/MFWeChatBindingRefreshTests.m.in').read_text().replace('/* HELPER */',helper).replace('/* PUBLICATION_TAIL */',body).replace('/* COMMAND */',command))
PYCODE
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation \
 -I "$MF_ROOT/QuickReply/Shared" -I "$MF_ROOT/QuickReply/SpringBoard" -I "$MF_ROOT/QuickReply/WeChat" -I "$MF_ROOT/QuickReply/App" -I "$MF_ROOT/QuickReply/Extension" "$MF_TMP/test.m" \
 "$MF_ROOT/QuickReply/Shared/MFQuickReplyLiveDisplayState.m" -o "$MF_TMP/test"
if [ "$#" -eq 0 ]; then set -- contact manager metadata-only changed-display unconfirmed; fi
for MF_CASE in "$@"; do "$MF_TMP/test" "$MF_CASE"; done
