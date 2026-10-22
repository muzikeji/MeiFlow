#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-connection-recovery.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
python3 - "$MF_ROOT" "$MF_TMP/test.m" <<'PYCODE'
from pathlib import Path
import sys,os
r,out=map(Path,sys.argv[1:]);source=Path(os.environ.get('MF_CONNECTION_SOURCE_ROOT',r));s=(source/'QuickReply/Shared/MFPlatformQuickReplyTransport.m').read_text()
a=s.index('static BOOL MFPlatformClientHandshake(void) {');b=s.index('static void MFPlatformClientPublishLiveDisplayAttempt(',a)
handshake=s[a:b]
a=s.index('static void MFPlatformClientFinishCommand(');b=s.index('static void MFPlatformCommandDarwinCallback',a);commands=s[a:b]
globals='\n'.join(line for line in s.splitlines() if line.startswith('static ') and any(x in line for x in ['MFPlatformClientFetchDeferred;', 'MFPlatformClientLastCompletedActivation', 'MFPlatformClientLastEstablishedServerNonce;', 'MFPlatformClientRevalidationInFlight;']))
needle='+ (void)revalidateClientConnection:'
if needle in s:
 a=s.index(needle);b=s.index('\n}\n',a)+3;revalidate=s[a:b]
else:
 revalidate='+ (void)revalidateClientConnection:(NSNotification*)notification { (void)notification; dispatch_async(MFPlatformClientQueue, ^{ MFPlatformClientPrepareHandshakeAttempt(0); }); }'
registration=''
if '+ (void)observeClientConnectionChangesForObserver:' in s:
 a=s.index('+ (void)observeClientConnectionChangesForObserver:');b=s.index('\n}\n',a)+3;registration=s[a:b]
ready=''
if 'static void MFPlatformServerReadyDarwinCallback(' in s:
 a=s.index('static void MFPlatformServerReadyDarwinCallback(');b=s.index('static BOOL MFPlatformHelloRequestIsValid',a);ready=s[a:b]
aa=s.index('static NSDictionary *MFPlatformClientAuthenticatedRequest(NSString *op,');ab=s.index('\n}\n',aa)+3
out.write_text((r/'tests/MFPlatformConnectionRecoveryTests.m.in').read_text().replace('/* PRODUCTION_HANDSHAKE */',globals+'\n'+handshake).replace('/* AUTHENTICATED_REQUEST */',s[aa:ab]).replace('/* REVALIDATE_METHOD */',registration+'\n'+revalidate).replace('/* PRODUCTION_COMMANDS */',commands+'\n'+ready))
PYCODE
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation "$MF_TMP/test.m" -o "$MF_TMP/test"
if [ "$#" -eq 0 ]; then set -- same-server fetch-invalid active-command bounded-offline restart-event observer-wiring revalidation-preserves-auth; fi
for MF_CASE in "$@"; do "$MF_TMP/test" "$MF_CASE"; done
