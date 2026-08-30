#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_CONTROL="$MF_PROJECT_DIR/control"
MF_MAKEFILE="$MF_PROJECT_DIR/Makefile"
MF_CONTEXT="$MF_PROJECT_DIR/SmallWindow/Core/MFSmallWindowSessionContext.h"
MF_PRESENTER_H="$MF_PROJECT_DIR/SmallWindow/Presentation/MFSmallWindowShellPresenter.h"
MF_PRESENTER_M="$MF_PROJECT_DIR/SmallWindow/Presentation/MFSmallWindowShellPresenter.m"
MF_READINESS="$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowService+SurfaceReadiness.inc"
MF_BOOTSTRAP="$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowService+BootstrapHandoff.inc"

fail() {
    echo "MFAtomicBootstrapReveal184SourceTests failed: $1" >&2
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

grep -Fxq -- 'Version: 0.8.8-193' "$MF_CONTROL" ||
    fail "191 must retain the 184 atomic reveal contract"
require "$MF_MAKEFILE" \
    'SmallWindow/Core/MFSmallWindowBootstrapRevealPolicy.c' \
    "the atomic reveal policy must ship in the tweak"
require "$MF_CONTEXT" 'bootstrapHandoffClientLayerHeldHidden' \
    "held-hidden evidence must be per-open context state"
require "$MF_CONTEXT" 'bootstrapHandoffFinalGeometryPrepared' \
    "final hidden geometry must be generation-scoped state"
require "$MF_CONTEXT" 'bootstrapHandoffExpectedDisplayLandscape' \
    "atomic reveal must preserve the original Home canvas aspect"
require "$MF_CONTEXT" 'bootstrapHandoffExpectedDisplayBasisValid' \
    "an unresolved original display basis must fail closed"
require "$MF_CONTEXT" 'bootstrapHandoffAtomicRevealReadySampleCount' \
    "final Home/canvas authority must be consecutive per-open state"
require "$MF_PRESENTER_H" \
    'prepareHiddenBootstrapDisplayWorkspaceForRequest:' \
    "the Presenter must own hidden final-geometry preparation"
require "$MF_PRESENTER_H" 'expectedDisplayLandscape:' \
    "Presenter admission must verify the captured final display aspect"
require "$MF_PRESENTER_M" 'hiddenBootstrapDisplayReflowAuthorized' \
    "only the explicit hidden Bootstrap path may bypass transition deferral"
require "$MF_PRESENTER_M" 'bootstrap-hidden-geometry-prepared-v184' \
    "hidden geometry preparation must publish an exact marker"
require "$MF_PRESENTER_M" 'presentationCanvasReady' \
    "display contract must reject a stale overlay/root layout canvas"
require "$MF_READINESS" 'MFSmallWindowResolveBootstrapRevealDisposition' \
    "Surface readiness must consume the tested reveal policy"
require "$MF_READINESS" 'bootstrap-client-layer-held-hidden-v184' \
    "the first native layer must remain hidden before final admission"
require "$MF_READINESS" 'bootstrap-atomic-reveal-v184' \
    "the final reveal must have an explicit success marker"
require "$MF_READINESS" 'finalDisplayBasisMatches' \
    "a stable but wrong display aspect must remain hidden"
require "$MF_READINESS" 'finalPresentationCanvasReady' \
    "a stable UIScreen with stale overlay bounds must remain hidden"
require "$MF_READINESS" 'underlayAuthoritative' \
    "SourceReleased alone must not replace synchronous underlay authority"
require "$MF_READINESS" 'MFResolveFrontmostApplication' \
    "final reveal must synchronously re-sample the current underlay"
require "$MF_READINESS" \
    'isExpectedBootstrapUnderlayAuthoritativeForFrontmostState:' \
    "the Bootstrap route must reveal only over the captured exact underlay"
require "$MF_READINESS" 'consecutiveFinalReadySamples' \
    "atomic reveal policy must consume consecutive final samples"
require "$MF_READINESS" \
    'bootstrapHandoffAtomicRevealReadySampleCount = 0' \
    "any failed final condition must reset the sample count"
require "$MF_READINESS" 'bootstrap-hidden-geometry-awaiting-v184' \
    "retryable hidden geometry must remain in the bounded readiness loop"
require "$MF_READINESS" 'hiddenGeometry[@"retryable"]' \
    "hidden geometry failure must distinguish retryable from terminal"
require "$MF_BOOTSTRAP" 'bootstrapHandoffClientLayerHeldHidden = NO' \
    "begin/cancel must reset held-hidden state"
require "$MF_BOOTSTRAP" 'bootstrapHandoffFinalGeometryPrepared = NO' \
    "begin/cancel must reset hidden geometry state"
require "$MF_BOOTSTRAP" 'bootstrapHandoffExpectedDisplayBasisValid' \
    "Bootstrap begin must capture a valid original Home basis"
require "$MF_BOOTSTRAP" \
    'bootstrapHandoffAtomicRevealReadySampleCount = 0' \
    "begin/cancel must reset final-ready samples"

MF_POLICY_LINE=$(grep -n -m 1 \
    'MFSmallWindowResolveBootstrapRevealDisposition' "$MF_READINESS" |
    cut -d: -f1 || true)
MF_PREPARE_LINE=$(grep -n -m 1 \
    'prepareHiddenBootstrapDisplayWorkspaceForRequest:' "$MF_READINESS" |
    cut -d: -f1 || true)
MF_REVEAL_LINE=$(grep -n -m 1 'revealClientLayerForRequest:' "$MF_READINESS" |
    cut -d: -f1 || true)
MF_STABLE_LINE=$(grep -n -m 1 'BOOL stableReady' "$MF_READINESS" |
    cut -d: -f1 || true)
if [ -z "$MF_POLICY_LINE" ] || [ -z "$MF_PREPARE_LINE" ] ||
   [ -z "$MF_REVEAL_LINE" ] || [ -z "$MF_STABLE_LINE" ] ||
   [ "$MF_POLICY_LINE" -ge "$MF_PREPARE_LINE" ] ||
   [ "$MF_PREPARE_LINE" -ge "$MF_REVEAL_LINE" ] ||
   [ "$MF_REVEAL_LINE" -ge "$MF_STABLE_LINE" ]; then
    fail "policy, hidden geometry, reveal and stable commit ordering must be atomic"
fi

reject "$MF_READINESS" 'showStartupPlaceholderForBundleIdentifier:' \
    "184 must not replace atomic reveal with the rejected launch placeholder"
reject "$MF_READINESS" 'snapshotViewAfterScreenUpdates:' \
    "184 must not conceal Bootstrap with a desktop snapshot"
reject "$MF_READINESS" 'CGAffineTransformMakeRotation' \
    "184 must not rotate App pixels"

echo "MFAtomicBootstrapReveal184SourceTests passed"
