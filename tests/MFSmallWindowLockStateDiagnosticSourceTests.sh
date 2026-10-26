#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_SOURCE=$(mktemp /private/tmp/mf-small-window-lock-state.XXXXXX)
MF_LOCK_REGION=$(mktemp /private/tmp/mf-small-window-lock-region.XXXXXX)
MF_REBIND_REGION=$(mktemp /private/tmp/mf-small-window-rebind-region.XXXXXX)
trap 'rm -f "$MF_SOURCE" "$MF_LOCK_REGION" "$MF_REBIND_REGION"' EXIT HUP INT TERM
# Audit D14 / D1: the service text the pins read is the admission controller, the
# service, the bundle session and the internal header they share.
sh "$MF_TEST_DIR/materialize_service_text.sh" > "$MF_SOURCE"

fail() {
    echo "MFSmallWindow lock-state diagnostic source test failed: $1" >&2
    exit 1
}

# Audit R28: the raw state comes through the dylib's one lock-state observer.
grep -Fq 'MFSystemLockStateReadRawState(&rawState)' "$MF_SOURCE" ||
    fail 'lockstate raw state is not sampled through the shared observer'
grep -Fq 'handleSystemLockStateDidChangeNotification:' "$MF_SOURCE" ||
    fail 'the service does not observe the shared lock-state notification'
grep -Fq 'sampleIndex <= 2' "$MF_SOURCE" ||
    fail 'bounded 0/250/750ms sampling contract is missing'
grep -Fq 'stateSemanticsApplied=1 behaviorMutated=0' "$MF_SOURCE" ||
    fail 'candidate 32 must label the verified lock-state semantics'
# Audit D1: the lock-recovery slice is followed by the Reporting slice in the
# service text (the surface-readiness slice moved to the bundle session).
sed -n '/- (void)handleLockStateDiagnosticNotification/,/- (void)requestRootActiveSessionIndexPersist/p' \
    "$MF_SOURCE" > "$MF_LOCK_REGION"
grep -Fq 'surfaceBindingSnapshotForSession:' "$MF_LOCK_REGION" ||
    fail 'lockstate diagnostics must capture exact live-surface binding'
grep -Fq 'MFSmallWindowLockRecoveryReadinessIsAuthoritativelyLost(readiness)' \
    "$MF_LOCK_REGION" ||
    fail 'unlock recovery must require authoritative background/zero-layer evidence'
grep -Fq 'MFSmallWindowLockRecoveryReadinessRequiresImmediateRebind(readiness)' \
    "$MF_LOCK_REGION" ||
    fail 'sample-zero recovery must accept authoritative background/content loss before layer removal'
grep -Fq 'coordinator.activeSession == session' "$MF_LOCK_REGION" ||
    fail 'lock witness must bind the exact active session'
grep -Fq 'exactValueIdentity && generationMatches' "$MF_LOCK_REGION" ||
    fail 'rebind admission must require exact identity and generation continuity'
grep -Fq 'context.surfaceLease.owner ==' "$MF_LOCK_REGION" ||
    fail 'rebind admission must require the stable floating surface owner'
grep -Fq '[coordinator rebindActiveSurfaceWithCompletion:' "$MF_LOCK_REGION" ||
    fail 'verified unlock loss must use the coordinator same-Scene recovery chain'
grep -Fq 'freezeClientSurfaceWithReason:@"lock-state-witness-armed"' \
    "$MF_LOCK_REGION" ||
    fail 'lock witness must freeze the last exact live frame before layer loss'
grep -Fq 'self.routingComponent.sessionRegistry.interactiveRecord' "$MF_LOCK_REGION" ||
    fail 'lock recovery must enumerate the Interactive role explicitly'
grep -Fq 'self.routingComponent.sessionRegistry.miniRecord' "$MF_LOCK_REGION" ||
    fail 'lock recovery must enumerate the Mini role explicitly'
grep -Fq 'self.routingComponent.sessionRegistry.edgeHiddenRecord' "$MF_LOCK_REGION" ||
    fail 'lock recovery must also enumerate the independent EdgeHidden role'
grep -Fq 'capturePendingLockStateRecoveryWitnessForSequence:' \
    "$MF_LOCK_REGION" ||
    fail 'Mounted lock recovery must capture its own frozen exact witness'
grep -Fq 'advanceToNextLockStateRecoveryWitnessForSequence:' \
    "$MF_LOCK_REGION" ||
    fail 'Interactive and Mounted recoveries must execute as one ordered batch'
grep -Fq 'allFloatingRolesEnumerated=1' "$MF_LOCK_REGION" ||
    fail 'lock diagnostics must identify the dual-role recovery contract'
grep -Fq 'role=%@ presentation=%@' "$MF_LOCK_REGION" ||
    fail 'freeze, rebind and thaw logs must preserve the exact presentation role'
grep -Fq 'sampleIndex == 0' "$MF_LOCK_REGION" ||
    fail 'raw unlock sample zero must own the immediate recovery attempt'
grep -Fq 'resumeClientSurfaceWithReason:@"lock-recovery-live-ready"' \
    "$MF_LOCK_REGION" ||
    fail 'snapshot must thaw only after replacement live readiness'
grep -Fq 'hasLiveSurfaceBindingForSession:' "$MF_LOCK_REGION" ||
    fail 'snapshot thaw must require exact replacement live binding'
grep -Fq 'hasRecoverableFrozenSurfaceBindingForSession:' "$MF_LOCK_REGION" ||
    fail 'intentionally hidden replacement host needs a frozen structural/live contract'
grep -Fq 'MFSystemLockStateResolutionUnlocked' "$MF_LOCK_REGION" ||
    fail 'immediate rebind and thaw must require the shared explicit unlock state'
if grep -Eq 'delayMs=500|0\.50 \* NSEC_PER_SEC' "$MF_LOCK_REGION"; then
    fail 'verified raw unlock must not retain the old 500ms visible debounce'
fi
grep -Fq 'sameSceneOnly=1 restartApp=0 createScene=0 behaviorMutated=1' \
    "$MF_LOCK_REGION" ||
    fail 'rebind diagnostics must state the narrow mutation boundary'
if grep -Eq 'closeActiveWindow|openBundleIdentifier' "$MF_LOCK_REGION"; then
    fail 'unlock recovery must not close/reopen or create a second app lifecycle'
fi

MF_COORDINATOR="$MF_PROJECT_DIR/SmallWindow/Core/MFSmallWindowCoordinator.m"
sed -n '/- (void)rebindActiveSurfaceWithCompletion:/,/- (void)closeWithCompletion:/p' \
    "$MF_COORDINATOR" > "$MF_REBIND_REGION"
grep -Fq '[session preserveApplicationTaskWithCompletion:' \
    "$MF_REBIND_REGION" ||
    fail 'unlock recovery must release only the old floating presenter'
grep -Fq '[self.sessionProvider prepareSessionForRequest:request' \
    "$MF_REBIND_REGION" ||
    fail 'unlock recovery must reuse the verified existing-Scene owner resume path'
grep -Fq 'replacementSession.sceneObject == expectedScene' \
    "$MF_REBIND_REGION" ||
    fail 'owner recovery must preserve the exact Scene object'
grep -Fq 'replacementSession.sceneHandleObject == expectedHandle' \
    "$MF_REBIND_REGION" ||
    fail 'owner recovery must preserve the exact Scene handle'
if grep -Fq 'rebindPresentationWithCompletion:' "$MF_REBIND_REGION"; then
    fail 'unlock recovery must not recreate a presenter under a live identifier'
fi

echo "MFSmallWindow lock-state diagnostic source tests passed"
