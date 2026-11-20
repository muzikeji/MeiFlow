#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-qq-visible.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
python3 - "$MF_ROOT" "$MF_TMP/test.m" <<'PYCODE'
from pathlib import Path
import sys
root,out=map(Path,sys.argv[1:]);s=(root/'QuickReply/App/MFPlatformQuickReplyRuntime.m').read_text()
# Audit D6: the visible-controller helper lives in the runtime's private header,
# the chat-controller predicate stays in the runtime unit.
priv=(root/'QuickReply/App/MFPlatformQuickReplyRuntime+Private.h').read_text()
a=priv.index('static inline UIViewController *MFObservedCurrentVisibleController(void) {');b=priv.index('static inline UIImage *MFObservedQQShownImageForView',a);helpers=priv[a:b]
a=s.index('static BOOL MFObservedQQChatControllerIsCurrentVisible(');b=s.index('\n}\n',a)+3;helpers+=s[a:b]
value_probe=(root/'QuickReply/App/MFQuickReplyRuntimeValues.m').read_text()
value_probe='\n'.join([
    value_probe[value_probe.index('BOOL MFQuickReplyIdentityComponentIsValid'):value_probe.index('BOOL MFQuickReplyAvatarImageHasVisualDetail')]
])
helpers=value_probe+helpers
shared=root/'QuickReply/Shared/MFQuickReplyVisibleSurface.m'
if shared.exists():
 common=shared.read_text()
 host=(root/'Runtime/MFSceneHostSelection.h').read_text().replace('#import <UIKit/UIKit.h>', '')
 common=common.replace('#import "../Runtime/MFSceneHostSelection.h"', host)
 helpers=host+common[common.index('UIViewController *MFQuickReplyCurrentVisibleController'):]+helpers
# Before the fix the existing helper is unused by the QQ predicate. Keep the
# baseline compilable so the behavioral assertion, not a warning, fails.
helpers=helpers.replace('static inline UIViewController *MFObservedCurrentVisibleController', 'static inline __attribute__((unused)) UIViewController *MFObservedCurrentVisibleController')
a=s.index('    UINavigationController *selectedNavigation =',s.index('- (void)publishQQLiveDisplaySessions {'));b=s.index('    BOOL c2cRouteCapabilityReady =',a);predicate=s[a:b]
a=s.index('        BOOL selected = selectedRouteKeyReady',b);b=s.index('        BOOL c2cActivationAvailable',a);predicate+=s[a:b]
p=(root/'QuickReply/App/MFQuickReplyActivationPipeline.inc').read_text();a=p.index('- (void)completePendingActivationWithIdentity:');b=p.index('\n- (',a+2)
entryStart=p.index('        UIViewController *currentController = MFObservedCurrentVisibleController();')
entryEnd=p.index('        globalDockNavigation = navigation;',entryStart)
entry=p[entryStart:entryEnd]
da=p.index('    } else {\n        if (self.pendingActivationAck != nil ||',p.index('- (void)activateOpaqueHandle:'))+len('    } else {\n')
db=p.index('        MFVerboseLog(@"[MeiFlow] platform-quick-reply-adapter event=douyin-global-route-selected',da)
douyinEntry=p[da:db]
out.write_text((root/'tests/MFQQVisibleConversationTests.m.in').read_text().replace('/* VISIBILITY_HELPERS */',helpers).replace('/* SELECTION_PREDICATE */',predicate).replace('/* NATIVE_SETTLE */',p[a:b]).replace('/* CURRENT_REQUEST_CONFIRMATION */',entry).replace('/* DOUYIN_CURRENT_CONFIRMATION */',douyinEntry))
PYCODE
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation -I "$MF_ROOT/tests/fixtures" -I "$MF_ROOT/QuickReply/App" "$MF_TMP/test.m" -o "$MF_TMP/test"
if [ "$#" -eq 0 ]; then set -- publication settle activation-entry rootless-window multi-scene-ambiguous douyin-entry douyin-settle qq-container-settle my-computer; fi
for MF_CASE in "$@"; do "$MF_TMP/test" "$MF_CASE"; done
