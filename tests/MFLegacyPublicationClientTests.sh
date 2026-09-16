#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-legacy-client.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
python3 - "$MF_ROOT" "$MF_TMP/test.m" <<'PY'
from pathlib import Path
import os,sys
r,out=map(Path,sys.argv[1:]);source=Path(os.environ.get('MF_LEGACY_CLIENT_SOURCE_ROOT',r))
s=(source/'QuickReply/MFPlatformQuickReplyTransport.m').read_text()
a=s.index('static void MFPlatformClientPublishRecordsAttempt(',s.index('static void MFPlatformClientPrepareHandshakeAttempt(NSUInteger attempt) {'));b=s.index('static NSDictionary *MFPlatformClientAuthenticatedRequest(NSString *op,',a)
attempt=s[a:b]
a=s.index('+ (BOOL)publishClientRecords:');b=s.index('\n+ (BOOL)publishLiveDisplayItems:',a);publish=s[a:b]
counter='\n'.join(line for line in s.splitlines() if line.startswith('static uint64_t MFPlatformClientLegacyPublicationRevision;'))
out.write_text((r/'tests/MFLegacyPublicationClientTests.m.in').read_text().replace('/* ATTEMPT */',counter+'\n'+attempt).replace('/* PUBLISH */',publish))
PY
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation "$MF_TMP/test.m" -o "$MF_TMP/test"
if [ "$#" -eq 0 ]; then set -- retry exhausted; fi
for MF_CASE in "$@"; do "$MF_TMP/test" "$MF_CASE"; done
