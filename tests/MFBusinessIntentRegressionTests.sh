#!/bin/sh
# Execute production admission, queue and outcome code with controlled native boundaries.
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-business-intents.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
python3 - "$MF_ROOT" "$MF_TMP" <<'PY'
from pathlib import Path
import sys
r,out=map(Path,sys.argv[1:]);router=(r/'SmallWindow/Service/MFSmallWindowService+Router.inc').read_text()
def method(name):
    a=router.index(name);b=router.find('\n- (',a+2)
    return router[a:b if b>=0 else len(router)]
supersede=method('- (void)supersedePendingOpenContinuationsWithReason:')
a=router.index('- (void)routeOpenBundleIdentifier:',router.index('- (void)routeOpenBundleIdentifier:')+1)
a=router.index('- (void)routeOpenBundleIdentifier:',a+1)
a=router.index('    if (bundleIdentifier.length == 0)',a);b=router.index('    NSString *frontmostBundleIdentifier =',a)
role=(r/'SmallWindow/Service/MFSmallWindowService+RoleInteraction.inc').read_text()
policies=method('- (MFSmallWindowPendingOpenRequest *)fullscreenShrinkPendingRequestForBundleIdentifier:')+'\n'+method('- (NSString *)launcherIntentDeferralReason')+'\n'+role[:role.index('// Global intents.')]+'\n'+supersede+'\n'+method('- (BOOL)enqueueLatestPendingOpenRequest:')+'\n'+method('- (void)drainPendingRouterRequest')
openpipe=(r/'SmallWindow/Service/MFSmallWindowBundleSession+OpenPipeline.inc').read_text();ca=openpipe.index('    presenter.restoreRequestHandler =');cb=openpipe.index('    presenter.restoreMinimizedRequestHandler =',ca)
controller=(r/'Notification/MFNotificationSmallWindowController.m').read_text();ba=controller.index('- (BOOL)handleBannerTransitionForRequestPresenter:');bb=controller.index('\n@end',ba)
replacements={'QUEUE_POLICIES':policies,'OPEN_ADMISSION':router[a:b],'SUPERSEDE':supersede+'\n'+method('- (MFSmallWindowPendingOpenRequest *)fullscreenShrinkPendingRequestForBundleIdentifier:'),'PUBLIC_OPEN':method('- (void)openBundleIdentifier:'),'RESTORE_CALLBACK':openpipe[ca:cb],'OUTCOME_HELPERS':(r/'SmallWindow/Service/MFSmallWindowService+NotificationOutcome.inc').read_text(),'BANNER_ADMISSION':controller[ba:bb]}
for name in ['MFSmallWindowPendingIntentTests','MFSmallWindowRestoreIntentTests','MFNotificationRequestDedupTests']:
    s=(r/f'tests/{name}.m.in').read_text()
    for key,value in replacements.items():s=s.replace('/* '+key+' */',value)
    (out/f'{name}.m').write_text(s)
PY
for MF_NAME in MFSmallWindowPendingIntentTests MFSmallWindowRestoreIntentTests MFNotificationRequestDedupTests; do
    cc -I "$(dirname -- "$0")/fixtures" -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation \
        -I "$MF_ROOT/SmallWindow/Interaction" -I "$MF_ROOT/Notification" -I "$MF_ROOT/SmallWindow/Core" "$MF_TMP/$MF_NAME.m" \
        "$MF_ROOT/SmallWindow/Core/MFSmallWindowRequestOutcome.m" "$MF_ROOT/SmallWindow/Core/MFSmallWindowRequest.m" -o "$MF_TMP/$MF_NAME"
    "$MF_TMP/$MF_NAME"
done
