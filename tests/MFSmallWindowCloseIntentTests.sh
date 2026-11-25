#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-close-intents.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
python3 - "$MF_ROOT" "$MF_TMP/test.m" <<'PY'
from pathlib import Path
import sys
r,out=map(Path,sys.argv[1:]);router=(r/'SmallWindow/Service/MFSmallWindowService+Router.inc').read_text()
def method(selector):
 a=router.index(selector);b=router.find('\n- (',a+2);return router[a:b if b>=0 else len(router)]
a=router.index('     notificationRequestIdentifier:(NSString *)requestIdentifier {',router.index('- (void)routeOpenBundleIdentifier:'));a=router.index('    if (bundleIdentifier.length',a);b=router.index('    NSString *frontmostBundleIdentifier =',a)
# Audit D1: the root close is the base slice's method, the worker close overrides it; the stub keeps both behind its routerMode flag.
close=(r/'SmallWindow/Service/MFSmallWindowService+Close.inc').read_text();ca=close.index('- (void)closeActiveWindowWithReason:');ha=close.index('    if (![NSThread isMainThread])',ca);hb=close.index('        return;\n    }\n',ha)+len('        return;\n    }\n');rb=close.index('\n}\n',hb);rootBody=close[hb:rb+1]
admission=close[ha:hb]+'    if (self.routerMode) {\n'+''.join(('    '+l if l else l)+'\n' for l in rootBody.rstrip('\n').split('\n'))+'        return;\n    }\n'
methods='\n'.join(method(s) for s in ['- (MFSmallWindowPendingOpenRequest *)fullscreenShrinkPendingRequestForBundleIdentifier:', '- (void)supersedePendingOpenContinuationsWithReason:','- (void)requestCloseWorker:','- (void)enqueueCloseForRecord:','- (BOOL)beginNextPendingRouterClose','- (void)drainPendingRouterRequest','- (BOOL)enqueueLatestPendingOpenRequest:'])
s=(r/'tests/MFSmallWindowCloseIntentTests.m.in').read_text().replace('/* OPEN_ADMISSION */',router[a:b]).replace('/* CLOSE_ADMISSION */',admission).replace('/* ROUTER_METHODS */',methods);ctx=(r/'SmallWindow/Core/MFSmallWindowSessionContext.m').read_text();a=ctx.index('- (void)cancelPendingWorkspaceRestorationWithReason:');b=ctx.index('\n- (',a+2)
out.write_text(s.replace('/* CONTEXT_CANCELLATION */',ctx[a:b]))
PY
cc -I "$(dirname -- "$0")/fixtures" -fobjc-arc -fblocks -Wall -Wextra -Werror -Wno-unused-function -framework Foundation \
 -I "$MF_ROOT/SmallWindow/Core" "$MF_TMP/test.m" \
 "$MF_ROOT/SmallWindow/Core/MFSmallWindowWorkspaceIssuanceGate.m" \
 "$MF_ROOT/SmallWindow/Core/MFSmallWindowRequest.m" \
 "$MF_ROOT/SmallWindow/Core/MFSmallWindowRequestOutcome.m" -o "$MF_TMP/test"
if [ "$#" -eq 0 ]; then set -- operation-id manual external disabled-empty disabled-busy disabled-route stale-worker internal queued-closing direct-closing queued-replaced disabled-replaced new-close-after-rebind restoration-manual restoration-external; fi
for MF_CASE in "$@"; do "$MF_TMP/test" "$MF_CASE"; done
