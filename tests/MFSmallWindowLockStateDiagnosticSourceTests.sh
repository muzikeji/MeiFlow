#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_SOURCE="$MF_PROJECT_DIR/SmallWindow/MFSmallWindowService.m"

fail() {
    echo "MFSmallWindow lock-state diagnostic source test failed: $1" >&2
    exit 1
}

grep -Fq '#include <notify.h>' "$MF_SOURCE" ||
    fail 'notify state API is not imported'
grep -Fq 'notify_register_check(' "$MF_SOURCE" ||
    fail 'lockstate token is not registered for state reads'
grep -Fq 'notify_get_state(MFSmallWindowLockStateNotifyToken' "$MF_SOURCE" ||
    fail 'lockstate raw state is not sampled'
grep -Fq 'sampleIndex <= 2' "$MF_SOURCE" ||
    fail 'bounded 0/250/750ms sampling contract is missing'
grep -Fq 'stateSemanticsApplied=1 behaviorMutated=0' "$MF_SOURCE" ||
    fail 'candidate 32 must label the verified lock-state semantics'
LOCK_REGION=$(sed -n '/- (void)handleLockStateDiagnosticNotification/,/- (void)showStartupCoverForBundleIdentifier:/p' "$MF_SOURCE")
printf '%s\n' "$LOCK_REGION" | grep -Fq 'surfaceBindingSnapshotForSession:' ||
    fail 'lockstate diagnostics must capture exact live-surface binding'
printf '%s\n' "$LOCK_REGION" | grep -Fq \
    'MFSmallWindowLockRecoveryReadinessIsAuthoritativelyLost(readiness)' ||
    fail 'unlock recovery must require authoritative background/zero-layer evidence'
printf '%s\n' "$LOCK_REGION" | grep -Fq \
    'MFSmallWindowLockRecoveryReadinessRequiresImmediateRebind(readiness)' ||
    fail 'sample-zero recovery must accept authoritative background/content loss before layer removal'
printf '%s\n' "$LOCK_REGION" | grep -Fq \
    'coordinator.activeSession == session' ||
    fail 'lock witness must bind the exact active session'
printf '%s\n' "$LOCK_REGION" | grep -Fq \
    'exactValueIdentity && generationMatches' ||
    fail 'rebind admission must require exact identity and generation continuity'
printf '%s\n' "$LOCK_REGION" | grep -Fq \
    'context.surfaceLease.owner ==' ||
    fail 'rebind admission must require the stable floating surface owner'
printf '%s\n' "$LOCK_REGION" | grep -Fq \
    '[coordinator rebindActiveSurfaceWithCompletion:' ||
    fail 'verified unlock loss must use the coordinator same-Scene recovery chain'
printf '%s\n' "$LOCK_REGION" | grep -Fq \
    'freezeClientSurfaceWithReason:@"lock-state-witness-armed"' ||
    fail 'lock witness must freeze the last exact live frame before layer loss'
printf '%s\n' "$LOCK_REGION" | grep -Fq \
    'self.sessionRegistry.interactiveRecord' ||
    fail 'lock recovery must enumerate the Interactive role explicitly'
printf '%s\n' "$LOCK_REGION" | grep -Fq \
    'self.sessionRegistry.mountedRecord' ||
    fail 'lock recovery must enumerate the Mounted Mini or Edge role explicitly'
printf '%s\n' "$LOCK_REGION" | grep -Fq \
    'capturePendingLockStateRecoveryWitnessForSequence:' ||
    fail 'Mounted lock recovery must capture its own frozen exact witness'
printf '%s\n' "$LOCK_REGION" | grep -Fq \
    'advanceToNextLockStateRecoveryWitnessForSequence:' ||
    fail 'Interactive and Mounted recoveries must execute as one ordered batch'
printf '%s\n' "$LOCK_REGION" | grep -Fq \
    'allFloatingRolesEnumerated=1' ||
    fail 'lock diagnostics must identify the dual-role recovery contract'
printf '%s\n' "$LOCK_REGION" | grep -Fq \
    'role=%@ presentation=%@' ||
    fail 'freeze, rebind and thaw logs must preserve the exact presentation role'
printf '%s\n' "$LOCK_REGION" | grep -Fq \
    'sampleIndex == 0' ||
    fail 'raw unlock sample zero must own the immediate recovery attempt'
printf '%s\n' "$LOCK_REGION" | grep -Fq \
    'resumeClientSurfaceWithReason:@"lock-recovery-live-ready"' ||
    fail 'snapshot must thaw only after replacement live readiness'
printf '%s\n' "$LOCK_REGION" | grep -Fq \
    'hasLiveSurfaceBindingForSession:' ||
    fail 'snapshot thaw must require exact replacement live binding'
printf '%s\n' "$LOCK_REGION" | grep -Fq \
    'hasRecoverableFrozenSurfaceBindingForSession:' ||
    fail 'intentionally hidden replacement host needs a frozen structural/live contract'
printf '%s\n' "$LOCK_REGION" | grep -Fq \
    'MFSystemLockStateResolutionUnlocked' ||
    fail 'immediate rebind and thaw must require the shared explicit unlock state'
if printf '%s\n' "$LOCK_REGION" | grep -Eq \
        'delayMs=500|0\.50 \* NSEC_PER_SEC'; then
    fail 'verified raw unlock must not retain the old 500ms visible debounce'
fi
printf '%s\n' "$LOCK_REGION" | grep -Fq \
    'sameSceneOnly=1 restartApp=0 createScene=0 behaviorMutated=1' ||
    fail 'rebind diagnostics must state the narrow mutation boundary'
if printf '%s\n' "$LOCK_REGION" | grep -Eq \
        'closeActiveWindow|openBundleIdentifier'; then
    fail 'unlock recovery must not close/reopen or create a second app lifecycle'
fi

MF_COORDINATOR="$MF_PROJECT_DIR/SmallWindow/MFSmallWindowCoordinator.m"
REBIND_REGION=$(sed -n '/- (void)rebindActiveSurfaceWithCompletion:/,/- (void)closeWithCompletion:/p' "$MF_COORDINATOR")
printf '%s\n' "$REBIND_REGION" | grep -Fq \
    '[session preserveApplicationTaskWithCompletion:' ||
    fail 'unlock recovery must release only the old floating presenter'
printf '%s\n' "$REBIND_REGION" | grep -Fq \
    '[self.sessionProvider prepareSessionForRequest:request' ||
    fail 'unlock recovery must reuse the verified existing-Scene owner resume path'
printf '%s\n' "$REBIND_REGION" | grep -Fq \
    'replacementSession.sceneObject == expectedScene' ||
    fail 'owner recovery must preserve the exact Scene object'
printf '%s\n' "$REBIND_REGION" | grep -Fq \
    'replacementSession.sceneHandleObject == expectedHandle' ||
    fail 'owner recovery must preserve the exact Scene handle'
if printf '%s\n' "$REBIND_REGION" | grep -Fq \
        'rebindPresentationWithCompletion:'; then
    fail 'unlock recovery must not recreate a presenter under a live identifier'
fi

echo "MFSmallWindow lock-state diagnostic source tests passed"
