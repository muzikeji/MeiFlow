#!/bin/sh
set -eu
MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_OUTCOME_TMP=$(mktemp -d /private/tmp/mf-notification-outcome.XXXXXX)
trap 'rm -rf "$MF_OUTCOME_TMP"' EXIT HUP INT TERM
python3 - "$MF_PROJECT_DIR" "$MF_OUTCOME_TMP" <<'PY'
from pathlib import Path
import sys
root, out = map(Path, sys.argv[1:])
router = (root / 'SmallWindow/Service/MFSmallWindowService+Router.inc').read_text()
def methods(start, end):
    return router[router.index(start):router.index(end)]
admission = methods('- (BOOL)openNotificationBundleIdentifierIfAdmissible:', '- (NSString *)launcherIntentDeferralReason')
activation = methods('- (void)stageNotificationConversationIdentifier:', '- (void)routeOpenBundleIdentifier:')
helpers_path = root / 'SmallWindow/Service/MFSmallWindowService+NotificationOutcome.inc'
helpers = helpers_path.read_text() if helpers_path.exists() else ''
role_policy = (root/'SmallWindow/Service/MFSmallWindowService+RoleInteraction.inc').read_text()
cleanup_start = role_policy.index('- (BOOL)hasPendingSceneDestructionCleanup {')
cleanup_end = role_policy.index('\n- (', cleanup_start + 3)
helpers += '\n' + role_policy[cleanup_start:cleanup_end]

external = (root / 'SmallWindow/Service/MFSmallWindowService+ExternalHandoff.inc').read_text()
a = external.index('    BOOL routerWasIdle =', external.index('- (void)beginExternalPresenterTakeoverForWorker:'))
b = external.index('    context.surfaceLeaseGeneration += 1;', a)
destroy = (root / 'SmallWindow/Service/MFSmallWindowService+RoleContracts.inc').read_text()
claim = destroy.index('    record.transitionInFlight = YES;', destroy.index('- (void)invalidateWorkerForDestroyedScene:'))
claimEnd = destroy.index('    NSIndexSet *pendingDestroyedIndexes', claim)
da = destroy.index('    // This exact Scene no longer exists.', claimEnd)
db = destroy.index('    context.surfaceReadinessGeneration += 1;', da)
source = (root / 'tests/MFSmallWindowNotificationOutcomeWiringTests.m.in').read_text()
owner_properties = '''@property BOOL routerTransitionRequiresGeneration;
@property NSUInteger routerTransitionGeneration;
@property(copy) NSString *routerTransitionBundleIdentifier;'''
owner_methods = '''- (void)reconcileKeyboardExternalizationStateForReason:(NSString *)reason {(void)reason;}
- (NSUInteger)claimExternalPresenterForWorker:(MFSmallWindowService *)worker {
    MFSmallWindowSessionContext *context = worker.context;
    NSString *bundleIdentifier = context.bundleIdentifier;
    MFSmallWindowSessionRecord *record = [self.sessionRegistry recordForBundleIdentifier:bundleIdentifier];
    /* EXTERNAL_CLAIM */
    return ownedRouterGeneration;
}
- (void)claimDestroyedSceneForWorker:(MFSmallWindowService *)worker {
    MFSmallWindowSessionContext *context = worker.context;
    MFSmallWindowSessionRecord *record = [self.sessionRegistry recordForBundleIdentifier:context.bundleIdentifier];
    /* DESTROY_CLAIM */
}
'''
source = source.replace('/* OWNER_CLAIM_PROPERTIES */', owner_properties).replace('/* OWNER_CLAIM_METHODS */', owner_methods)
source = source.replace(
    '/* EXTERNAL_CLAIM */',
    external[a:b] + '\n    (void)takeoverCallbackGeneration;'
).replace('/* DESTROY_CLAIM */', destroy[claim:claimEnd]+destroy[da:db])
(out / 'outcome.m').write_text(source.replace('/* PRODUCTION */', helpers + admission + activation))
PY
cc -I "$(dirname -- "$0")/fixtures" -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation \
    -I "$MF_PROJECT_DIR/SmallWindow/Core" "$MF_OUTCOME_TMP/outcome.m" \
    "$MF_PROJECT_DIR/SmallWindow/Core/MFSmallWindowRequestOutcome.m" \
    "$MF_PROJECT_DIR/SmallWindow/Core/MFSmallWindowRequest.m" \
    -o "$MF_OUTCOME_TMP/outcome"
"$MF_OUTCOME_TMP/outcome"
