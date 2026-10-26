#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_LAUNCHER="$MF_PROJECT_DIR/SmallWindow/Interaction/MFSmallWindowLauncherController.m"
MF_PRESENTER_HEADER="$MF_PROJECT_DIR/SmallWindow/Presentation/MFSmallWindowShellPresenter.h"
MF_PRESENTER="$MF_PROJECT_DIR/SmallWindow/Presentation/MFSmallWindowShellPresenter.m"
MF_DOCK="$MF_PROJECT_DIR/QuickReply/SpringBoard/MFQuickSessionDockView.m"
MF_OPEN="$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowBundleSession+OpenPipeline.inc"
MF_LIFECYCLE="$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowService+Lifecycle.inc"
# Audit D1: the worker half of the lifecycle slice compiles into the bundle session.
MF_BUNDLE_LIFECYCLE="$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowBundleSession+Lifecycle.inc"
MF_MAPPER="$MF_PROJECT_DIR/SmallWindow/Geometry/MFSmallWindowDisplayCoordinateMapper.m"

require() {
    if ! grep -Fq "$2" "$1"; then
        echo "$3" >&2
        exit 1
    fi
}

require "$MF_LAUNCHER" 'NSUInteger quickCount = quickItems.count;' \
    "Landscape rail must consume the bounded current configured items"
require "$MF_LAUNCHER" '[identifiers addObject:MFLauncherMoreItemIdentifier]' \
    "Landscape rail must append the More action after configured items"
require "$MF_LAUNCHER" 'alwaysBounceVertical = contentHeight > visibleHeight' \
    "Landscape App rail must scroll when its actual content exceeds its viewport"
require "$MF_LAUNCHER" 'setLandscapeQuickSessionDockVisible:' \
    "Launcher rail must expose the Quick Session replacement gate"
require "$MF_PRESENTER" 'MFQuickSessionDockLayoutAxisVertical' \
    "Landscape Quick Session Dock must use the vertical axis"
require "$MF_PRESENTER" 'launcherRailFrame' \
    "Quick Session Dock must occupy the same physical slot as the App rail"
require "$MF_PROJECT_DIR/SmallWindow/Geometry/MFSmallWindowPresentationGeometry.c" \
    'MFSmallWindowUsesRightSideChrome' \
    "Shared geometry must choose chrome from workspace and native content orientation"
require "$MF_PRESENTER" 'landscapeGeometry.shellVisualFrame' \
    "Landscape shell must use the fixed physical workspace slot"
require "$MF_OPEN" 'quickSessionDockVisibilityHandler' \
    "Service must coordinate App-rail replacement from rendered Dock visibility"
require "$MF_DOCK" 'MFQuickSessionDockLayoutAxisVertical' \
    "Quick Session Dock view must implement a vertical layout"
require "$MF_LAUNCHER" 'MFSmallWindowResolveDisplayTransformForView' \
    "Panda, rail, and More must share the UIKit display-axis mapper"
require "$MF_PRESENTER" 'MFSmallWindowResolveDisplayTransformForView' \
    "Landscape shell and avatar Dock must share the UIKit display-axis mapper"
require "$MF_MAPPER" 'fromCoordinateSpace:displaySpace' \
    "The display mapper must derive its basis through UIKit coordinate conversion"
require "$MF_PRESENTER" 'viewDidLayoutSubviews' \
    "Dynamic workspace reflow must observe the native UIKit layout transaction"
require "$MF_PRESENTER" '@"transition-completion"' \
    "Dynamic workspace reflow must wait for the system transition completion"
require "$MF_PRESENTER" 'stableDisplayBasis' \
    "Dynamic workspace reflow must require orientation and display bounds to agree"
require "$MF_PRESENTER" 'native-presentation-reflow' \
    "Dynamic workspace reflow must publish one auditable runtime contract"
require "$MF_PRESENTER" 'shellIdentityPreserved' \
    "Dynamic workspace reflow must report exact shell identity preservation"
require "$MF_PRESENTER" 'hostIdentityPreserved' \
    "Dynamic workspace reflow must report exact hosted-surface identity preservation"
require "$MF_PRESENTER" 'clientSurfaceRotationApplied=0' \
    "Dynamic workspace reflow must retain the native client orientation"
require "$MF_PRESENTER_HEADER" 'reconcileDisplayWorkspaceForReason:' \
    "Service-owned display events must have one idempotent Presenter entrypoint"
require "$MF_LIFECYCLE" 'MFSceneStateDidChangeNotification' \
    "Stable App geometry evidence must trigger display workspace reconciliation"
require "$MF_BUNDLE_LIFECYCLE" '@"front-display-event"' \
    "Front-display changes must make an immediate fail-closed reflow attempt"
require "$MF_LIFECYCLE" '@"foreground-bridge-state"' \
    "Stable foreground geometry must confirm a deferred display reflow"
if grep -Eq 'CGAffineTransform(Make)?Rotation|M_PI_2' "$MF_PRESENTER"; then
    echo "Dynamic workspace reflow must not rotate the hosted client layer" >&2
    exit 1
fi

echo "MFSmallWindowLandscapeWorkspaceSourceTests passed"
