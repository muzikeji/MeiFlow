#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-blacklist-preview-refresh.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
python3 - "$MF_ROOT" "$MF_TMP/test.m" <<'PYCODE'
from pathlib import Path
import re,sys
r,out=map(Path,sys.argv[1:]);s=(r/'prefs/MFConversationBlacklistPlatformsController.m').read_text()
a=s.index('- (void)viewWillAppear:');b=s.index('\n@end',a);methods=s[a:b]
a=s.index('    MFQuickReplyPseudonymPreferences *preferences =',s.index('- (NSArray *)specifiers'))
b=s.index('\n}\n',a);render=s[a:b]
constants=[]
for name in ['MFConversationBlacklistPlatformBundleProperty','MFConversationBlacklistPseudonymProperty','MFConversationBlacklistRestoreAllProperty']:
 constants.append(re.search(r'static NSString \* const '+name+r'\s*=\s*@"[^"]+";',s).group(0))
helper=''
needle='static NSArray<NSDictionary<NSString *, id> *> *MFLivePreviewItemsForBlacklist('
if needle in s:
 a=s.index(needle);b=s.index('\n}\n',a)+3;helper=s[a:b]
fixture=(r/'tests/MFBlacklistPreviewRefreshTests.m.in').read_text()
out.write_text(fixture.replace('/* CONSTANTS */','\n'.join(constants)).replace('/* FILTER */',helper).replace('/* LIVE_RENDER */',render).replace('/* METHODS */',methods))
PYCODE
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation -I "$MF_ROOT/QuickReply/Shared" -I "$MF_ROOT/QuickReply/SpringBoard" -I "$MF_ROOT/QuickReply/WeChat" -I "$MF_ROOT/QuickReply/App" -I "$MF_ROOT/QuickReply/Extension" \
 "$MF_TMP/test.m" "$MF_ROOT/QuickReply/Shared/MFQQBlacklistLivePreview.m" \
 "$MF_ROOT/QuickReply/Shared/MFQuickReplyPlatform.m" -o "$MF_TMP/test"
if [ "$#" -eq 0 ]; then set -- current reappear restore-one restore-all added-member key-change empty-key scope-change reload-reentry unavailable cached-membership; fi
for MF_CASE in "$@"; do "$MF_TMP/test" "$MF_CASE"; done
