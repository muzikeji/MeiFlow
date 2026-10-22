#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-ack-recovery.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
python3 - "$MF_ROOT" "$MF_TMP/test.m" <<'PYCODE'
from pathlib import Path
import sys
root,out=map(Path,sys.argv[1:]);s=(root/'QuickReply/Shared/MFPlatformQuickReplyTransport.m').read_text()
a=s.index('static void MFPlatformClientFinishCommand(');b=s.index('static void MFPlatformCommandDarwinCallback',a)
globals='\n'.join(line for line in s.splitlines() if line.startswith('static ') and ('MFPlatformClientFetchDeferred;' in line or 'MFPlatformClientLastCompletedActivation' in line))
out.write_text((root/'tests/MFPlatformAcknowledgementTests.m.in').read_text().replace('/* PRODUCTION_COMMANDS */','static void MFPlatformClientFetchCommand(void);\n'+globals+'\n'+s[a:b]))
PYCODE
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation "$MF_TMP/test.m" -o "$MF_TMP/test"
if [ "$#" -eq 0 ]; then set -- activation-loss lookup-loss lookup-reply-loss lookup-permanent-failure negative-loss activation-replay permanent-failure explicit-rejection expired; fi
for MF_CASE in "$@"; do "$MF_TMP/test" "$MF_CASE"; done
