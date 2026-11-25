#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-dock-host-intents.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
python3 - "$MF_ROOT" "$MF_TMP/test.m" <<'PY'
from pathlib import Path
import sys
r,out=map(Path,sys.argv[1:]);s=(r/'QuickReply/SpringBoard/MFQuickSessionDockCoordinator.m').read_text()
def method(name):
 a=s.index(name);b=s.find('\n- (',a+2);return s[a:b if b>=0 else s.index('\n@end',a)]
body='\n'.join(method(n) for n in ['- (void)reloadDockPreferences {','- (BOOL)canUseHost:','- (void)attachPresenter:','- (void)detachPresenterIfCurrent:','- (BOOL)isSelectionTargetAvailable:','- (BOOL)requestSelectionForHandle:'])
n=(r/'SmallWindow/Service/MFSmallWindowService+NotificationOutcome.inc').read_text()
def notification_method(selector):
 a=n.find(selector)
 if a<0:return ''
 b=n.find('\n- (',a+2)
 return n[a:b if b>=0 else len(n)]
ownership='\n'.join(notification_method(name) for name in ['- (void)prepareForUserDockSelectionFromWorker:','- (void)finishNotificationRequestWithIdentifier:'])
shell=(r/'SmallWindow/Presentation/MFSmallWindowShellPresenter.m').read_text()
ca=shell.index('- (void)presentQuickSessionBlacklistConfirmationForHandle:');cb=shell.index('\n- (',ca+2)
sa=shell.index('- (void)prepareForUserConversationSelection {');sb=shell.index('\n- (',sa+2)
pipeline=(r/'SmallWindow/Service/MFSmallWindowBundleSession+OpenPipeline.inc').read_text()
pa=pipeline.index('    presenter.interactionEventHandler =');pb=pipeline.index('    presenter.quickSessionDockVisibilityHandler',pa)
external=(r/'SmallWindow/Service/MFSmallWindowService+ExternalHandoff.inc').read_text();ea=external.index('    BOOL routerWasIdle =',external.index('- (void)beginExternalPresenterTakeoverForWorker:'));eb=external.index('    context.surfaceLeaseGeneration += 1;',ea)
destroy=(r/'SmallWindow/Service/MFSmallWindowService+RoleContracts.inc').read_text();claim=destroy.index('    record.transitionInFlight = YES;',destroy.index('- (void)invalidateWorkerForDestroyedScene:'));claimEnd=destroy.index('    NSIndexSet *pendingDestroyedIndexes',claim);da=destroy.index('    // This exact Scene no longer exists.',claimEnd);db=destroy.index('    context.surfaceReadinessGeneration += 1;',da)
out.write_text((r/'tests/MFDockHostIntentTests.m.in').read_text().replace('/* EXTERNAL_CLAIM */',external[ea:eb]+'\n    (void)takeoverCallbackGeneration;').replace('/* DESTROY_CLAIM */',destroy[claim:claimEnd]+destroy[da:db]).replace('/* COORDINATOR_METHODS */',body).replace('/* NOTIFICATION_OWNERSHIP */',ownership).replace('/* SHELL_PREPARATION */',shell[sa:sb]).replace('/* CONFIRMATION */',shell[ca:cb]).replace('/* SHELL_INTERACTION_CALLBACK */',pipeline[pa:pb]))
PY
cc -I "$(dirname -- "$0")/fixtures" -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation \
 -I "$MF_ROOT/QuickReply/Shared" -I "$MF_ROOT/QuickReply/SpringBoard" -I "$MF_ROOT/QuickReply/WeChat" -I "$MF_ROOT/QuickReply/App" -I "$MF_ROOT/QuickReply/Extension" -I "$MF_ROOT/SmallWindow/Core" "$MF_TMP/test.m" \
 "$MF_ROOT/SmallWindow/Core/MFSmallWindowRequestOutcome.m" \
 "$MF_ROOT/SmallWindow/Core/MFSmallWindowRequest.m" \
 "$MF_ROOT/QuickReply/SpringBoard/MFQuickSessionDockInteractionPolicy.m" \
 "$MF_ROOT/QuickReply/Shared/MFQuickReplyPseudonymPreferences.m" \
 "$MF_ROOT/QuickReply/Shared/MFQuickReplyPlatform.m" \
 "$MF_ROOT/QuickReply/Shared/MFQuickReplyDockDemand.m" \
 "$MF_ROOT/QuickReply/Shared/MFQuickReplyLiveDisplayState.m" \
 "$MF_ROOT/QuickReply/Shared/MFQQBlacklistLivePreview.m" \
 "$MF_ROOT/QuickReply/Shared/MFPlatformQuickReplyTransport.m" "$MF_ROOT/QuickReply/Shared/MFPlatformQuickReplyTransportClient.m" -o "$MF_TMP/test"
if [ "$#" -eq 0 ]; then set -- detach replace stale issued stale-callback detached-callback rebound-callback notification-selection notification-waiting-revision detach-during-publish replace-during-publish blacklist-during-publish hidden-during-publish alert-current alert-rebound new-selection-during-publish preferences-revoked preferences-issued preferences-unrelated owner-external-unissued owner-external-issued owner-destroyed-unissued owner-destroyed-issued; fi
for MF_CASE in "$@"; do "$MF_TMP/test" "$MF_CASE"; done
