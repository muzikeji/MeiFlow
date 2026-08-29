#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_SERVICE=$(mktemp /private/tmp/mf-small-window-performance.XXXXXX)
MF_PLATFORM_ADAPTER=$(mktemp /private/tmp/mf-platform-performance.XXXXXX)
MF_PLATFORM_BASE_ADAPTER=$(mktemp /private/tmp/mf-platform-base-performance.XXXXXX)
MF_PLATFORM_BASE_DIR=$(mktemp -d /private/tmp/mf-platform-base-tree.XXXXXX)
trap 'rm -f "$MF_SERVICE" "$MF_PLATFORM_ADAPTER" "$MF_PLATFORM_BASE_ADAPTER"; rm -r "$MF_PLATFORM_BASE_DIR"' EXIT HUP INT TERM
sh "$MF_TEST_DIR/materialize_local_includes.sh" \
    "$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowService.m" > "$MF_SERVICE"
sh "$MF_TEST_DIR/materialize_local_includes.sh" \
    "$MF_PROJECT_DIR/QuickReply/MFPlatformQuickReplyRuntime.m" \
    > "$MF_PLATFORM_ADAPTER"
git -C "$MF_PROJECT_DIR" archive \
    3ff005a0f920df64bb2745d06cd357c1f10d03b7 QuickReply |
    tar -xf - -C "$MF_PLATFORM_BASE_DIR"
sh "$MF_TEST_DIR/materialize_local_includes.sh" \
    "$MF_PLATFORM_BASE_DIR/QuickReply/MFPlatformQuickReplyRuntime.m" \
    > "$MF_PLATFORM_BASE_ADAPTER"
MF_BRIDGE="$MF_PROJECT_DIR/Runtime/MFInterprocessBridgeCore.m"
MF_FOREGROUND="$MF_PROJECT_DIR/Barrage/MFForegroundBarrageClient.m"
MF_SCENE_PUBLISHER="$MF_PROJECT_DIR/Barrage/MFAppSceneStatePublisher.m"
MF_ABI_DIAGNOSTIC="$MF_PROJECT_DIR/QuickReply/MFPlatformConversationABIDiagnosticProbe.m"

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

request_region=$(method_region "$MF_SERVICE" \
    'requestRootActiveSessionIndexPersist')
for required in \
    'rootActiveSessionIndexPersistScheduled' \
    'rootActiveSessionIndexPersistGeneration' \
    'MFRootActiveSessionIndexPersistCoalescingInterval' \
    'dispatch_after' \
    '[root persistRootActiveSessionIndex];'; do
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
    'MFBridgeLatestForegroundState = publishedState;' \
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
contains "$MF_SCENE_PUBLISHER" 'if (!changed) {' \
    "foreground publication must be gated by semantic geometry change"

# Candidate 189 is observer-only.  Compare all production private getter
# helpers, typed IMP sends, and objc_msgSend references against the exact Task
# 3 base instead of assuming that a metadata-only diff added no call site.
private_call_counts() {
    perl -0777 -ne '
        $getters = () =
            /MFObservedInvoke(?:Object|ClassObject|Block|SignedInteger|UnsignedInteger(?:WithTypes)?|Bool)Getter\s*\(/g;
        $messages = () = /\bobjc_msgSend(?:Super)?\b/g;
        $imps = () =
            /\(\([A-Za-z_][^;{}]*?\(\*\)\([^;{}]*?\)\)\(void \*\)[^;{}]*?\)\s*\(/gs;
        print "getters=$getters typedIMPs=$imps objcMessages=$messages\n";
    ' "$1"
}

base_private_calls=$(private_call_counts "$MF_PLATFORM_BASE_ADAPTER")
current_private_calls=$(private_call_counts "$MF_PLATFORM_ADAPTER")
[ "$base_private_calls" = \
    'getters=92 typedIMPs=22 objcMessages=1' ] ||
    fail "Task 3 private-call baseline changed unexpectedly: $base_private_calls"
[ "$current_private_calls" = "$base_private_calls" ] ||
    fail "candidate-189 increased production private call sites: base=$base_private_calls current=$current_private_calls"

# P1A's capability resolver runs only in the passive diagnostic loop.  A
# single metadata resolver/log pair must not create a production getter, typed
# IMP send, objc message, or a second lifecycle hook.
[ "$(grep -Fc 'MFABICapabilityResolve(' "$MF_ABI_DIAGNOSTIC")" -le 1 ] ||
    fail 'capability shadow must not duplicate diagnostic resolver call sites'
[ "$(grep -Fc 'abi-capability-190 event=shadow' "$MF_ABI_DIAGNOSTIC")" -le 1 ] ||
    fail 'capability shadow must not duplicate diagnostic log call sites'
[ "$(grep -Fc 'MSHookMessageEx(baseController, @selector(viewDidAppear:)' "$MF_PLATFORM_ADAPTER")" -eq 1 ] ||
    fail 'capability shadow must not add a UIViewController hook install'

echo "MFPerformanceSourceTests passed"
