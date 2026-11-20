#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-cached-avatar.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
python3 - "$MF_ROOT" "$MF_TMP/test.m" <<'PYCODE'
from pathlib import Path
import os,sys
r,out=map(Path,sys.argv[1:]);src=Path(os.environ.get('MF_AVATAR_SOURCE_ROOT',r))
s=(src/'QuickReply/App/MFQuickReplyAvatarPipeline.inc').read_text()
a=s.index('- (void)enqueueAvatarLoadForSession:');b=s.index('- (void)drainAvatarLoadQueue',a)
c=s.index('    MFObservedAvatarCaptureHandler handler =',s.index('- (void)startDouyinNativeAvatarLoadForSession:'))
d=s.index('\n    [[MFPlatformQuickReplyHookCoordinator sharedCoordinator]',c)
e=s.index('static NSString *MFQuickReplyAvatarSourceKey(');f=s.index('- (void)enqueueAvatarLoadForSession:',e)
out.write_text((r/'tests/MFDouyinCachedAvatarTests.m.in').read_text().replace('/* SCHEDULE */',s[e:f]).replace('/* ENQUEUE */',s[a:b]).replace('/* NATIVE_CALLBACK */',s[c:d]))
PYCODE
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation "$MF_TMP/test.m" -o "$MF_TMP/test"
if [ "$#" -eq 0 ]; then set -- cached-url cached-no-url no-url-no-cell duplicate queued-active native-callback default-image retired-callback old-generation changed-avatar same-avatar restored-without-source refresh-failed; fi
for MF_CASE in "$@"; do "$MF_TMP/test" "$MF_CASE"; done
