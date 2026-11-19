#!/bin/sh
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
RH="$ROOT/SmallWindow/Service/MFSmallWindowRouter.h"
RM="$ROOT/SmallWindow/Service/MFSmallWindowRouter.m"
WH="$ROOT/SmallWindow/Service/MFSmallWindowWorker.h"
WM="$ROOT/SmallWindow/Service/MFSmallWindowWorker.m"
SERVICE="$ROOT/SmallWindow/Service/MFSmallWindowService.m"
MAKE="$ROOT/Makefile"
fail(){ echo "MFSmallWindowRouterWorker source test failed: $1" >&2; exit 1; }
for f in "$RH" "$RM" "$WH" "$WM"; do [ -f "$f" ] || fail "missing Router/Worker file: $f"; done
for entry in \
    'SmallWindow/Service/MFSmallWindowRouter.m' \
    'SmallWindow/Service/MFSmallWindowWorker.m'; do
    grep -Fq "$entry" "$MAKE" || fail "Makefile does not compile $entry"
done
# 2026-10-21 audit D19 step 1: the dictionary façade over the Router registry
# and the Service forwarders are gone; slices reach root state only through
# routingComponent and look workers up on the Router itself.
if grep -Fq 'MFSmallWindowFacadeLookup' "$MAKE" "$SERVICE" || [ -e "$ROOT/SmallWindow/Service/MFSmallWindowFacadeLookup.m" ]; then
    fail 'the MFSmallWindowFacadeLookup dictionary view is retired (audit D19)'
fi
if grep -Eq '^\s*return \[self routingComponent\]\.' "$SERVICE"; then
    fail 'Service still forwards root state through accessor methods (audit D19)'
fi
if grep -Eq '^- \([^)]*\)(set)?(routerMode|workersByBundle|pendingOpenRequests|sessionRegistry|retainedBackgroundTasks|routerTransition[A-Za-z]*|launcherController|reportStore|started):?' "$SERVICE" \
    | grep -v '^- (BOOL)routerMode'; then
    fail 'Service still declares root-state accessors that belong to the Router (audit D19)'
fi
if grep -Eq '\b(self|root|router|worker)\.(workersByBundle|routerTransition[A-Za-z]*)\b' "$SERVICE" "$ROOT"/SmallWindow/Service/*.inc; then
    fail 'a slice still reads root state through the retired Service accessors (audit D19)'
fi
grep -Fq 'detachWorkerForBundleIdentifier' "$RH" || fail 'Router does not expose detachWorkerForBundleIdentifier: for the slices'
grep -Fq '#import "MFSmallWindowRouter.h"' "$SERVICE" || fail 'Service does not consume Router'
grep -Fq '#import "MFSmallWindowWorker.h"' "$SERVICE" || fail 'Service does not consume Worker'
for symbol in MFSmallWindowRouter MFSmallWindowWorker MFSmallWindowRouterWorkerDelegate; do
    grep -Fq "$symbol" "$RH" "$RM" "$WH" "$WM" || fail "missing Router/Worker contract: $symbol"
done
if grep -Eq '@property[^;]*routerMode|_routerMode' "$SERVICE"; then
    fail 'Service still stores mutable routerMode state instead of deriving role from Router/Worker composition'
fi
if grep -Eq '@property[^;]*workersByBundle' "$SERVICE"; then
    fail 'Service still declares a root worker registry property instead of forwarding Router ownership'
fi
if rg -n 'legacyWorkersByBundle' "$RH" "$RM" "$WH" "$WM" "$SERVICE" >/dev/null; then
    fail 'Router/Service still contains the removed duplicate legacy worker index'
fi
for symbol in bundleSessionForBundleIdentifier bundleSessionsSnapshot \
    bundleSessionBundleIdentifiersSnapshot detachWorker; do
    grep -Fq "$symbol" "$RH" || fail "Router is missing derived façade lookup contract: $symbol"
done
grep -Fq 'bindBundleSession' "$WH" "$WM" || \
    fail 'Worker does not own the bundle-session binding lifecycle'
grep -Fq 'dispatch_async(dispatch_get_main_queue()' "$RM" || \
    fail 'Router must defer façade unbinding until synchronous cleanup returns'
grep -Fq 'NSMutableDictionary<NSString *, MFSmallWindowWorker *> *workersByBundle' \
    "$RH" || fail 'Router canonical registry is not typed Worker→bundle'
if grep -Fq 'legacyWorkerCount' "$RM"; then
    fail 'Router diagnostics still expose a removed duplicate legacy index'
fi
if grep -Eq 'pendingLauncherInteractionEvents' "$WH" "$WM"; then
    fail 'Worker still owns a launcher interaction queue; this queue is root Router state'
fi
# The queue is root admission state (the Router command interface, second step, 2026-10-27).
AH="$ROOT/SmallWindow/Service/MFSmallWindowAdmissionController.h"
grep -Fq 'pendingLauncherInteractionEvents' "$AH" || fail 'the admission controller does not declare the root launcher interaction queue'
if grep -Eq '@property[^;]*retainedBackgroundTasks|_retainedBackgroundTasks|self\.retainedBackgroundTasks' "$WH" "$WM"; then
    fail 'Worker still owns retained background-task storage; Router is the root indexed owner'
fi
# The Router owns the retained tasks behind commands (the Router command interface, second step, 2026-10-27).
grep -Fq 'retainedBackgroundTaskForBundleIdentifier:' "$RH" || fail 'Router does not answer the retained background-task commands'
if grep -Fq 'retainedBackgroundTasks;' "$RH"; then fail 'Router exposes the retained background-task dictionary again'; fi
if grep -Eq '\.retainedBackgroundTasks\b' "$SERVICE" "$ROOT"/SmallWindow/Service/*.inc; then fail 'a slice reaches the retained background-task dictionary instead of the Router commands'; fi
# 2026-09-23 audit A05: one removal per cleanup, through the slice's own Router; a cleanup that looked earlier names the task it saw.
if grep -Eq '(root|self\.router)\.routingComponent removeRetainedBackgroundTask' "$ROOT"/SmallWindow/Service/*.inc; then fail 'a cleanup removes the same retained task a second time through the root'; fi
grep -Fq 'removeRetainedBackgroundTask:retainedTask forBundleIdentifier:bundleIdentifier' "$ROOT/SmallWindow/Service/MFSmallWindowService+RoleContracts.inc" || fail 'the destroyed-scene cleanup does not name the retained task it saw'
# The witness lives on the lock-state recovery controller (audit D19 follow-up).
LRH="$ROOT/SmallWindow/Service/MFSmallWindowLockRecoveryController.h"
grep -Fq 'MFSmallWindowWorker *witnessWorker' "$LRH" || \
    fail 'Router lock-recovery witness must use typed Worker identity'
if grep -Fq 'weak, nullable) id witnessWorker' "$LRH"; then
    fail 'Router lock-recovery witness regressed to an untyped object'
fi
echo 'PASS SmallWindow Router/Worker ownership source wiring'
