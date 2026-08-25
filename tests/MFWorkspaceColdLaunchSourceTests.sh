#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_OPEN="$MF_PROJECT_DIR/SmallWindow/MFSmallWindowService+OwnerResolution-02-Open.inc"
MF_REPORTING="$MF_PROJECT_DIR/SmallWindow/MFSmallWindowService+Reporting.inc"
MF_LIFECYCLE="$MF_PROJECT_DIR/SmallWindow/MFSmallWindowService+Router-01-Lifecycle.inc"
MF_TRANSACTION="$MF_PROJECT_DIR/SmallWindow/MFSmallWindowOpenTransaction.m"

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
require "$MF_REPORTING" 'snapshotViewAfterScreenUpdates:NO' \
    "the bounded transition cover must preserve the pre-launch underlay"
require "$MF_REPORTING" 'window.passThroughBackgroundView = obscuresWorkspace ? nil' \
    "the bounded bootstrap cover must own input while Workspace is primary"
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

echo "MFWorkspaceColdLaunchSourceTests passed"
