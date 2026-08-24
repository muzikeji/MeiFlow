#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_MAKEFILE="$MF_PROJECT_DIR/Makefile"
MF_CONTEXT="$MF_PROJECT_DIR/SmallWindow/MFSmallWindowSessionContext.h"
MF_TRANSACTION="$MF_PROJECT_DIR/SmallWindow/MFSmallWindowCrossAspectBootstrapTransaction.m"
MF_BOOTSTRAP="$MF_PROJECT_DIR/SmallWindow/MFSmallWindowService+OwnerResolution-00-CrossAspect.inc"
MF_OPEN="$MF_PROJECT_DIR/SmallWindow/MFSmallWindowService+OwnerResolution-02-Open.inc"
MF_CONTRACTS="$MF_PROJECT_DIR/SmallWindow/MFSmallWindowService+Router-03-Contracts.inc"

require() {
    if ! grep -Fq "$2" "$1"; then
        echo "$3" >&2
        exit 1
    fi
}

require "$MF_MAKEFILE" \
    'SmallWindow/MFSmallWindowCrossAspectBootstrapTransaction.m' \
    "Production build must link the cross-aspect transaction"
require "$MF_CONTEXT" 'activeCrossAspectBootstrap' \
    "Per-bundle context must own the active bootstrap generation"
require "$MF_TRANSACTION" 'WaitingTargetWorkspace' \
    "Bootstrap transaction must begin by waiting for the target Workspace"
require "$MF_TRANSACTION" 'RestoringSourceUnderlay' \
    "Bootstrap transaction must model source-underlay restoration"
require "$MF_TRANSACTION" 'markFloatingCommitted' \
    "Source restoration must be gated by a committed floating owner"
require "$MF_BOOTSTRAP" 'MFOpenApplicationWithSystemWorkspace(' \
    "Cross-aspect targets must use the proven system Workspace transaction"
require "$MF_BOOTSTRAP" '@"methodReturnIsCompletion": @NO' \
    "Workspace method return must never be treated as owner completion"
require "$MF_BOOTSTRAP" 'latestForegroundStateDictionary' \
    "Bootstrap completion must consume the exact App geometry witness"
require "$MF_BOOTSTRAP" 'MFResolveUniqueApplicationSceneIdentity(' \
    "Bootstrap completion must verify one exact Scene/handle/process identity"
require "$MF_BOOTSTRAP" 'fixedDelayUsed' \
    "Bootstrap diagnostics must state that progress is event-driven"
require "$MF_OPEN" 'markTargetDemotionStarted' \
    "Only the exact bootstrapped Workspace owner may enter demotion"
require "$MF_OPEN" 'exactBootstrapIdentity' \
    "Target identity must remain stable between bootstrap and demotion"
require "$MF_CONTRACTS" \
    'completeCrossAspectBootstrapAfterFloatingCommitForWorker:' \
    "Source restoration must begin only after the stable floating commit"
require "$MF_BOOTSTRAP" 'samePresenterWillSurviveUnderlayRestore' \
    "Restoring the underlay must preserve the committed Presenter"
require "$MF_BOOTSTRAP" 'clientSurfaceRotationApplied' \
    "Cross-aspect bootstrap must explicitly retain native client orientation"

if grep -Eq 'CGAffineTransform(Make)?Rotation|M_PI_2' "$MF_BOOTSTRAP"; then
    echo "Cross-aspect bootstrap must not rotate client pixels" >&2
    exit 1
fi
for forbidden in \
    requestGeometryUpdate \
    setInterfaceOrientation: \
    refreshOpeningPresentationWithCompletion: \
    replaceHostView
do
    if grep -Fq "$forbidden" "$MF_BOOTSTRAP"; then
        echo "Cross-aspect bootstrap must not mutate or replace the client surface: $forbidden" >&2
        exit 1
    fi
done

echo "MFSmallWindowCrossAspectBootstrapSourceTests passed"
