#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_SERVICE="$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowService.m"
MF_LIFECYCLE="$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowService+Lifecycle.inc"
MF_MAKEFILE="$MF_PROJECT_DIR/Makefile"
MF_CONTROL="$MF_PROJECT_DIR/control"

fail() {
    echo "MFWorkspaceOrientationCleanControlSourceTests failed: $1" >&2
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

grep -Fxq -- 'Version: 0.8.8-191' "$MF_CONTROL" ||
    fail "191 must retain the verified 180 clean-control boundary"
require "$MF_SERVICE" 'MFSceneOrientationAuthorityProbe.h' \
    "180 must retain the existing read-only orientation timeline"
require "$MF_LIFECYCLE" \
    '[orientationAuthorityProbe start];' \
    "180 must start only the existing orientation timeline"
require "$MF_LIFECYCLE" \
    'workspace-orientation-clean-control-v180' \
    "180 must publish an exact clean-control startup marker"

for required in \
    'activeWorkspaceEvidenceHooks=0' \
    'retainedOrientationTimeline=1' \
    'sceneLaunchProbeStarted=0' \
    'applicationContextBuilderStarted=0' \
    'layoutStateBuilderStarted=0' \
    'transactionFactoryStarted=0' \
    'appActivationTransactionStarted=0' \
    'launchPreparationStarted=0' \
    'workspaceCommitted=0' \
    'businessMutation=0'; do
    require "$MF_LIFECYCLE" "$required" \
        "180 marker must preserve the clean control contract: $required"
done

for retained in \
    'SmallWindow/Scene/MFSceneLaunchLayoutContextProbe.m' \
    'SmallWindow/Scene/MFWorkspaceApplicationContextBuilderObserver.m' \
    'SmallWindow/Scene/MFWorkspaceLayoutStateBuilderObserver.m' \
    'SmallWindow/Scene/MFWorkspaceTransactionFactoryObserver.m' \
    'SmallWindow/Scene/MFWorkspaceAppActivationTransactionObserver.m' \
    'SmallWindow/Scene/MFWorkspaceApplicationLaunchPreparationObserver.m'; do
    require "$MF_MAKEFILE" "$retained" \
        "180 must retain historical evidence source: $retained"
done

for retired_import in \
    'MFSceneLaunchLayoutContextProbe.h' \
    'MFWorkspaceApplicationContextBuilderObserver.h' \
    'MFWorkspaceLayoutStateBuilderObserver.h' \
    'MFWorkspaceTransactionFactoryObserver.h' \
    'MFWorkspaceAppActivationTransactionObserver.h' \
    'MFWorkspaceApplicationLaunchPreparationObserver.h'; do
    reject "$MF_SERVICE" "$retired_import" \
        "180 service must not import retired evidence code: $retired_import"
done

for retired_start in \
    '[[MFSceneLaunchLayoutContextProbe sharedProbe] start];' \
    '[contextBuilderObserver start];' \
    '[[MFWorkspaceLayoutStateBuilderObserver sharedObserver] start];' \
    '[[MFWorkspaceTransactionFactoryObserver sharedObserver] start];' \
    '[[MFWorkspaceAppActivationTransactionObserver sharedObserver] start];' \
    '[[MFWorkspaceApplicationLaunchPreparationObserver sharedObserver] start];'; do
    reject "$MF_LIFECYCLE" "$retired_start" \
        "180 lifecycle must not start retired evidence code: $retired_start"
done

reject "$MF_SERVICE" 'MSHookMessageEx(' \
    "180 clean-control wiring must not install a replacement hook"
reject "$MF_LIFECYCLE" 'MSHookMessageEx(' \
    "180 clean-control lifecycle must not install a replacement hook"

echo "MFWorkspaceOrientationCleanControlSourceTests passed"
