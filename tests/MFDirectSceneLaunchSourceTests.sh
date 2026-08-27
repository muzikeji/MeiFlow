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
    'MFSmallWindowOpenRouteExactOwnerHandoff' \
    'interactiveUnderlayRequired' \
    'targetIsCurrentWorkspaceOwner' \
    'exactOwnerHandoffCapabilityAvailable' \
    'MFSmallWindowOpenRouteCanStageTargetBeforeSourceRelease'; do
    require "$MF_POLICY_HEADER" "$required" \
        "open-route inputs and results must remain explicit: $required"
done
require "$MF_POLICY" \
    'if (inputs.interactiveUnderlayRequired)' \
    "an interactive Home/App underlay must select direct system Scene acquisition"
require "$MF_POLICY" \
    'return MFSmallWindowOpenRouteExactOwnerHandoff;' \
    "the exact current-owner handoff route must remain capability-gated"
require "$MF_POLICY" \
    'return !sourceOwnerLive;' \
    "direct Scene staging must wait when WorkspaceFull is still the source owner"

for required in \
    'MFSmallWindowResolveOpenRoute(' \
    'stage=selected-v171' \
    'stage=target-staging-admitted-v171' \
    'workspaceActivation=0' \
    'self.context.activeOpenRoute = openRoute;' \
    'self.context.activeOpenUsesSceneSurfaceHandoff = usesExactOwnerHandoff;' \
    'if (stageTargetBeforeSourceRelease)' \
    'stage=source-release-first-v171' \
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

# Before the legacy Workspace helper definition, owner resolution must commit
# either direct Scene acquisition or exact current-owner handoff. It must not
# promote a Home/background request to a temporary full-screen App.
owner_region=$(sed -n '1,/^- (void)beginWorkspaceColdLaunchForBundleIdentifier:/p' \
    "$MF_OPEN")
if printf '%s\n' "$owner_region" | grep -Fq \
        '[self beginWorkspaceColdLaunchForBundleIdentifier:'; then
    fail "owner resolution still invokes the full-screen Workspace bootstrap"
fi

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
