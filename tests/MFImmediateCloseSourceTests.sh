#!/bin/sh
set -eu

# Immediate-close regression contract for all three floating forms.

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_PRESENTING="$MF_PROJECT_DIR/SmallWindow/Presentation/MFSmallWindowPresenting.h"
MF_PRESENTER="$MF_PROJECT_DIR/SmallWindow/Presentation/MFSmallWindowShellPresenter.m"
MF_COORDINATOR_HEADER="$MF_PROJECT_DIR/SmallWindow/Core/MFSmallWindowCoordinator.h"
MF_COORDINATOR="$MF_PROJECT_DIR/SmallWindow/Core/MFSmallWindowCoordinator.m"
MF_ENVIRONMENT_HEADER="$MF_PROJECT_DIR/SmallWindow/System/MFSmallWindowOverlayState.h"
MF_ENVIRONMENT="$MF_PROJECT_DIR/SmallWindow/System/MFSmallWindowOverlayState.m"
MF_LAUNCHER="$MF_PROJECT_DIR/SmallWindow/Interaction/MFSmallWindowLauncherController.m"
MF_SERVICE=$(mktemp /private/tmp/mf-small-window-immediate-close.XXXXXX)
trap 'rm -f "$MF_SERVICE"' EXIT HUP INT TERM
# Audit D14: the service text the pins read is the admission controller (the
# Router slice), the service, and the internal header both share.
sh "$MF_TEST_DIR/materialize_service_text.sh" > "$MF_SERVICE"
# Audit D1: the worker close is the bundle session's override.
MF_BUNDLE_SESSION=$(mktemp /private/tmp/mf-small-window-immediate-close-session.XXXXXX)
sh "$MF_TEST_DIR/materialize_local_includes.sh" "$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowBundleSession.m" > "$MF_BUNDLE_SESSION"
MF_SCENE_PROVIDER="$MF_PROJECT_DIR/SmallWindow/Scene/MFIOS17SceneSessionProvider.m"
MF_BACKGROUND_TRANSITION="$MF_PROJECT_DIR/SmallWindow/Scene/MFSceneSystemBackgroundTransition.m"

fail() {
    echo "MFImmediateCloseSourceTests failed: $1" >&2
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

method_definition_region() {
    file=$1
    selector=$2
    awk -v selector="$selector" '
        /@implementation MFSmallWindow(Service|BundleSession)/ {
            implementation = 1
        }
        implementation && /^- \(/ && index($0, selector) > 0 {
            capture = 1
        }
        capture && /^- \(/ && index($0, selector) == 0 {
            exit
        }
        capture { print }
    ' "$file"
}

for file in "$MF_PRESENTING" "$MF_COORDINATOR_HEADER" "$MF_COORDINATOR" \
        "$MF_PRESENTER" "$MF_SERVICE"; do
    if grep -Eiq 'manualClosePark|ManualClosePark|manual-close-park|parkForManual' \
            "$file"; then
        fail "legacy reversible parking must be removed: $file"
    fi
done

contains "$MF_SERVICE" '@"manualClosePolicy": @"immediate-scene-background"' \
    "root diagnostics must publish the immediate close policy"
contains "$MF_PRESENTER" '@"manualClosePolicy": @"immediate-scene-background"' \
    "Presenter diagnostics must publish the immediate close policy"

close_region=$(method_definition_region "$MF_BUNDLE_SESSION" \
    'closeActiveWindowWithReason:')
for required in 'coordinator.state == MFSmallWindowStateLightweight' \
    'coordinator.state == MFSmallWindowStateMini' \
    'coordinator.state == MFSmallWindowStateEdgeHidden' \
    '[self beginKeepAliveCloseForCoordinator:coordinator'; do
    if ! printf '%s\n' "$close_region" | grep -Fq "$required"; then
        fail "all three forms must enter immediate keepalive close: $required"
    fi
done
if printf '%s\n' "$close_region" | grep -Fq 'manual-control'; then
    fail "manual close must not retain a reason-specific delay branch"
fi

if printf '%s\n' "$close_region" | grep -Eq 'restoreExpectedUnderlayAfterBootstrapFailure|MFReturnToHomeScreenWithCompletion|MFOpenApplicationWithSystemWorkspace'; then
    fail 'explicit close must preserve current workspace even without a coordinator'
fi

begin_region=$(method_definition_region "$MF_SERVICE" \
    'beginKeepAliveCloseForCoordinator:')
stop_line=$(printf '%s\n' "$begin_region" |
    grep -n 'stopProtectingSession:session' | head -1 | cut -d: -f1)
underlay_line=$(printf '%s\n' "$begin_region" |
    grep -n 'preserveCurrentWorkspaceForKeepAliveCloseBundleIdentifier:' |
    head -1 | cut -d: -f1)
release_line=$(printf '%s\n' "$begin_region" |
    grep -n 'closePreservingApplicationTaskWithCompletion:' |
    head -1 | cut -d: -f1)
if [ -z "$stop_line" ] || [ -z "$underlay_line" ] ||
   [ -z "$release_line" ] || [ "$stop_line" -ge "$underlay_line" ] ||
   [ "$underlay_line" -ge "$release_line" ]; then
    fail "close must unprotect, preserve current Workspace, then release Presenter"
fi

for required in 'keepAliveCloseInFlight' \
    'keepAliveCloseSupersededByLauncher' \
    '@"keepalive-close-superseded-by-launcher"' \
    'preserveCurrentWorkspaceForKeepAliveCloseBundleIdentifier:' \
    '@"close-current-workspace-preserved"' \
    '@"ownerObservationCompletedBeforeRouterUnlock": @YES' \
    '@"ownerObservationBlockingRouter": @NO' \
    '[self recordReportEvent:@"closed-keepalive"'; do
    if ! grep -Fq "$required" "$MF_SERVICE"; then
        fail "every keepalive close must support launcher supersede: $required"
    fi
done
preserve_region=$(method_definition_region "$MF_SERVICE" 'preserveCurrentWorkspaceForKeepAliveCloseBundleIdentifier:')
if printf '%s\n' "$preserve_region" | grep -Eq 'MFReturnToHomeScreenWithCompletion|MFOpenApplicationWithSystemWorkspace'; then
    fail 'ordinary close must not activate Home or its historical underlay'
fi
contains "$MF_SERVICE" \
    'if (transitionWorker.routingComponent.keepAliveCloseInFlight) {' \
    "same-bundle and different-bundle intents must share keepalive acceleration"
if grep -Fq 'transitionWorker.routingComponent.keepAliveCloseInFlight &&' "$MF_SERVICE"; then
    fail "keepalive acceleration must not remain gated to a different bundle"
fi
supersede_line=$(printf '%s\n' "$begin_region" |
    grep -n 'BOOL supersededByLauncher =' |
    head -1 | cut -d: -f1)
release_line=$(printf '%s\n' "$begin_region" |
    grep -n 'if (exactIdentity && (systemBackgroundCommitted || workspaceRetained))' |
    head -1 | cut -d: -f1)
if [ -z "$supersede_line" ] || [ -z "$release_line" ] ||
   [ "$supersede_line" -le "$release_line" ]; then
    fail "launcher supersede may unlock only after exact system background commit"
fi
if printf '%s\n' "$begin_region" |
        grep -Fq 'if (self.routingComponent.keepAliveCloseSupersededByLauncher)'; then
    fail "launcher supersede must not bypass exact background confirmation"
fi
if grep -Fq 'pollKeepAliveCloseForSession:' "$MF_SERVICE"; then
    fail "keepalive close must not retain the recurring owner poll"
fi
for required in \
    '@"closed-system-background-failed-after-visual-detach"' \
    '[root.routingComponent.retainedBackgroundTasks removeObjectForKey:bundleIdentifier]' \
    '@"visualShellDetachedSynchronously": @YES' \
    '@"applicationTaskRetentionClaimed": @NO' \
    '@"retainedProvenancePublished": @NO'; do
    if ! printf '%s\n' "$begin_region" | grep -Fq "$required"; then
        fail "rejected system background commit must not publish hot-retain provenance: $required"
    fi
done
if grep -Fq '@"closed-keepalive-owner-indeterminate"' "$MF_SERVICE"; then
    fail "legacy indeterminate timeout must not be treated as retained keepalive"
fi

for required in 'MFSceneSystemBackgroundTransitionPerform(' \
    '@"updateSettings:withTransitionContext:"' \
    '@"updateSettingsWithBlock:"' \
    '@"setForeground:"' \
    '@"setBackgrounded:"' \
    '@"systemBackgroundReadback"' \
    '@"systemLifecycleReadback"' \
    '@"exactIdentityPreserved"' \
    '@"boundedCompletionVerificationUsed"' \
    '@"recurringOwnerPollUsed"'; do
    contains "$MF_BACKGROUND_TRANSITION" "$required" \
        "shared component must commit and verify the exact system background transaction: $required"
done

coordinator_close_region=$(method_occurrence_region "$MF_COORDINATOR" \
    'closePreservingApplicationTaskWithCompletion:' 2)
detach_line=$(printf '%s\n' "$coordinator_close_region" |
    grep -n 'detachHostViewForRequest:request' | head -1 | cut -d: -f1)
background_line=$(printf '%s\n' "$coordinator_close_region" |
    grep -n '\[session preserveApplicationTaskWithCompletion:' |
    head -1 | cut -d: -f1)
if [ -z "$detach_line" ] || [ -z "$background_line" ] ||
   [ "$detach_line" -ge "$background_line" ]; then
    fail "visual Shell detach must complete before asynchronous Scene backgrounding"
fi
contains "$MF_COORDINATOR" \
    'it must never leave an empty black Shell onscreen' \
    "keepalive close must document the irreversible visual boundary"

contains "$MF_SERVICE" 'BOOL retainedIdentityExact =' \
    "background retention must verify the strongly retained Scene/handle/process chain"
contains "$MF_SERVICE" 'globalIdentityNotEnumerated' \
    "a completed background Scene may leave the active manager without becoming a different owner"

for required in 'enqueueLatestPendingOpenRequest:' \
    'supersedePendingOpenContinuationsWithReason:' \
    '@"internalReplacementReplay": @YES' \
    'latestWins=1 pending=%lu'; do
    contains "$MF_SERVICE" "$required" \
        "router open requests must use one latest-wins user intent: $required"
done
if grep -Fq 'self.routingComponent.pendingOpenRequests.count >= 8' "$MF_SERVICE"; then
    fail "router must not preserve the legacy eight-request activation backlog"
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
if grep -Fq 'queuedIntentMatchesSelection' "$MF_SERVICE"; then
    fail "legacy parked-intent replay must remain removed"
fi

echo "MFImmediateCloseSourceTests passed"
