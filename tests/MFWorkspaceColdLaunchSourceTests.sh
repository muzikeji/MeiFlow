#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_OPEN="$MF_PROJECT_DIR/SmallWindow/MFSmallWindowService+OwnerResolution-02-Open.inc"
MF_REPORTING="$MF_PROJECT_DIR/SmallWindow/MFSmallWindowService+Reporting.inc"
MF_LIFECYCLE="$MF_PROJECT_DIR/SmallWindow/MFSmallWindowService+Router-01-Lifecycle.inc"
MF_TRANSACTION="$MF_PROJECT_DIR/SmallWindow/MFSmallWindowOpenTransaction.m"
MF_HANDOFF_SESSION="$MF_PROJECT_DIR/SmallWindow/MFSceneSurfaceHandoffSession.m"
MF_BACKGROUND_TRANSITION="$MF_PROJECT_DIR/SmallWindow/MFSceneSystemBackgroundTransition.m"
MF_UNDERLAY_SHIELD="$MF_PROJECT_DIR/SmallWindow/MFStartupUnderlayShield.m"
MF_STARTUP_ROLE="$MF_PROJECT_DIR/SmallWindow/MFSmallWindowStartupRoleGeometry.c"

fail() {
    echo "MFWorkspaceColdLaunchSourceTests failed: $1" >&2
    exit 1
}

require() {
    grep -Fq -- "$2" "$1" || fail "$3"
}

reject() {
    if grep -Fq -- "$2" "$1"; then
        fail "$3"
    fi
}

for required in \
    'beginWorkspaceColdLaunchForBundleIdentifier:' \
    'workspace-cold-launch-started-v130' \
    'MFOpenApplicationWithSystemWorkspace(' \
    'normalSystemWorkspaceLaunch' \
    'directColdSceneFactoryUsed' \
    'workspace-cold-scene-ready-v130' \
    'MFSmallWindowSurfaceOwnerWorkspaceFull' \
    'MFSmallWindowSurfaceOwnerMeiFlowFloating' \
    'bindExpectedSceneIdentifier:' \
    'beginHomeUnderlayDemotionForBundleIdentifier:' \
    'exactSceneOnly:YES' \
    'createsSecondScene'; do
    require "$MF_OPEN" "$required" \
        "cold launch must carry one system Scene through owner transfer: $required"
done

reject "$MF_OPEN" 'exactSceneOnly:NO' \
    "production owner resolution must not call the direct cold Scene factory"
require "$MF_OPEN" 'obscuresWorkspace:YES' \
    "the system primary intermediate must be covered before Workspace open"
require "$MF_OPEN" 'requestWorkspaceReleaseUnderlayForBundleIdentifier:' \
    "cold owner transfer must restore the captured underlay"
require "$MF_OPEN" 'directColdSceneFactoryFallback' \
    "failure must not silently return to the incomplete direct cold route"
require "$MF_REPORTING" 'MFStartupUnderlayShieldCreateView(' \
    "the bounded transition cover must delegate complete underlay capture"
require "$MF_REPORTING" 'window.passThroughBackgroundView = obscuresWorkspace ? nil' \
    "the bounded bootstrap cover must own input while Workspace is primary"
if sed -n '1,/^- (void)reconcileStartupCoverForBundleIdentifier:/p' \
        "$MF_REPORTING" | grep -Fq 'UIColor.blackColor'; then
    fail "the startup cover must not paint a full-screen black fallback"
fi
for required in \
    'ordered-same-scene-window-composite-v168' \
    'candidate.windowLevel <=' \
    'snapshotViewAfterScreenUpdates:NO' \
    'startup-underlay-candidate-v168' \
    'startup-underlay-shield-v168' \
    '@"backgroundColor": @"clear"' \
    '@"privateWallpaperClassGuessed": @NO' \
    '@"privateSelectorInvoked": @NO' \
    '@"longLivedSnapshot": @NO'; do
    require "$MF_UNDERLAY_SHIELD" "$required" \
        "168 underlay shield must compose actual same-scene windows without guessing wallpaper ABI: $required"
done
for forbidden in 'SBWallpaper' 'SBFWallpaper' 'wallpaperController' \
        'UICreateScreenImage'; do
    reject "$MF_UNDERLAY_SHIELD" "$forbidden" \
        "168 must not guess a private wallpaper/screenshot route: $forbidden"
done
for required in \
    'MFSmallWindowStartupRoleLightweight' \
    'MFSmallWindowStartupRoleMiniLeft' \
    'MFSmallWindowStartupRoleMiniRight' \
    'presentation.miniRoleScale' \
    'presentation.chromeHeight'; do
    require "$MF_STARTUP_ROLE" "$required" \
        "168 local card must resolve Lightweight and Mini from unified geometry: $required"
done
require "$MF_REPORTING" 'MFSmallWindowStartupRoleForContext(self.context)' \
    "startup role must follow the pending Lightweight/Mini contract"
require "$MF_REPORTING" '@"blackFallbackAllowed": @NO' \
    "underlay failure must reject before Workspace open instead of restoring black"
mini_stage_line=$(grep -n 'minimizeWithError:&initialMiniError' "$MF_OPEN" |
    head -1 | cut -d: -f1)
startup_reconcile_line=$(grep -n \
    'reconcileStartupCoverForBundleIdentifier:bundleIdentifier' "$MF_OPEN" |
    tail -1 | cut -d: -f1)
if [ -z "$mini_stage_line" ] || [ -z "$startup_reconcile_line" ] ||
   [ "$mini_stage_line" -ge "$startup_reconcile_line" ]; then
    fail "initial Mini must reach its final anchor before local-card reconciliation"
fi
for required in \
    'releaseWorkspaceBootstrapUnderlayCover' \
    'workspace-bootstrap-underlay-cover-released-v131' \
    'fullScreenSnapshotRemoved' \
    'smallCardRetained' \
    'window.passThroughBackgroundView = rootView'; do
    require "$MF_REPORTING" "$required" \
        "Home handoff must release the full-screen cover and retain only the small card: $required"
done
require "$MF_OPEN" '[self releaseWorkspaceBootstrapUnderlayCover];' \
    "the full-screen cover must be released only after system owner release evidence"
require "$MF_LIFECYCLE" 'scheduleWorkspaceColdLaunchForBundleIdentifier:' \
    "target App Scene events must wake the cold-launch transaction"
require "$MF_TRANSACTION" 'identityWasUnbound' \
    "the system-created Scene identity must bind exactly once"

cold_ready_region=$(sed -n \
    '/if (ready) {/,/if (elapsed >= MFWorkspaceColdLaunchMaximumDuration)/p' \
    "$MF_OPEN")
for required in \
    'self.context.activeOpenUsesSceneSurfaceHandoff = YES;' \
    'MFSmallWindowOpenTransactionStatePreparingPresenter' \
    '[self continueOpeningBundleIdentifier:bundleIdentifier' \
    '@"workspace-cold-handoff-armed-v166"' \
    '[self beginHomeUnderlayDemotionForBundleIdentifier:bundleIdentifier'; do
    printf '%s\n' "$cold_ready_region" | grep -Fq -- "$required" ||
        fail "166 cold ready must arm the exact handoff before requesting Home: $required"
done
continue_line=$(printf '%s\n' "$cold_ready_region" |
    grep -Fn '[self continueOpeningBundleIdentifier:bundleIdentifier' |
    head -1 | cut -d: -f1)
home_line=$(printf '%s\n' "$cold_ready_region" |
    grep -Fn '[self beginHomeUnderlayDemotionForBundleIdentifier:bundleIdentifier' |
    head -1 | cut -d: -f1)
if [ -z "$continue_line" ] || [ -z "$home_line" ] ||
   [ "$continue_line" -ge "$home_line" ]; then
    fail "166 must register the exact handoff consumer before Home releases the source owner"
fi
require "$MF_OPEN" \
    'self.context.activeOpenUsesSceneSurfaceHandoff;' \
    "source-release authority must be selected by the explicit handoff route"
require "$MF_OPEN" \
    'activeSession.sourceOwnerReleaseObserved' \
    "cold and hot handoffs must share the exact owner-setter release authority"

for required in \
    'preserveApplicationTaskWithCompletion:' \
    '@"keepalive-close-v166"' \
    'MFSceneSystemBackgroundTransitionPerform(' \
    '@"background-committed-v167"' \
    '@"background-rejected-v167"'; do
    require "$MF_HANDOFF_SESSION" "$required" \
        "167 Handoff close must delegate to the shared system background transaction: $required"
done
reject "$MF_HANDOFF_SESSION" 'verifyNaturalBackgroundForScene:' \
    "167 must remove the device-rejected natural-background wait"

for required in \
    'MFSceneSystemBackgroundTransitionPerform(' \
    '@"updateSettings:withTransitionContext:"' \
    '@"updateSettingsWithBlock:"' \
    '@"setForeground:"' \
    '@"setBackgrounded:"' \
    '@"systemBackgroundReadback"' \
    '@"systemLifecycleReadback"' \
    '@"exactIdentityPreserved"' \
    '@"boundedCompletionVerificationUsed"' \
    '@"recurringOwnerPollUsed"'; do
    require "$MF_BACKGROUND_TRANSITION" "$required" \
        "167 shared background transaction must commit and verify the exact Scene: $required"
done

for required in \
    'requiresWorkspaceWarmActivation' \
    '@"workspace-warm-activation"' \
    'workspaceActivationStartedWithExistingScene = YES' \
    '@"warm-existing-scene-v167"' \
    '@"legacyBackgroundExactPresenterAllowed": @NO'; do
    require "$MF_OPEN" "$required" \
        "167 background tasks must use system Workspace activation before Handoff: $required"
done
reject "$MF_OPEN" 'MFExactExistingSceneSessionAdapter' \
    "167 production open must not retain the rejected direct background presenter adapter"
reject "$MF_OPEN" 'exactSceneOnly:NO' \
    "option-four direct background Scene research must remain outside production"

echo "MFWorkspaceColdLaunchSourceTests passed"
