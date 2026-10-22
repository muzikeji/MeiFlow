#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-command-connection.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
python3 - "$MF_ROOT" "$MF_TMP/test.m" <<'PY'
from pathlib import Path
import sys,os
root,out=map(Path,sys.argv[1:]);source=Path(os.environ.get('MF_COMMAND_SOURCE_ROOT',root))
s=(source/'QuickReply/Shared/MFPlatformQuickReplyTransport.m').read_text()
a=s.index('static void MFPlatformClientFinishCommand(');b=s.index('static void MFPlatformCommandDarwinCallback',a)
globals='\n'.join(line for line in s.splitlines() if line.startswith('static ') and ('MFPlatformClientFetchDeferred;' in line or 'MFPlatformClientLastCompletedActivation' in line))
out.write_text((root/'tests/MFPlatformCommandConnectionTests.m.in').read_text().replace('/* COMMANDS */','static void MFPlatformClientFetchCommand(void);\n'+globals+'\n'+s[a:b]))
PY
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation "$MF_TMP/test.m" -o "$MF_TMP/test"
if [ "$#" -eq 0 ]; then set -- before-activation before-lookup during-activation during-lookup expired-activation expired-lookup current; fi
for MF_CASE in "$@"; do "$MF_TMP/test" "$MF_CASE"; done
