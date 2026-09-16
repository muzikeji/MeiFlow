#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-blacklist-restore.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
python3 - "$MF_ROOT" "$MF_TMP/test.m" <<'PYCODE'
from pathlib import Path
import re,sys
r,out=map(Path,sys.argv[1:]);s=(r/'prefs/MFConversationBlacklistPlatformsController.m').read_text()
a=s.index('- (void)tableView:(UITableView *)tableView');b=s.index('\n@end',a);selection=s[a:b]
helper=''
needle='- (void)presentBlacklistRestoreFailure'
if needle in s:
 a=s.index(needle);b=s.index('\n- (',a+2);helper=s[a:b]
constants=[]
for name in ['MFConversationBlacklistPlatformBundleProperty','MFConversationBlacklistHandleProperty','MFConversationBlacklistPseudonymProperty','MFConversationBlacklistRestoreAllProperty']:
 constants.append(re.search(r'static NSString \* const '+name+r'\s*=\s*@"[^"]+";',s).group(0))
fixture=(r/'tests/MFBlacklistRestoreInteractionTests.m.in').read_text()
out.write_text(fixture.replace('/* CONSTANTS */','\n'.join(constants)).replace('/* SELECTION */',helper+selection))
PYCODE
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation "$MF_TMP/test.m" -o "$MF_TMP/test"
if [ "$#" -eq 0 ]; then set -- wechat-all-failure qq-all-failure live-all-missing-key live-one-failure douyin-all-failure douyin-one-failure live-all-success live-one-success douyin-all-success douyin-one-success; fi
for MF_CASE in "$@"; do "$MF_TMP/test" "$MF_CASE"; done
