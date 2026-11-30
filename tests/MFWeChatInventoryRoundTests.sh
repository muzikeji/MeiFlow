#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-wechat-inventory-round.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
python3 - "$MF_ROOT" "$MF_TMP/test.m" <<'PYCODE'
from pathlib import Path
import sys
r,out=map(Path,sys.argv[1:]);s=(r/'QuickReply/WeChat/MFWeChatSessionInventory.m').read_text()
a=s.index('- (void)runInventoryAttempt:(NSUInteger)attempt {');b=s.index('    UINavigationController *activationNavigationController',a)
guard=s[a:b];guard=guard[guard.index('{')+1:]
a=s.index('    if (!allContracts) {',b);b=s.index('\n    id context = nil;',a);rejected=s[a:b]
a=s.index('    if (identityMappingComplete && displayProjectionReady) {',s.index('event=rebind-handoff'));b=s.index('\n- (void)scheduleInventoryAttempt:',a)
completed=s[a:b];completed=completed[:completed.rfind('\n}')]
a=s.index('- (void)scheduleInventoryAttempt:(NSUInteger)attempt\n',s.index('- (void)runInventoryAttempt:(NSUInteger)attempt {'));b=s.index('\n@end',a);methods=s[a:b]
# Diagnostics are muted by the fixture; keep its otherwise log-only local consumed.
methods=methods.replace('        strongSelf.pendingRefreshReason = nil;', '        strongSelf.pendingRefreshReason = nil;\n        (void)refreshReason;')
a=s.index('static NSTimeInterval const MFInventoryInitialDelay');b=s.index('\n\n',a);constants=s[a:b]
fixture=(r/'tests/MFWeChatInventoryRoundTests.m.in').read_text()
out.write_text(fixture.replace('/* CONSTANTS */',constants).replace('/* RUN_GUARD */',guard).replace('/* NOT_READY */',rejected).replace('/* RUN_COMPLETION */',completed).replace('/* SCHEDULING */',methods))
PYCODE
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation "$MF_TMP/test.m" -o "$MF_TMP/test"
if [ "$#" -eq 0 ]; then
    set -- old-final startup-overlap coalesced bounded-recovery \
        contact-recovery avatar-recovery launch-deferred launch-fallback launch-event-refresh dock-demand \
        dock-demand-background
fi
for MF_CASE in "$@"; do "$MF_TMP/test" "$MF_CASE"; done
