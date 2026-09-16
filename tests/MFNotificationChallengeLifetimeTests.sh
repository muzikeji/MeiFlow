#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-challenge-lifetime.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
python3 - "$MF_ROOT" "$MF_TMP/test.m" <<'PYCODE'
from pathlib import Path
import sys
r,out=map(Path,sys.argv[1:]);s=(r/'SmallWindow/Interaction/MFNotificationSmallWindowController.m').read_text()
a=s.index('- (void)observePublishedBulletin:');b=s.index('    if ([sectionIdentifier isEqualToString:\n            MFNotificationDouyinBundleIdentifier])',a)
background=s[a:b]+'}\n'
a=s.index('- (BOOL)handleBannerTransitionForRequestPresenter:');b=s.index('\n@end',a)
out.write_text((r/'tests/MFNotificationChallengeLifetimeTests.m.in').read_text().replace('/* BACKGROUND_OBSERVATION */',background).replace('/* BANNER_ADMISSION */',s[a:b]))
PYCODE
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation \
 -I "$MF_ROOT/SmallWindow/Interaction" -I "$MF_ROOT/QuickReply" -I "$MF_ROOT/SmallWindow/Core" "$MF_TMP/test.m" \
 "$MF_ROOT/QuickReply/MFNotificationUnreadQueue.m" "$MF_ROOT/QuickReply/MFQuickReplyPlatform.m" "$MF_ROOT/QuickReply/MFQuickReplyTransport.m" \
 "$MF_ROOT/QuickReply/MFQuickReplyLiveDisplayState.m" "$MF_ROOT/QuickReply/MFQQBlacklistLivePreview.m" \
 "$MF_ROOT/QuickReply/MFPlatformQuickReplyTransport.m" "$MF_ROOT/QuickReply/MFQuickReplyDockPreferences.m" \
 "$MF_ROOT/QuickReply/MFQuickReplySpringBoardStore.m" -o "$MF_TMP/test"
if [ "$#" -eq 0 ]; then set -- busy unavailable foreground-rejected terminal stale-terminal accepted; fi
for MF_CASE in "$@"; do "$MF_TMP/test" "$MF_CASE"; done
