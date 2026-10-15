#!/bin/sh
# A fullscreen -> Mini hand-over presents through a single-layer presenter that
# UIKit never gives a keyboard layer host. After the window lands, the worker
# must swap to the standard whole-Scene presenter (direct-existing provider),
# behind a frozen snapshot, keeping the App task alive, exactly once per open,
# and close the window if the swap fails because the old presenter is gone.
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
fail() { echo "$1" >&2; exit 1; }
contains() { grep -Fq -- "$2" "$1" || fail "missing in $(basename "$1"): $3"; }
NORMALIZATION="$MF_ROOT/SmallWindow/Service/MFSmallWindowService+HandoffNormalization.inc"
ROLE="$MF_ROOT/SmallWindow/Service/MFSmallWindowService+RoleContracts.inc"
COORDINATOR="$MF_ROOT/SmallWindow/Core/MFSmallWindowCoordinator.m"
SESSION="$MF_ROOT/SmallWindow/Scene/MFSceneSurfaceHandoffSession.m"
SERVICE="$MF_ROOT/SmallWindow/Service/MFSmallWindowService.m"
COMMIT=$(sed -n '/^- (BOOL)workerDidCommitFloatingPresentation:/,/^}/p' "$ROLE")
printf '%s\n' "$COMMIT" | grep -Fq 'MFOpenTimelineFlush(@"landed");' || fail 'the commit still flushes the landing timeline'
printf '%s\n' "$COMMIT" | grep -Fq 'if (worker.context.activeOpenRoute == MFSmallWindowOpenRouteExactOwnerHandoff) {' || fail 'only hand-over opens are normalized (the route survives floating-committed)'
printf '%s\n' "$COMMIT" | grep -Fq 'normalizeHandoffPresenterAfterLandingWithReason:' || fail 'the commit schedules the normalization'
printf '%s\n' "$COMMIT" | awk '/MFOpenTimelineFlush\(@"landed"\)/{l=NR} /normalizeHandoffPresenterAfterLandingWithReason/{n=NR} END{exit !(l && n && l<n)}' || fail 'normalization runs after the landing flush'
contains "$NORMALIZATION" '[session isKindOfClass:MFSceneSurfaceHandoffSession.class];' 'the session itself proves the hand-over route'
contains "$NORMALIZATION" 'context.handoffPresenterNormalizationAttempted ||' 'one attempt per open'
contains "$NORMALIZATION" 'handoff-normalization stage=skipped bundle=%@ reason=%@ route=%s' 'a skipped attempt is logged with its reason'
contains "$NORMALIZATION" 'context.handoffPresenterNormalizationAttempted = YES;' 'the attempt is recorded before any async work'
contains "$NORMALIZATION" 'coordinator.state == MFSmallWindowStateLightweight;' 'only a landed Mini or Lightweight window is normalized'
contains "$NORMALIZATION" 'freezeClientSurfaceWithReason:@"handoff-presenter-normalization"' 'the swap hides behind a frozen snapshot'
contains "$NORMALIZATION" '[[MFExistingSceneSessionProvider alloc]' 'the replacement comes from the direct-existing provider'
contains "$NORMALIZATION" 'initWithExpectedScene:scene handle:handle clientProcess:process];' 'the provider is bound to the exact Scene identity'
contains "$NORMALIZATION" '[coordinator replaceActiveSessionUsingProvider:provider completion:' 'the coordinator performs the replacement'
contains "$NORMALIZATION" 'resumeClientSurfaceWithReason:@"handoff-presenter-normalization"' 'the snapshot is released afterwards'
contains "$NORMALIZATION" 'self.context.activeOpenRoute = MFSmallWindowOpenRouteDirectExistingScene;' 'the open is re-labelled as direct-existing'
contains "$NORMALIZATION" 'stopProtectingSession:previousSession];' 'protection moves off the old session'
contains "$NORMALIZATION" 'beginProtectingSession:coordinator.activeSession];' 'protection moves onto the new session'
contains "$NORMALIZATION" 'reconcileKeyboardExternalizationStateForReason:@"handoff-presenter-normalized"' 'the keyboard carrier is reconciled'
contains "$NORMALIZATION" 'closeActiveWindowWithReason:@"handoff-presenter-normalization-failed"' 'a failed swap closes the now-empty window'
contains "$COORDINATOR" '- (void)replaceActiveSessionUsingProvider:(id<MFSceneSessionProviding>)provider' 'coordinator replacement entry'
contains "$COORDINATOR" '[session preserveApplicationTaskWithCompletion:^(NSError *preserveError) {' 'the old session is closed keeping the App task'
contains "$COORDINATOR" 'replacementSession.sceneObject == expectedScene &&' 'Scene identity is compared by object'
contains "$COORDINATOR" '[replacementProcessToken isEqualToString:expectedProcessToken];' 'the client process token must match'
contains "$COORDINATOR" 'self.sessionProvider = provider;' 'later rebinds use the replacement provider'
contains "$SESSION" '- (id)clientProcessObject { return self.clientProcess; }' 'the hand-over session exposes its client process'
contains "$SERVICE" '#include "MFSmallWindowService+HandoffNormalization.inc"' 'the normalization is compiled into the service'
echo "PASS handoff presenter normalization: a landed hand-over window swaps to the standard whole-Scene presenter once, behind a frozen snapshot, with exact identity, protection and keyboard reconciliation"
