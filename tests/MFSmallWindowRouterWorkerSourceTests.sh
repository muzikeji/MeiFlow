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
    'SmallWindow/Service/MFSmallWindowWorker.m' \
    'SmallWindow/Service/MFSmallWindowFacadeLookup.m'; do
    grep -Fq "$entry" "$MAKE" || fail "Makefile does not compile $entry"
done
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
for symbol in serviceFacadeForBundleIdentifier serviceFacadeWorkersSnapshot \
    serviceFacadeBundleIdentifiersSnapshot detachWorker; do
    grep -Fq "$symbol" "$RH" || fail "Router is missing derived façade lookup contract: $symbol"
done
grep -Fq 'MFSmallWindowFacadeLookup' "$SERVICE" || \
    fail 'Service does not expose the derived façade lookup compatibility view'
grep -Fq 'bindServiceFacade' "$WH" "$WM" || \
    fail 'Worker does not own façade binding lifecycle'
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
grep -Fq 'pendingLauncherInteractionEvents' "$RH" || fail 'Router does not declare the root launcher interaction queue'
if grep -Eq '@property[^;]*retainedBackgroundTasks|_retainedBackgroundTasks|self\.retainedBackgroundTasks' "$WH" "$WM"; then
    fail 'Worker still owns retained background-task storage; Router is the root indexed owner'
fi
grep -Fq 'retainedBackgroundTasks' "$RH" || fail 'Router does not declare retained background-task storage'
grep -Fq 'MFSmallWindowWorker *lockStateRecoveryWitnessWorker' "$RH" || \
    fail 'Router lock-recovery witness must use typed Worker identity'
if grep -Fq 'weak, nullable) id lockStateRecoveryWitnessWorker' "$RH"; then
    fail 'Router lock-recovery witness regressed to an untyped object'
fi
echo 'PASS SmallWindow Router/Worker ownership source wiring'
