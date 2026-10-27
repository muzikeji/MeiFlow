#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_CONTEXT_H="$MF_PROJECT_DIR/SmallWindow/Core/MFSmallWindowSessionContext.h"
MF_CONTEXT_M="$MF_PROJECT_DIR/SmallWindow/Core/MFSmallWindowSessionContext.m"
MF_SERVICE="$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowService.m"
MF_OPEN="$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowBundleSession+OpenPipeline.inc"
MF_UNDERLAY="$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowBundleSession+UnderlayHandoff.inc"
MF_ROUTE="$MF_PROJECT_DIR/SmallWindow/Core/MFSmallWindowOpenRoutePolicy.c"
MF_COLD="$MF_PROJECT_DIR/SmallWindow/Core/MFSmallWindowColdBootstrapPolicy.c"
MF_READINESS="$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowBundleSession+SurfaceReadiness.inc"
MF_LIFECYCLE="$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowService+Lifecycle.inc"
# Audit D1: the worker half of the lifecycle slice compiles into the bundle session.
MF_BUNDLE_LIFECYCLE="$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowBundleSession+Lifecycle.inc"
MF_MAKEFILE="$MF_PROJECT_DIR/Makefile"
MF_RUN="$MF_TEST_DIR/run.sh"

fail() {
    echo "MFApplicationUnderlayBootstrapSourceTests failed: $1" >&2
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

[ -f "$MF_UNDERLAY" ] || fail \
    "underlay capture/restoration must live in its own service slice"
for required in \
    'bootstrapUnderlayKind' \
    'bootstrapUnderlayBundleIdentifier' \
    'bootstrapUnderlayScene' \
    'bootstrapUnderlayHandle' \
    'bootstrapUnderlayClientProcess' \
    'bootstrapUnderlayIdentity' \
    'bootstrapUnderlayRestoreIssued' \
    'bootstrapUnderlayCompetingOwnerObserved' \
    'bootstrapUnderlayCompetingOwnerBundleIdentifier' \
    'underlayWorkspaceIssuanceGate' \
    'underlayHandoffGeneration'; do
    require "$MF_CONTEXT_H" "$required" \
        "request-scoped exact underlay state is incomplete: $required"
done
require "$MF_CONTEXT_M" 'bootstrapUnderlayKind' \
    "context diagnostics must expose the underlay transaction"

require "$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowBundleSession.m" \
    '#include "MFSmallWindowBundleSession+UnderlayHandoff.inc"' \
    "the service must compile the shared underlay slice"
reject "$MF_SERVICE" 'beginHomeUnderlayDemotionForBundleIdentifier:' \
    "Home-only method naming must not own the 186 transaction"
reject "$MF_OPEN" '- (void)beginHomeUnderlayDemotionForBundleIdentifier:' \
    "OpenPipeline must not continue owning underlay restoration"

for required in \
    'captureBootstrapUnderlayForTargetBundleIdentifier:' \
    'clearBootstrapUnderlayWithReason:' \
    'beginBootstrapUnderlayRestorationForBundleIdentifier:' \
    'pollBootstrapUnderlayRestorationForBundleIdentifier:' \
    'bootstrap-underlay-captured' \
    'bootstrap-underlay-restore-requested' \
    'bootstrap-underlay-authority-sample' \
    'bootstrap-underlay-authoritative' \
    'bootstrap-underlay-identity-drift' \
    'bootstrap-underlay-unexpected-owner-abort' \
    'MFOpenApplicationWithSystemWorkspace' \
    'cancelBeforeIssuance' \
    'beginIssuance' \
    'MFReturnToHomeScreenWithCompletion'; do
    require "$MF_UNDERLAY" "$required" \
        "underlay transaction contract is missing: $required"
done

for required in \
    'crossAspectWorkspaceBootstrapRequired' \
    'contractRevision=186' \
    'captureBootstrapUnderlayForTargetBundleIdentifier:' \
    '.underlayKind =' \
    '.applicationUnderlayIdentityComplete ='; do
    require "$MF_OPEN" "$required" \
        "OpenPipeline does not admit an exact App underlay: $required"
done
for required in \
    '.frontmostIsApplication =' \
    '.applicationIdentityComplete =' \
    'MFResolveUniqueApplicationSceneIdentity(' \
    'scene == context.bootstrapUnderlayScene' \
    'handle == context.bootstrapUnderlayHandle' \
    'clientProcess == context.bootstrapUnderlayClientProcess'; do
    require "$MF_UNDERLAY" "$required" \
        "UnderlayHandoff does not enforce exact App identity: $required"
done

# Mandatory cross-aspect requests failing closed (route policy) and cold
# admission accepting an exact App underlay (cold bootstrap policy) are
# behavior-tested on the compiled policies by MFSmallWindowOpenRoutePolicyTests.c
# and MFSmallWindowColdBootstrapPolicyTests.c (2026-10-27).
require "$MF_READINESS" \
    'isExpectedBootstrapUnderlayAuthoritativeForFrontmostState:' \
    "Atomic Reveal must synchronously revalidate the captured exact underlay"
require "$MF_UNDERLAY" 'bootstrapUnderlayCompetingOwnerObserved' \
    "a transient third App owner must remain a sticky abort witness"
require "$MF_BUNDLE_LIFECYCLE" \
    'bootstrapUnderlayCompetingOwnerObserved = YES' \
    "front-display changes must latch a third App before it can disappear"
require "$MF_BUNDLE_LIFECYCLE" \
    'bootstrap-underlay-competing-owner-observed' \
    "the sticky competing owner must be observable"
require "$MF_BUNDLE_LIFECYCLE" \
    'abortBootstrapUnderlayForBundleIdentifier:activeTarget' \
    "the first third-owner witness must cancel a queued target immediately"
require "$MF_MAKEFILE" \
    'SmallWindow/Core/MFSmallWindowBootstrapUnderlayPolicy.c' \
    "the package must link the underlay policy"
require "$MF_RUN" 'MFApplicationUnderlayBootstrapSourceTests.sh' \
    "the full suite must run the 186 architecture guard"

echo "MFApplicationUnderlayBootstrapSourceTests passed"
