#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_OPEN="$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowBundleSession+OpenPipeline.inc"
MF_REPORTING="$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowReportingController.inc"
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
# The open-route inputs, results and ordering (exact background cross-aspect
# before generic Direct, mandatory cross-aspect failing closed, interactive
# underlays on Direct, the capability-gated owner handoff, staging waiting for
# the source owner's release) are behavior-tested by
# MFSmallWindowOpenRoutePolicyTests.c on the compiled policy (2026-10-27).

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

reject "$MF_OPEN" 'showStartupPlaceholderForBundleIdentifier:' \
    "opening must use the real native Surface without a static startup card"

# The three startup roles and the Mini role scale are exercised by
# MFSmallWindowStartupRoleGeometryTests.c on the compiled unit (2026-10-27);
# the chrome height's part in the Mini placement is not asserted there.
require "$MF_STARTUP_ROLE" 'presentation.chromeHeight' \
    "Initial Lightweight and Mini must share unified geometry: presentation.chromeHeight"

echo "MFDirectSceneLaunchSourceTests passed"
