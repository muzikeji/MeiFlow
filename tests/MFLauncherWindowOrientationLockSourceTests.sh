#!/bin/sh
# 458 (B33): the launcher window never rotates with UIKit. Its root controller
# declares portrait only, the window frame is the screen's fixed coordinate
# space and is never rewritten from the scene bounds; landscape placement of
# the orb, the App rail and the "more" panel goes through the existing
# display-space conversions and the resolved view-to-display transform, so a
# 180° flip repositions the orb without any window rotation animation (the
# animation was the black canvas, and hiding the window for it was the orb
# "disappearing"). The route event and the durable orb decision carry the
# window bounds and the display transform as evidence.
set -eu
MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_LAUNCHER="$MF_PROJECT_DIR/SmallWindow/Interaction/MFSmallWindowLauncherController.m"
fail() { echo "launcher window orientation lock source test failed: $1" >&2; exit 1; }
require() { grep -Fq -- "$2" "$1" || fail "$3"; }
count() { grep -Fc -- "$2" "$1" || true; }
require "$MF_LAUNCHER" '- (UIInterfaceOrientationMask)supportedInterfaceOrientations {' 'the launcher root controller does not declare its orientations'
require "$MF_LAUNCHER" 'return UIInterfaceOrientationMaskPortrait;' 'the launcher root controller is not portrait-only'
require "$MF_LAUNCHER" '- (BOOL)shouldAutorotate {' 'the launcher root controller does not refuse autorotation'
require "$MF_LAUNCHER" 'fixedCoordinateSpace.bounds' 'the launcher window frame is not the fixed coordinate space'
[ "$(count "$MF_LAUNCHER" 'self.window.frame = bounds;')" -eq 0 ] || fail 'the launcher still rewrites its window frame from the scene bounds'
require "$MF_LAUNCHER" 'self.lastSceneBounds = bounds;' 'scene bounds changes are not tracked without touching the window frame'
require "$MF_LAUNCHER" '@"windowBounds": NSStringFromCGRect(self.window.bounds)' 'the window bounds are not recorded as evidence'
require "$MF_LAUNCHER" '@"displayTransform": self.lastDisplayTransform ?: @""' 'the resolved display transform is not recorded as evidence'
echo 'launcher window orientation lock source tests passed'
