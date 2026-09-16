#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-douyin-publication.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
python3 - "$MF_ROOT" "$MF_TMP/test.m" <<'PYCODE'
from pathlib import Path
import sys,os
root,out=map(Path,sys.argv[1:]);source=Path(os.environ.get('MF_DOUYIN_SOURCE_ROOT',root));s=(source/'QuickReply/MFPlatformQuickReplyRuntime.m').read_text()
a=s.index('- (void)publishSessions {');b=s.index('#include "MFQuickReplyActivationPipeline.inc"',a)
activation=(source/'QuickReply/MFQuickReplyActivationPipeline.inc').read_text();aa=activation.index('    MFPlatformQuickReplySession *session =',activation.index('- (void)activateOpaqueHandle:'));ab=activation.index('    UINavigationController *globalDockNavigation',aa)
adapter=(source/'QuickReply/MFDouyinQuickReplyAdapter.inc').read_text();pa=adapter.index('    if (requireCompleteInventory) {',adapter.index('    NSUInteger prunedMissingSessions ='));pb=adapter.index('        NSLog(',pa);pruning=adapter[pa:pb]+'    }\n'
unread=(source/'QuickReply/MFQuickReplyUnreadPipeline.inc').read_text();ua=unread.index('- (void)publishUnreadChanges:');da=unread.rfind('            if (session.opaqueHandle.length > 0',0,ua);db=unread.index('\n        }',da)
va=adapter.index('        MFPlatformQuickReplySession *observedSession =');vb=adapter.index('        NSLog(',va)
connection='- (void)clientConnectionDidChange:(NSNotification*)notification {(void)notification;}'
if '- (void)clientConnectionDidChange:' in s:
 ca=s.index('- (void)clientConnectionDidChange:');cb=s.index('\n}\n',ca)+3;connection=s[ca:cb]
sa=activation.index('        MFPlatformQuickReplySession *session =',activation.index('    if (success) {'));sb=activation.index('        __weak typeof(self)',sa)
out.write_text((root/'tests/MFDouyinPublicationLifecycleTests.m.in').read_text().replace('/* PUBLISH_METHOD */',s[a:b]).replace('/* ACTIVATION_ADMISSION */',activation[aa:ab]).replace('/* NATIVE_PRUNING */',pruning).replace('/* UNREAD_METHODS */',unread[ua:]).replace('/* CHANGE_DETECTION */',unread[da:db]).replace('/* VISIBLE_READ */',adapter[va:vb]).replace('/* CONNECTION_CHANGED */',connection).replace('/* SETTLED_NATIVE_READ */',activation[sa:sb]))
PYCODE
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation "$MF_TMP/test.m" -o "$MF_TMP/test"
if [ "$#" -eq 0 ]; then set -- cached-avatar-refresh cached-avatar-flight uncertain-revert retired-activation late-mapping full-then-delta delta-then-full native-read-during-delta dedup-after-delta full-failure-delta-recovery native-read-during-full reconnect-cache reconnect-old-mapping same-selected-visible-read initial-connection-flight same-selected-unchanged settled-selection-no-duplicate; fi
for MF_CASE in "$@"; do "$MF_TMP/test" "$MF_CASE"; done
