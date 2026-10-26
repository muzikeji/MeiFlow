#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-live-member-assets.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
python3 - "$MF_ROOT" "$MF_TMP/test.m" <<'PYCODE'
from pathlib import Path
import re,sys
root,out=map(Path,sys.argv[1:]);w=(root/'QuickReply/WeChat/MFWeChatLiveDisplayProducer.m').read_text()
a=w.index('    NSMutableArray<NSDictionary<NSString *, id> *> *values =');b=w.index('    NSString *inventorySelectionToken',a)
wechat=w[a:b]
wechat=re.sub(r'return MFWeChatDisplayProjectionReady\(\s*invalidCandidates, avatarUnavailable, NO\);', 'return nil;', wechat)
wechat=wechat.replace('return NO;', 'return nil;').replace('return;', 'return nil;').replace('if (strongSelf == nil) return nil;', 'if (strongSelf == nil) return;')
q=(root/'QuickReply/App/MFPlatformQuickReplyRuntime.m').read_text();a=q.index('    for (MFPlatformQuickReplySession *session in sessions)',q.index('- (void)publishQQLiveDisplaySessions {'));b=q.index('    uint64_t inventoryRevision = self.qqAdapter.qqDisplayInventoryRevision;',a)
qq=q[a:b]
d=(root/'QuickReply/SpringBoard/MFQuickSessionDockCoordinator.m').read_text();a=d.index('    NSMutableArray<NSDictionary<NSString *, id> *> *accepted =',d.index('- (void)consumeTransportSnapshot:'));b=d.index('    self.liveDisplayChannel =',a)
out.write_text((root/'tests/MFLiveMemberAssetsTests.m.in').read_text().replace('/* WECHAT_LOOP */',wechat).replace('/* QQ_LOOP */',qq).replace('/* DOCK_PROJECTION */',d[a:b]))
PYCODE
cc -fobjc-arc -Wall -Wextra -Werror -framework Foundation -I "$MF_ROOT/QuickReply/Shared" -I "$MF_ROOT/QuickReply/SpringBoard" -I "$MF_ROOT/QuickReply/WeChat" -I "$MF_ROOT/QuickReply/App" -I "$MF_ROOT/QuickReply/Extension" -I "$MF_ROOT/tests/fixtures" \
 "$MF_TMP/test.m" "$MF_ROOT/QuickReply/Shared/MFQuickReplyLiveDisplayState.m" \
 "$MF_ROOT/QuickReply/WeChat/MFWeChatStableSessionPseudonym.m" "$MF_ROOT/QuickReply/WeChat/MFWeChatLiveDisplayItemBuilder.m" \
 "$MF_ROOT/QuickReply/Shared/MFQQBlacklistLivePreview.m" \
 "$MF_ROOT/QuickReply/Shared/MFQuickReplyPlatform.m" -o "$MF_TMP/test"
if [ "$#" -eq 0 ]; then set -- wechat qq mapping; fi
for MF_CASE in "$@"; do "$MF_TMP/test" "$MF_CASE"; done
