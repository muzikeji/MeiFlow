#!/bin/sh
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
EH="$ROOT/SmallWindow/Service/MFSmallWindowWorkerExecution.h"
EM="$ROOT/SmallWindow/Service/MFSmallWindowWorkerExecution.m"
WH="$ROOT/SmallWindow/Service/MFSmallWindowWorker.h"
WM="$ROOT/SmallWindow/Service/MFSmallWindowWorker.m"
SERVICE="$ROOT/SmallWindow/Service/MFSmallWindowService.m"
LIFECYCLE="$ROOT/SmallWindow/Service/MFSmallWindowService+Lifecycle.inc"
ROLE="$ROOT/SmallWindow/Service/MFSmallWindowBundleSession+RolePresentation.inc"
MAKE="$ROOT/Makefile"

fail(){ echo "MFSmallWindowWorkerExecution source test failed: $1" >&2; exit 1; }

for f in "$EH" "$EM" "$WH" "$WM"; do
    [ -f "$f" ] || fail "missing Worker execution contract file: $f"
done
grep -Fq 'SmallWindow/Service/MFSmallWindowWorkerExecution.m' "$MAKE" \
    || fail 'Makefile does not compile WorkerExecution'
grep -Fq '#import "MFSmallWindowWorkerExecution.h"' "$SERVICE" \
    || fail 'Service does not consume WorkerExecution'
grep -Fq 'MFSmallWindowWorkerExecution *execution' "$WH" \
    || fail 'Worker does not retain its execution boundary'
for symbol in \
    validateCurrentIdentityForContext \
    replacePresenter: \
    recordReportEvent: \
    invalidateForReason:; do
    grep -Fq "$symbol" "$EH" "$EM" "$WH" "$WM" \
        || fail "missing typed Worker execution API: $symbol"
done
for symbol in \
    MFSmallWindowWorkerExecutionIdentityFailureContextMismatch \
    MFSmallWindowWorkerExecutionIdentityFailureBundleMismatch \
    MFSmallWindowWorkerExecutionIdentityFailureGenerationMismatch \
    MFSmallWindowWorkerExecutionIdentityFailureCoordinatorMismatch; do
    grep -Fq "$symbol" "$EH" "$EM" \
        || fail "identity contract does not expose $symbol"
done
grep -Fq 'reportEventHandler' "$LIFECYCLE" \
    || fail 'Service does not bind Worker report commands to its report sink'
grep -Fq 'validateCurrentIdentityForContext:' "$ROLE" \
    || fail 'RolePresentation still bypasses the Worker identity contract'
grep -Fq '[self.workerComponent recordReportEvent:' "$ROLE" \
    || fail 'RolePresentation does not exercise the Worker report command'
grep -Fq '[typedWorker replacePresenter:presenter' "$SERVICE" \
    || fail 'Service presenter façade does not delegate to Worker execution'
if grep -Eq '#import .*MFSmallWindowService' "$EH" "$EM"; then
    fail 'WorkerExecution imports Service and inverts the ownership boundary'
fi
if grep -Eq 'MFSmallWindowRouter|sessionRegistry|workersByBundle|pendingOpenRequests' \
    "$EH" "$EM"; then
    fail 'WorkerExecution owns Router/root state instead of bundle-local state'
fi

echo 'PASS SmallWindow WorkerExecution ownership source wiring'
