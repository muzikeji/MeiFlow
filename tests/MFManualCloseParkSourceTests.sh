#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_PRESENTING="$MF_PROJECT_DIR/SmallWindow/MFSmallWindowPresenting.h"
MF_PRESENTER="$MF_PROJECT_DIR/SmallWindow/MFFlymeWindowShellPresenter.m"
MF_COORDINATOR_HEADER="$MF_PROJECT_DIR/SmallWindow/MFSmallWindowCoordinator.h"
MF_COORDINATOR="$MF_PROJECT_DIR/SmallWindow/MFSmallWindowCoordinator.m"
MF_ENVIRONMENT_HEADER="$MF_PROJECT_DIR/SmallWindow/MFSmallWindowEnvironment.h"
MF_ENVIRONMENT="$MF_PROJECT_DIR/SmallWindow/MFSmallWindowEnvironment.m"
MF_LAUNCHER="$MF_PROJECT_DIR/SmallWindow/MFSmallWindowLauncherController.m"
MF_SERVICE="$MF_PROJECT_DIR/SmallWindow/MFSmallWindowService.m"

fail() {
    echo "MFManualCloseParkSourceTests failed: $1" >&2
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

contains "$MF_PRESENTING" 'parkHostViewForManualCloseForRequest:' \
    "Presenter protocol must expose reversible manual-close parking"
contains "$MF_PRESENTING" 'restoreHostViewFromManualCloseParkForRequest:' \
    "Presenter protocol must expose exact parked restoration"
contains "$MF_COORDINATOR_HEADER" 'manualCloseParked' \
    "Coordinator must own an explicit manual-close parked substate"
contains "$MF_COORDINATOR_HEADER" 'parkForManualCloseWithError:' \
    "Coordinator must enter parking without closing the Scene"
contains "$MF_COORDINATOR_HEADER" 'restoreFromManualCloseParkWithError:' \
    "Coordinator must restore the exact parked presentation"
contains "$MF_COORDINATOR" \
    'BOOL floatingState = self.state == MFSmallWindowStateLightweight;' \
    "reversible parking must stay scoped to the proven double-tap Lightweight path"
contains "$MF_PRESENTER" 'manualCloseParked' \
    "Presenter diagnostics/input must distinguish a parked shell"
contains "$MF_PRESENTER" \
    '!self.manualCloseParked &&' \
    "parking a Mini must withdraw its system-global input publication"

park_region=$(sed -n \
    '/parkForManualCloseWithError:/,/^}/p' "$MF_COORDINATOR")
for forbidden in 'preserveApplicationTaskWithCompletion:' \
    'closeWithCompletion:' 'detachHostViewForRequest:'; do
    if printf '%s\n' "$park_region" | grep -Fq "$forbidden"; then
        fail "parking must not perform irreversible owner/presenter close: $forbidden"
    fi
done

restore_region=$(method_occurrence_region "$MF_SERVICE" \
    'restoreParkedManualCloseForBundleIdentifier:' 2)
for required in 'record.sceneToken isEqualToString:sceneToken' \
    'record.handleToken isEqualToString:handleToken' \
    'record.processToken isEqualToString:processToken' \
    '@"presenterRecreated": @NO' \
    '@"sceneMutation": @NO'; do
    if ! printf '%s\n' "$restore_region" | grep -Fq "$required"; then
        fail "park restore is missing exact same-Scene contract: $required"
    fi
done
for forbidden in 'prepareSessionForRequest:' 'openBundleIdentifier:' \
    'routeOpenBundleIdentifier:'; do
    if printf '%s\n' "$restore_region" | grep -Fq "$forbidden"; then
        fail "same-bundle park restore must not create or acquire a Scene: $forbidden"
    fi
done

contains "$MF_SERVICE" '@"manual-close-parked"' \
    "manual close must report the reversible boundary"
contains "$MF_SERVICE" '@"manual-close-grace-expired"' \
    "parked close must have a bounded hard-close fallback"
contains "$MF_SERVICE" '@"manual-close-parked-restored"' \
    "same-bundle selection must report exact parked restoration"
contains "$MF_SERVICE" 'MFManualCloseParkGraceSeconds' \
    "manual-close grace must be a single named policy"
contains "$MF_SERVICE" 'restoreParkedManualCloseForBundleIdentifier:' \
    "Router must attempt same-bundle restore before generic deferral"

for required in 'keepAliveCloseInFlight' \
    'keepAliveCloseSupersededByLauncher' \
    '@"keepalive-close-superseded-by-launcher"' \
    'requestUnderlayRestorationForKeepAliveCloseBundleIdentifier:' \
    '@"close-underlay-restoration-requested"' \
    'MFReturnToHomeScreenWithCompletion' \
    'MFOpenApplicationWithSystemWorkspace' \
    '@"ownerObservationCompletedBeforeRouterUnlock": @YES' \
    '@"ownerObservationBlockingRouter": @NO' \
    '[self recordReportEvent:@"closed-keepalive"'; do
    if ! grep -Fq "$required" "$MF_SERVICE"; then
        fail "every keepalive close must support launcher supersede: $required"
    fi
done
contains "$MF_SERVICE" \
    '} else if (transitionWorker.keepAliveCloseInFlight) {' \
    "same-bundle and different-bundle intents must share keepalive acceleration"
if grep -Fq 'transitionWorker.keepAliveCloseInFlight &&' "$MF_SERVICE"; then
    fail "keepalive acceleration must not remain gated to a different bundle"
fi
poll_region=$(method_occurrence_region "$MF_SERVICE" \
    'pollKeepAliveCloseForSession:' 3)
supersede_line=$(printf '%s\n' "$poll_region" |
    grep -n 'BOOL supersededByLauncher =' |
    head -1 | cut -d: -f1)
release_line=$(printf '%s\n' "$poll_region" |
    grep -n 'if (nextConsecutive >= 2)' |
    head -1 | cut -d: -f1)
if [ -z "$supersede_line" ] || [ -z "$release_line" ] ||
   [ "$supersede_line" -le "$release_line" ]; then
    fail "launcher supersede may unlock only after exact background confirmation"
fi
if printf '%s\n' "$poll_region" |
        grep -Fq 'if (self.keepAliveCloseSupersededByLauncher)'; then
    fail "launcher supersede must not bypass exact background confirmation"
fi
for required in \
    '@"closed-keepalive-owner-indeterminate-failed-closed"' \
    '[root.retainedBackgroundTasks removeObjectForKey:bundleIdentifier]' \
    '@"exactSessionRetained": @NO' \
    '@"applicationTaskRetentionClaimed": @NO' \
    '@"retainedProvenancePublished": @NO'; do
    if ! printf '%s\n' "$poll_region" | grep -Fq "$required"; then
        fail "indeterminate owner timeout must not publish hot-retain provenance: $required"
    fi
done
if grep -Fq '@"closed-keepalive-owner-indeterminate"' "$MF_SERVICE"; then
    fail "legacy indeterminate timeout must not be treated as retained keepalive"
fi

contains "$MF_ENVIRONMENT_HEADER" 'MFSystemOverlayBlocksLauncherInput' \
    "Launcher overlay admission must be distinct from visual occlusion"
contains "$MF_ENVIRONMENT" '@"authenticated-outgoing-coversheet-allow"' \
    "explicitly unlocked outgoing CoverSheet must not block Launcher input"
contains "$MF_ENVIRONMENT" 'MFSystemOverlayObserveLockState' \
    "outgoing CoverSheet allowance must require a real lock-to-unlock edge"
contains "$MF_ENVIRONMENT" 'authenticatedUnlockGraceActive' \
    "Launcher overlay diagnostics must distinguish bounded unlock grace"
contains "$MF_ENVIRONMENT" \
    '!MFSystemOverlayLastUnlocked && unlocked' \
    "an initial unlocked sample must not arm the CoverSheet exception"
contains "$MF_ENVIRONMENT" \
    'onlyOutgoingCoverSheet && unlockGraceActive' \
    "active Notification Center/Control Center must not use unlock allowance"
contains "$MF_ENVIRONMENT" '@"control-center"' \
    "Control Center must remain distinguishable from outgoing CoverSheet"
contains "$MF_SERVICE" 'MFSystemOverlayObserveCoverSheetHidden();' \
    "a completed unlock animation must revoke the CoverSheet exception"
contains "$MF_LAUNCHER" 'MFSystemOverlayBlocksLauncherInput(' \
    "global corner admission must use the Launcher-specific overlay policy"

contains "$MF_SERVICE" 'event=deferred-transient' \
    "transient lock/overlay state must retain the latest intent"
contains "$MF_SERVICE" 'event=cancelled-permanent' \
    "permanent intent invalidation must remain explicit"
contains "$MF_SERVICE" 'schedulePendingLauncherIntentDrainForReason:' \
    "transient intent state must receive a bounded recheck"
contains "$MF_SERVICE" 'MFLauncherIntentMaximumAgeSeconds' \
    "pending intents must expire instead of replaying indefinitely"
contains "$MF_SERVICE" 'queuedIntentMatchesSelection' \
    "scheduled parked retries must not refresh capturedAt and defeat TTL"

echo "MFManualCloseParkSourceTests passed"
