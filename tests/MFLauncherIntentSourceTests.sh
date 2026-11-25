#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_HEADER="$MF_PROJECT_DIR/SmallWindow/Interaction/MFSmallWindowLauncherController.h"
MF_LAUNCHER="$MF_PROJECT_DIR/SmallWindow/Interaction/MFSmallWindowLauncherController.m"
MF_SERVICE=$(mktemp /private/tmp/mf-small-window-launcher-intent.XXXXXX)
MF_ROUTER="$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowRouter.h"
trap 'rm -f "$MF_SERVICE"' EXIT HUP INT TERM
# Audit D14: the service text the pins read is the admission controller (the
# Router slice), the service, and the internal header both share.
sh "$MF_TEST_DIR/materialize_service_text.sh" > "$MF_SERVICE"
MF_LOCK="$MF_PROJECT_DIR/Runtime/MFSystemLockState.m"
MF_NOTIFICATION="$MF_PROJECT_DIR/Notification/MFNotificationSmallWindowController.m"
MF_CORNER="$MF_PROJECT_DIR/SmallWindow/Interaction/MFSystemCornerPanGestureRecognizer.m"
MF_MAKEFILE="$MF_PROJECT_DIR/Makefile"

fail() {
    echo "MFLauncherIntentSourceTests failed: $1" >&2
    exit 1
}

contains() {
    file=$1
    needle=$2
    label=$3
    grep -Fq -- "$needle" "$file" || fail "$label"
}

method_occurrence_region() {
    file=$1
    selector=$2
    occurrence=$3
    awk -v selector="$selector" -v occurrence="$occurrence" '
        index($0, selector) > 0 {
            count += 1
            if (count == occurrence) {
                capture = 1
            }
        }
        capture { print }
        capture && /^}/ { exit }
    ' "$file"
}

policy_region=$(sed -n \
    '/MFSmallWindowLauncherPortraitCornerGestureAllowed(/,/^}/p' "$MF_HEADER")
if printf '%s\n' "$policy_region" |
        grep -Fq 'inputSuppressedForTransition'; then
    fail "backend transition state must not be a portrait intent-capture gate"
fi

for method_spec in \
    'launcherWindowLevelState|1' \
    'showAppPanelForSource:|1' \
    'handleMorePanelSelection:|1' \
    'commitLaunchBundleIdentifier:|2'; do
    selector=${method_spec%|*}
    occurrence=${method_spec#*|}
    region=$(method_occurrence_region "$MF_LAUNCHER" "$selector" "$occurrence")
    if printf '%s\n' "$region" |
            grep -Fq 'inputSuppressedForTransition'; then
        fail "Launcher App intent method still rejects backend transition: $selector"
    fi
done

contains "$MF_LAUNCHER" 'self.pandaOrbButton.userInteractionEnabled = showPanda;' \
    "landscape Launcher intent must remain interactive during backend transactions"
# Audit D14 step 2: the admission state lives on the controller.
contains "$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowAdmissionController.h" 'pendingLauncherIntent;' \
    "the root admission controller must own one pending Launcher intent"
contains "$MF_SERVICE" 'root.pendingLauncherIntent = [[MFSmallWindowLauncherIntent alloc]' \
    "a newer Launcher selection must replace the prior pending intent"
contains "$MF_SERVICE" 'latestWins=1 sceneMutation=0' \
    "intent diagnostics must distinguish capture from Scene mutation"
contains "$MF_SERVICE" '@"router-transition"' \
    "Router transition must defer business commit without dropping intent"
contains "$MF_SERVICE" '@"lock-recovery-witness"' \
    "lock recovery witness must defer business commit without dropping intent"
contains "$MF_SERVICE" '@"lock-recovery-in-flight"' \
    "lock recovery execution must defer business commit without dropping intent"
contains "$MF_SERVICE" \
    '[self drainPendingLauncherIntentForReason:@"router-queue-empty"]' \
    "Router queue completion must drain the latest Launcher intent"
contains "$MF_SERVICE" \
    '@"lock-recovery-not-needed"' \
    "a rejected recovery must release a pending Launcher intent"
contains "$MF_SERVICE" \
    '@"lock-recovery-completed"' \
    "a completed recovery must release a pending Launcher intent"
contains "$MF_SERVICE" \
    '@"lock-recovery-witness-replaced"' \
    "a discarded recovery witness must not strand a pending Launcher intent"
contains "$MF_SERVICE" 'MFResolveSystemLockState(&lockRoute)' \
    "pending intent execution must revalidate the shared lock state"
contains "$MF_SERVICE" 'MFSystemOverlayBlocksLauncherInput(' \
    "pending intent execution must revalidate Launcher-specific overlays"
contains "$MF_SERVICE" 'exactRetainedBackgroundTask' \
    "retained exact Scene must be a first-class owner disposition"
contains "$MF_SERVICE" \
    '@"interactive-underlay-requires-direct-system-scene"' \
    "retained task restore must preserve the real interactive underlay"
contains "$MF_SERVICE" 'MFSmallWindowResolveOpenRoute(' \
    "retained task restore must use the explicit route policy"
contains "$MF_SERVICE" 'reason=external-workspace-route' \
    "an external Workspace launch must invalidate retained provenance"

# Audit D14: the admission controller's text comes first, so the slice's
# definition is the first occurrence (the service's forwarder follows later).
capture_region=$(method_occurrence_region "$MF_SERVICE" \
    'capturePendingLauncherIntentForBundleIdentifier:' 1)
for forbidden in 'openBundleIdentifier:' 'prepareSession' 'SurfaceLeaseBegin' \
    'routeFullscreenShrinkBundleIdentifier:'; do
    if printf '%s\n' "$capture_region" | grep -Fq "$forbidden"; then
        fail "intent capture must not mutate Scene/owner state: $forbidden"
    fi
done

contains "$MF_MAKEFILE" 'Runtime/MFSystemLockState.m' \
    "build must link the shared lock-state boundary"
for consumer in "$MF_NOTIFICATION" "$MF_LAUNCHER" "$MF_CORNER"; do
    # the notification module (audit D3) sits one directory above SmallWindow's layers
    grep -Fq '#import "../../Runtime/MFSystemLockState.h"' "$consumer" || grep -Fq '#import "../Runtime/MFSystemLockState.h"' "$consumer" ||
        fail "lock-state consumer must use the shared tri-state boundary: $consumer"
done
for forbidden in 'selector-unavailable-allow' 'contract-unavailable-allow' \
    'exception-allow' 'invocation-exception-allow'; do
    if grep -Fq "$forbidden" "$MF_LOCK" "$MF_NOTIFICATION" \
            "$MF_LAUNCHER" "$MF_CORNER"; then
        fail "unknown lock state must fail closed: $forbidden"
    fi
done

echo "MFLauncherIntentSourceTests passed"
