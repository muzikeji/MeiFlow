#!/bin/sh
# iOS 17.1.1: an App re-creates its window contexts between foreground sessions
# and the system host's context rarely matches a Scene layer, so a multi-layer
# App (Settings; WeChat with its keyboard window) could never select a handoff
# target. The exact-owner handoff now picks the App's base layer for the proven
# per-layer presenter: the live host's layer if any, else the lowest window
# level, else the first layer. The whole-Scene presenter (356) is never selected
# any more: on device it activates but never receives an owner assignment.
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_CONTROLLER="$MF_ROOT/SmallWindow/Scene/MFSceneOwnerHandoffController.m"
fail() { echo "$1" >&2; exit 1; }
contains() { grep -Fq -- "$1" "$MF_CONTROLLER" || fail "missing: $2"; }
excludes() { if grep -Fq -- "$1" "$MF_CONTROLLER"; then fail "$2"; fi; }

contains 'if (nativeSourceTarget == nil && !wholeSceneSelection && currentLayer == nil &&' \
    'primary-layer selection must run only when nothing else selected a layer'
contains 'eligibleLayerCount >= 2 && earlyMatcherExceptionCount == 0 &&' 'primary-layer selection needs two or more clean layers'
contains 'observedLayerCount < 16 &&' 'ineligible layers (remote keyboard) must not block selection; only truncation does'
excludes 'observedLayerCount == eligibleLayerCount &&' 'the eligible set must not have to equal the observed set'
contains 'selectedBy = @"layer-set-unverified";' 'an unselectable source fails fast'
contains '[NSSet setWithArray:eligibleContextIDs].count == eligibleLayerCount) {' 'primary-layer selection needs distinct layer contexts'
contains 'primaryReason = @"live-host-layer";' 'the live host layer wins'
contains 'MFSceneOwnerHandoffDoubleGetterV393(' 'window level read through the type-checked double getter'
contains 'MFPrivateABIDoubleGetter(object, selectorName, &value)' 'double getter must go through the shared type-checked getter'
grep -Fq -- 'MFPrivateABIMethodReturns(method, "d")' "$(dirname "$MF_CONTROLLER")/../../Runtime/MFPrivateABI.h" || fail 'missing: shared double getter must check the return type'
contains 'primaryReason = @"lowest-level-layer";' 'the lowest window level is the base layer'
contains 'primaryReason = @"first-layer";' 'the first layer is the last resort'
contains 'selectedBy = [@"primary-layer-v393:" stringByAppendingString:primaryReason];' 'selection is named in the log'
contains 'primaryLayer=%@' 'selection details are logged'
# The per-layer presenter path stays intact; the whole-Scene path keeps its original gate.
contains '[nativeLayerSet[@"sourceHostCount"] unsignedIntegerValue] > 1) {' 'whole-Scene correlation is still computed for diagnostics'
excludes 'selectedBy = @"whole-scene-context-set-v356";' 'the whole-Scene presenter must never be selected'
excludes 'selectedBy = @"multi-layer-source-unverified";' 'the old multi-layer rejection is replaced by layer-set-unverified'
contains 'commonSetterEvidence && newRemote && newContext;' 'owner assignment still requires the layer context host'
contains '!remote || !contextPresent)) {' 'surface checkpoint still requires the layer context host'
excludes 'retainedLayerPresenterWholeSceneV392' 'the whole-Scene flag must be gone'
echo "PASS scene handoff: multi-layer Apps pick the base layer (live host, lowest level, first) for the per-layer presenter; whole-Scene stays gated; owner and surface checks unchanged"
