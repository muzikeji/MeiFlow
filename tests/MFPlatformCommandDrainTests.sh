#!/bin/sh
# Actual client command handling; only server IPC/native handlers are controlled.
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-platform-command-drain.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
python3 - "$MF_ROOT" "$MF_TMP/test.m" <<'PYCODE'
from pathlib import Path
import sys
root,out=map(Path,sys.argv[1:])
s=(root/'QuickReply/Shared/MFPlatformQuickReplyTransport.m').read_text()
a=s.index('static void MFPlatformClientFetchCommand(void) {')
b=s.index('static void MFPlatformCommandDarwinCallback',a)
helper=''
h=s.find('static void MFPlatformClientFinishCommand(')
if h>=0: helper=s[h:a]
globals=''
for line in s.splitlines():
 if line.startswith('static ') and ('MFPlatformClientFetchDeferred;' in line or 'MFPlatformClientLastCompletedActivation' in line): globals+=line+'\n'
out.write_text((root/'tests/MFPlatformCommandDrainTests.m.in').read_text().replace('/* PRODUCTION_COMMANDS */','static void MFPlatformClientFetchCommand(void);\n'+globals+helper+s[a:b]))
PYCODE
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation "$MF_TMP/test.m" -o "$MF_TMP/test"
if [ "$#" -eq 0 ]; then set -- activation lookup-superseded lookup-conversion ack-lost; fi
for MF_CASE in "$@"; do "$MF_TMP/test" "$MF_CASE"; done
