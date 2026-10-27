#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_SERVICE=$(mktemp /private/tmp/mf-small-window-performance.XXXXXX)
MF_PLATFORM_ADAPTER=$(mktemp /private/tmp/mf-platform-performance.XXXXXX)
trap 'rm -f "$MF_SERVICE" "$MF_PLATFORM_ADAPTER"' EXIT HUP INT TERM
# Audit D14 / D1: the service text the pins read is the admission controller, the
# service, the bundle session and the internal header they share.
sh "$MF_TEST_DIR/materialize_service_text.sh" > "$MF_SERVICE"
sh "$MF_TEST_DIR/materialize_local_includes.sh" \
    "$MF_PROJECT_DIR/QuickReply/App/MFPlatformQuickReplyRuntime.m" \
    > "$MF_PLATFORM_ADAPTER"
MF_BRIDGE="$MF_PROJECT_DIR/Runtime/MFInterprocessBridgeCore.m"
MF_FOREGROUND="$MF_PROJECT_DIR/Barrage/MFForegroundBarrageClient.m"
MF_SCENE_PUBLISHER="$MF_PROJECT_DIR/Runtime/MFAppSceneStatePublisher.m"
MF_ABI_DIAGNOSTIC="$MF_PROJECT_DIR/QuickReply/App/MFPlatformConversationABIDiagnosticProbe.m"
MF_HOOK_COORDINATOR="$MF_PROJECT_DIR/QuickReply/App/MFPlatformQuickReplyHookCoordinator.m"

fail() {
    echo "MFPerformanceSourceTests failed: $1" >&2
    exit 1
}

contains() {
    file=$1
    needle=$2
    label=$3
    grep -Fq -- "$needle" "$file" || fail "$label"
}

excludes() {
    file=$1
    needle=$2
    label=$3
    if grep -Fq -- "$needle" "$file"; then
        fail "$label"
    fi
}

method_region() {
    file=$1
    selector=$2
    awk -v selector="$selector" '
        /@implementation MFSmallWindowService/ { implementation = 1 }
        implementation && /^- \(/ && index($0, selector) > 0 {
            capture = 1
        }
        capture && /^- \(/ && index($0, selector) == 0 { exit }
        capture { print }
    ' "$file"
}

timeline_region=$(method_region "$MF_SERVICE" \
    'sampleSurfaceTimelineForCoordinator:')
for required in \
    'MFSmallWindowOpenTransactionStateCommitted' \
    '[self.context.surfaceTimelineSamples addObject:@{' \
    'if (openCommitted) {' \
    '[self persistActiveReport];' \
    'return;' \
    '[self sampleSurfaceTimelineForCoordinator:coordinator'; do
    if ! printf '%s\n' "$timeline_region" | grep -Fq "$required"; then
        fail "surface timeline must stop after one committed sample: $required"
    fi
done
commit_line=$(printf '%s\n' "$timeline_region" |
    grep -n 'if (openCommitted) {' | head -1 | cut -d: -f1)
reschedule_line=$(printf '%s\n' "$timeline_region" |
    grep -n '\[self sampleSurfaceTimelineForCoordinator:coordinator' |
    tail -1 | cut -d: -f1)
if [ -z "$commit_line" ] || [ -z "$reschedule_line" ] ||
   [ "$commit_line" -ge "$reschedule_line" ]; then
    fail "committed timeline stop must precede the recurring reschedule"
fi

# The root's reporting is MFSmallWindowReportingController's own (the Router
# command interface, third step, 2026-10-27); the service keeps a forwarder.
request_region=$(sed -n '/^- (void)requestRootActiveSessionIndexPersist {/,/^}/p' \
    "$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowReportingController.inc")
for required in \
    'rootActiveSessionIndexPersistScheduled' \
    'rootActiveSessionIndexPersistGeneration' \
    'MFRootActiveSessionIndexPersistCoalescingInterval' \
    'dispatch_after' \
    '[self persistRootActiveSessionIndex];'; do
    if ! printf '%s\n' "$request_region" | grep -Fq "$required"; then
        fail "nonterminal root reports must coalesce: $required"
    fi
done
contains "$MF_SERVICE" \
    'self.rootActiveSessionIndexPersistGeneration += 1;' \
    "explicit root writes must invalidate delayed diagnostic writes"
contains "$MF_SERVICE" '@"surfaceTimelineStopsAtOpenCommit": @YES' \
    "reports must publish the bounded timeline contract"
contains "$MF_SERVICE" 'scheduleSurfaceReadinessForCoordinator:' \
    "surface admission must use one coalesced event/watchdog scheduler"
contains "$MF_SERVICE" 'surfaceReadinessScheduleGeneration' \
    "a foreground geometry event must invalidate the pending watchdog check"
contains "$MF_SERVICE" 'NSTimeInterval watchdogDelay = elapsed < 1.0 ? 0.05' \
    "surface readiness must back off after the initial native-layer interval"
contains "$MF_SERVICE" 'MFSceneStateDidChangeNotification' \
    "client geometry publication must wake surface admission immediately"
contains "$MF_SERVICE" '(int64_t)(0.25 * NSEC_PER_SEC)' \
    "diagnostic surface sampling must remain low-frequency and bounded"

for required in \
    'MFInterprocessForegroundStateSemanticallyEqual(' \
    'semanticStateChanged =' \
    'MFBridgeForeground().latestForegroundState = publishedState;' \
    'publishedState != nil && semanticStateChanged'; do
    contains "$MF_BRIDGE" "$required" \
        "semantic foreground updates must avoid redundant Launcher work: $required"
done
excludes "$MF_SCENE_PUBLISHER" 'timerWithTimeInterval:1.0' \
    "foreground geometry must not retain a permanent one-second heartbeat"
contains "$MF_SCENE_PUBLISHER" 'UISceneWillDeactivateNotification' \
    "Scene deactivation must publish event-driven foreground state"
contains "$MF_SCENE_PUBLISHER" 'UIWindowDidBecomeKeyNotification' \
    "key-window changes must publish event-driven foreground state"
contains "$MF_SCENE_PUBLISHER" 'if (!changed && !forceRefresh && [MFSceneStateBridge hasForegroundStateDeliveryForGeneration:' \
    "ordinary unchanged geometry must use delivery dedup; explicit receiver/foreground refresh may resample"

# Historical fixed private-call counts describe one candidate, not a
# performance invariant. Scheduling/coalescing and lifecycle checks here
# protect current behavior; exact ABI contracts have their own tests.

# P1A's capability resolver runs only in the passive diagnostic loop.  A
# single metadata resolver/log pair must not create a production getter, typed
# IMP send, objc message, or a second lifecycle hook.
[ "$(grep -Fc 'MFABICapabilityResolve(' "$MF_ABI_DIAGNOSTIC")" -eq 1 ] ||
    fail 'capability shadow must retain one diagnostic resolver call site'
[ "$(grep -Fc 'abi-capability-190 event=shadow' "$MF_ABI_DIAGNOSTIC")" -eq 1 ] ||
    fail 'capability shadow must retain one diagnostic log call site'
[ "$(grep -Fc 'MFPrivateABIInstallHook(@"platform-quick-reply-hook-coordinator", UIViewController.class, @selector(viewDidAppear:)' "$MF_HOOK_COORDINATOR")" -eq 1 ] ||
    fail 'capability shadow must not add a UIViewController hook install'

echo "MFPerformanceSourceTests passed"
