#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_OPEN="$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowService+OpenPipeline.inc"
MF_REPORTING="$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowService+Reporting.inc"
MF_PLACEHOLDER="$MF_PROJECT_DIR/SmallWindow/Presentation/MFStartupPlaceholderController.m"
MF_POLICY="$MF_PROJECT_DIR/SmallWindow/Core/MFSmallWindowOpenRoutePolicy.c"
MF_POLICY_HEADER="$MF_PROJECT_DIR/SmallWindow/Core/MFSmallWindowOpenRoutePolicy.h"
MF_STARTUP_ROLE="$MF_PROJECT_DIR/SmallWindow/Geometry/MFSmallWindowStartupRoleGeometry.c"
MF_MAKEFILE="$MF_PROJECT_DIR/Makefile"

fail() {
    echo "MFDirectSceneLaunchSourceTests failed: $1" >&2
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

require "$MF_MAKEFILE" 'SmallWindow/Core/MFSmallWindowOpenRoutePolicy.c' \
    "the explicit open-route policy must be linked"
for required in \
    'MFSmallWindowOpenRouteDirectSystemScene' \
    'MFSmallWindowOpenRouteCrossAspectBootstrapHandoff' \
    'MFSmallWindowOpenRouteExactOwnerHandoff' \
    'crossAspectWorkspaceBootstrapRequired' \
    'interactiveUnderlayRequired' \
    'targetIsCurrentWorkspaceOwner' \
    'exactOwnerHandoffCapabilityAvailable' \
    'MFSmallWindowOpenRouteCanStageTargetBeforeSourceRelease'; do
    require "$MF_POLICY_HEADER" "$required" \
        "open-route inputs and results must remain explicit: $required"
done
require "$MF_POLICY" \
    'if (inputs.exactBackgroundCrossAspectBootstrapEligible)' \
    "scheme A must isolate exact background cross-aspect bootstrap before generic Direct"
require "$MF_POLICY" \
    'if (inputs.crossAspectWorkspaceBootstrapRequired)' \
    "mandatory cross-aspect requests must fail closed before generic Direct"
require "$MF_POLICY" \
    'if (inputs.interactiveUnderlayRequired)' \
    "same-aspect interactive Home/App underlays must keep direct Scene acquisition"
require "$MF_POLICY" \
    'return MFSmallWindowOpenRouteExactOwnerHandoff;' \
    "the exact current-owner handoff route must remain capability-gated"
require "$MF_POLICY" \
    'return !sourceOwnerLive;' \
    "direct Scene staging must wait when WorkspaceFull is still the source owner"

for required in \
    'MFSmallWindowResolveOpenRoute(' \
    'stage=selected-v182' \
    'stage=target-staging-admitted-v172' \
    'workspaceActivation=%d' \
    'self.context.activeOpenRoute = openRoute;' \
    'self.context.activeOpenUsesSceneSurfaceHandoff = usesExactOwnerHandoff;' \
    'self.context.activeOpenUsesBootstrapHandoff =' \
    'if (stageTargetBeforeSourceRelease)' \
    'stage=source-release-first-v172' \
    'MFSmallWindowOpenTransactionStateWaitingWorkspaceRelease' \
    'openingProvider = self.sessionProvider;' \
    'MFSceneSurfaceHandoffSessionProvider alloc'; do
    require "$MF_OPEN" "$required" \
        "production routing must expose both bounded backends: $required"
done

target_owner_region=$(sed -n \
    '/if (targetFullscreenOwner)/,/exactSceneOnly:NO];/p' "$MF_OPEN")
printf '%s\n' "$target_owner_region" | grep -Fq \
    'MFSmallWindowOpenTransactionStateWaitingWorkspaceRelease' || \
    fail "WorkspaceFull direct route must wait for authoritative source release"
printf '%s\n' "$target_owner_region" | grep -Fq \
    'providerCreated=0' || \
    fail "source-release-first branch must not create a presenter/provider"

# Only 181's exact-background cross-aspect evidence route may invoke the
# bounded warm activation slice. Same-aspect Direct must remain unchanged.
require "$MF_OPEN" \
    'exactBackgroundCrossAspectBootstrapEligible' \
    "warm activation must be gated by exact background identity and cross aspect"
require "$MF_OPEN" \
    '[self beginBootstrapHandoffForBundleIdentifier:bundleIdentifier' \
    "the gated route must enter the isolated bootstrap handoff slice"

require "$MF_PLACEHOLDER" \
    'window.passThroughBackgroundView = rootController.view;' \
    "startup placeholder background must pass input to the real underlay"
require "$MF_PLACEHOLDER" \
    '@"visualScope"] = @"local-placeholder-only";' \
    "startup pixels must remain local to the final small-window card"
reject "$MF_PLACEHOLDER" \
    'window.passThroughBackgroundView = obscuresWorkspace ? nil' \
    "no startup route may turn the transparent full-screen root into an input owner"
reject "$MF_PLACEHOLDER" 'snapshotViewAfterScreenUpdates:' \
    "startup placeholder must not simulate Home with a full-screen snapshot"

for required in \
    'MFSmallWindowStartupRoleLightweight' \
    'MFSmallWindowStartupRoleMiniLeft' \
    'MFSmallWindowStartupRoleMiniRight' \
    'presentation.miniRoleScale' \
    'presentation.chromeHeight'; do
    require "$MF_STARTUP_ROLE" "$required" \
        "Lightweight and Mini placeholders must share unified geometry: $required"
done

echo "MFDirectSceneLaunchSourceTests passed"
