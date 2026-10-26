#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_POLICY_H="$MF_PROJECT_DIR/SmallWindow/Core/MFSmallWindowOpenRoutePolicy.h"
MF_PRESENTER_H="$MF_PROJECT_DIR/SmallWindow/Presentation/MFSmallWindowShellPresenter.h"
MF_PRESENTER_M="$MF_PROJECT_DIR/SmallWindow/Presentation/MFSmallWindowShellPresenter.m"
MF_LIFECYCLE="$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowService+Lifecycle.inc"
# Audit D1: the worker half of the lifecycle slice compiles into the bundle session.
MF_BUNDLE_LIFECYCLE="$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowBundleSession+Lifecycle.inc"
MF_CONTRACTS="$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowService+RoleContracts.inc"
MF_READINESS="$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowBundleSession+SurfaceReadiness.inc"

fail() {
    echo "MFCrossAspectPresentationSourceTests failed: $1" >&2
    exit 1
}

require() {
    grep -Fq -- "$2" "$1" || fail "$3"
}

require "$MF_POLICY_H" \
    'MFSmallWindowOpenRouteShouldAbortForTargetWorkspaceReacquisition' \
    "route policy must distinguish expected Bootstrap activation"
require "$MF_BUNDLE_LIFECYCLE" \
    'MFSmallWindowOpenRouteShouldAbortForTargetWorkspaceReacquisition(' \
    "Workspace observations must use the route-aware takeover policy"
require "$MF_BUNDLE_LIFECYCLE" \
    'MFSmallWindowSurfaceTransferPhaseSourceReleased' \
    "Bootstrap takeover protection must resume after exact source release"
require "$MF_PRESENTER_H" 'displayWorkspaceContractDiagnosticSnapshot' \
    "the Presenter must publish an executable display-workspace contract"
require "$MF_PRESENTER_M" 'displayWorkspaceReflowPending = YES' \
    "a deferred display reflow must be remembered"
require "$MF_PRESENTER_M" 'transition-deferral-cleared' \
    "clearing the transition must replay a deferred reflow"
require "$MF_PRESENTER_M" 'client-surface-resumed' \
    "thawing a frozen client must consume its own deferred reflow"
require "$MF_CONTRACTS" 'displayWorkspaceStable' \
    "the settled floating contract must reject stale display geometry"
require "$MF_CONTRACTS" 'displayWorkspaceContractDiagnosticSnapshot' \
    "the final contract must consume the Presenter geometry evidence"
require "$MF_CONTRACTS" 'displayWorkspaceContractRequired' \
    "the new geometry hard gate must remain scoped to Bootstrap settlement"
require "$MF_CONTRACTS" \
    'BOOL displayWorkspaceContractRequired = requireSettled &&' \
    "the Bootstrap geometry gate must remain conjunctive with settled validation"
require "$MF_CONTRACTS" 'activeOpenUsesBootstrapHandoff' \
    "lock recovery and unrelated settled roles must not inherit the new gate"
require "$MF_READINESS" 'bootstrap-display-basis-awaiting-v183' \
    "Bootstrap commit must await a stable display basis without closing"
require "$MF_READINESS" \
    'MFSmallWindowShouldAwaitStableDisplayBasisBeforeBootstrapCommit' \
    "the readiness loop must consume the tested display-basis policy"

MF_AWAIT_LINE=$(grep -n -m 1 \
    'MFSmallWindowShouldAwaitStableDisplayBasisBeforeBootstrapCommit' \
    "$MF_READINESS" | cut -d: -f1 || true)
MF_STABLE_LINE=$(grep -n -m 1 'BOOL stableReady' "$MF_READINESS" |
    cut -d: -f1 || true)
MF_TIMEOUT_LINE=$(grep -n -m 1 'bootstrap-display-basis-timeout' \
    "$MF_READINESS" | cut -d: -f1 || true)
MF_SCHEDULE_LINE=$(grep -n 'scheduleSurfaceReadinessForCoordinator' \
    "$MF_READINESS" | tail -n 1 | cut -d: -f1 || true)
if [ -z "$MF_AWAIT_LINE" ] || [ -z "$MF_STABLE_LINE" ] ||
   [ -z "$MF_TIMEOUT_LINE" ] || [ -z "$MF_SCHEDULE_LINE" ] ||
   [ "$MF_AWAIT_LINE" -ge "$MF_STABLE_LINE" ] ||
   [ "$MF_STABLE_LINE" -ge "$MF_TIMEOUT_LINE" ] ||
   [ "$MF_TIMEOUT_LINE" -ge "$MF_SCHEDULE_LINE" ]; then
    fail "display-basis admission must remain before bounded timeout and reschedule"
fi
MF_STABLE_END=$((MF_STABLE_LINE + 5))
sed -n "${MF_STABLE_LINE},${MF_STABLE_END}p" "$MF_READINESS" |
    grep -Fq '!bootstrapAwaitingStableDisplayBasis' ||
    fail "transitional display basis must directly block Bootstrap stableReady"

MF_COMMIT_BLOCK=$(sed -n \
    '/workerDidCommitFloatingPresentation:/,/^- (void)worker:/p' \
    "$MF_CONTRACTS")
MF_TRANSITION_LINE=$(printf '%s\n' "$MF_COMMIT_BLOCK" |
    grep -n -m 1 'worker.context.transitionInFlight = NO' |
    cut -d: -f1 || true)
MF_INPUT_LINE=$(printf '%s\n' "$MF_COMMIT_BLOCK" |
    grep -n -m 1 'reconcileInteractionOwnership' |
    cut -d: -f1 || true)
if [ -z "$MF_TRANSITION_LINE" ] || [ -z "$MF_INPUT_LINE" ] ||
   [ "$MF_TRANSITION_LINE" -ge "$MF_INPUT_LINE" ]; then
    fail "display reflow settlement must precede final input reconciliation"
fi

echo "MFCrossAspectPresentationSourceTests passed"
