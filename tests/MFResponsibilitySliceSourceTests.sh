#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_PLATFORM_ROOT="$MF_PROJECT_DIR/QuickReply/App/MFPlatformQuickReplyRuntime.m"
MF_ABI_DIAGNOSTIC="$MF_PROJECT_DIR/QuickReply/App/MFPlatformConversationABIDiagnosticProbe.m"
MF_SERVICE_ROOT="$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowService.m"

fail() {
    echo "MF responsibility-slice source test failed: $1" >&2
    exit 1
}

require_include() {
    root=$1
    include_name=$2
    grep -Fq "#include \"$include_name\"" "$root" ||
        fail "root does not include $include_name"
    [ -s "$(dirname "$root")/$include_name" ] ||
        fail "responsibility slice is missing or empty: $include_name"
}

for include_name in \
    MFQuickReplyUnreadPipeline.inc \
    MFQuickReplyAvatarPipeline.inc \
    MFQuickReplyActivationPipeline.inc; do
    require_include "$MF_PLATFORM_ROOT" "$include_name"
done
# Audit D6: the platform slices compile into the two adapters the runtime owns.
for include_name in \
    MFQQQuickReplyAdapter+Topology.inc \
    MFQQQuickReplyAdapter+Inventory.inc \
    MFQQAvatarProductionLoader.inc; do
    require_include "$MF_PROJECT_DIR/QuickReply/App/MFQQQuickReplyAdapter.m" "$include_name"
done
for include_name in \
    MFDouyinQuickReplyAdapter.inc \
    MFDouyinQuickReplyAdapter+Selection.inc \
    MFDouyinQuickReplyAdapter+Live.inc; do
    require_include "$MF_PROJECT_DIR/QuickReply/App/MFDouyinQuickReplyAdapter.m" "$include_name"
done

for include_name in \
    MFSmallWindowService+Lifecycle.inc \
    MFSmallWindowService+ExternalHandoff.inc \
    MFSmallWindowService+RoleContracts.inc \
    MFSmallWindowService+Close.inc; do
    require_include "$MF_SERVICE_ROOT" "$include_name"
done
# The root Reporting slice compiles into its controller (the Router command interface, third step, 2026-10-27).
require_include "$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowReportingController.m" \
    "MFSmallWindowReportingController.inc"
# The lock-state recovery slice compiles into its controller (audit D19 follow-up).
require_include "$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowLockRecoveryController.m" \
    "MFSmallWindowLockRecoveryController.inc"
# Audit D14: the Router slice is compiled into the admission controller, which
# the Router owns; the service keeps one-line forwarders to it.
require_include "$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowAdmissionController.m" \
    "MFSmallWindowService+Router.inc"
# Audit D1: the worker-only slices compile into the bundle session.
for include_name in \
    MFSmallWindowBundleSession+BootstrapHandoff.inc \
    MFSmallWindowBundleSession+BootstrapWorkspaceLaunch.inc \
    MFSmallWindowBundleSession+ColdBootstrapHandoff.inc \
    MFSmallWindowBundleSession+FullscreenHandoff.inc \
    MFSmallWindowBundleSession+HandoffNormalization.inc \
    MFSmallWindowBundleSession+SurfaceReadiness.inc \
    MFSmallWindowBundleSession+Lifecycle.inc \
    MFSmallWindowBundleSession+Reporting.inc \
    MFSmallWindowBundleSession+OpenPipeline.inc \
    MFSmallWindowBundleSession+OpenFailure.inc \
    MFSmallWindowBundleSession+UnderlayHandoff.inc \
    MFSmallWindowBundleSession+RolePresentation.inc \
    MFSmallWindowBundleSession+Close.inc; do
    require_include "$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowBundleSession.m" "$include_name"
done

[ "$(wc -l < "$MF_PLATFORM_ROOT")" -lt 3000 ] ||
    fail 'platform composition root regrew platform responsibility bodies'
for owner in MFPlatformObservedABIContracts MFPlatformNativeAccess; do
    [ -s "$MF_PROJECT_DIR/QuickReply/App/$owner.m" ] &&
    [ -s "$MF_PROJECT_DIR/QuickReply/App/$owner.h" ] ||
        fail "independent platform owner is missing: $owner"
    grep -Fq "QuickReply/App/$owner.m" "$MF_PROJECT_DIR/Makefile" ||
        fail "independent platform owner is not compiled: $owner"
done
if grep -Eq '^static (void MFPlatformABI189AddContractRow|BOOL MFObservedMethodContract|id MFObservedInvokeObjectGetter)\(' \
        "$MF_PLATFORM_ROOT"; then
    fail 'composition root regained ABI catalog or native-access implementation ownership'
fi
[ -s "$MF_ABI_DIAGNOSTIC" ] ||
    fail 'passive ABI observer implementation is missing or empty'
grep -Fq 'startPassiveForPlatform:' "$MF_ABI_DIAGNOSTIC" ||
    fail 'passive ABI observer start boundary is missing'
grep -Fq 'observeViewControllerDidAppear:' "$MF_ABI_DIAGNOSTIC" ||
    fail 'passive ABI observer lifecycle boundary is missing'
if grep -Eq 'MFPlatformProbe(ViewDidAppear|OriginalViewDidAppear)|method_setImplementation|MSHookMessageEx' \
        "$MF_ABI_DIAGNOSTIC"; then
    fail 'passive ABI observer regained lifecycle hook ownership'
fi
[ "$(wc -l < "$MF_SERVICE_ROOT")" -lt 1200 ] ||
    fail 'SmallWindow façade regrew service responsibility bodies'
for owner in MFSmallWindowRouter MFSmallWindowWorker; do
    [ -s "$MF_PROJECT_DIR/SmallWindow/Service/$owner.m" ] ||
        fail "typed $owner owner is missing"
done
grep -Fq '#import "MFSmallWindowRouter.h"' "$MF_SERVICE_ROOT" ||
    fail 'Service façade does not consume Router ownership'
grep -Fq '#import "MFSmallWindowWorker.h"' "$MF_SERVICE_ROOT" ||
    fail 'Service façade does not consume Worker ownership'

echo "MF responsibility-slice source tests passed"
