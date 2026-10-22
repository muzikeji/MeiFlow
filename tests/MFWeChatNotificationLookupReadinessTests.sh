#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-wechat-lookup-readiness.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
python3 - "$MF_ROOT" "$MF_TMP/test.m" <<'PYCODE'
from pathlib import Path
import sys
root,out=map(Path,sys.argv[1:])
source=(root/'QuickReply/WeChat/MFWeChatLiveDisplayProducer.m').read_text()
needle='static NSString *MFWeChatNotificationIdentityEmptyReason('
start=source.index(needle)
end=source.index('\n}\n',start)+3
handler_start=source.index('setClientNotificationIdentityHandler:^(')
handler_end=source.index('            }];',handler_start)
handler=source[handler_start:handler_end]
required=(
    'completion(nil, MFWeChatNotificationIdentityEmptyReason('
    'strongSelf.publishInFlight'
    'strongSelf.lastPublicationConfirmed,'
    'strongSelf.lastPublishedInventoryAvailable'
)
for fragment in required:
    if fragment not in handler:
        raise SystemExit('production notification handler does not consume readiness policy: '+fragment)
fixture=(root/'tests/MFWeChatNotificationLookupReadinessTests.m.in').read_text()
out.write_text(fixture.replace('/* READINESS_HELPER */',source[start:end]))
PYCODE
cc -fobjc-arc -Wall -Wextra -Werror -framework Foundation \
    "$MF_TMP/test.m" -o "$MF_TMP/test"
"$MF_TMP/test"
