#!/bin/sh
# 461 (B34): the shell overlay window never rotates with UIKit, like the
# launcher window since 458. Its root controller declares portrait only, the
# window frame is the screen's fixed coordinate space and is never rewritten;
# every landscape placement already goes through the display-space helpers
# (physical points, safe bounds, basis transforms), so a 180° flip repositions
# the shell through the launcher-side orientation events with no window
# rotation animation (which was the black canvas with a window open).
set -eu
MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_PRESENTER="$MF_PROJECT_DIR/SmallWindow/Presentation/MFSmallWindowShellPresenter.m"
MF_GEOMETRY="$MF_PROJECT_DIR/SmallWindow/Geometry/MFSmallWindowPresentationGeometry.h"
fail() { echo "overlay window orientation lock source test failed: $1" >&2; exit 1; }
require() { grep -Fq -- "$2" "$1" || fail "$3"; }
count() { grep -Fc -- "$2" "$1" || true; }
grep -A2 -F -- '@implementation MFSmallWindowShellRootController' "$MF_PRESENTER" >/dev/null || fail 'the shell root controller is missing'
[ "$(count "$MF_PRESENTER" '- (UIInterfaceOrientationMask)supportedInterfaceOrientations {')" -eq 1 ] || fail 'the shell root controller does not declare exactly one orientation mask'
grep -A1 -F -- '- (UIInterfaceOrientationMask)supportedInterfaceOrientations {' "$MF_PRESENTER" | grep -Fq 'return UIInterfaceOrientationMaskPortrait;' || fail 'the shell root controller is not portrait-only'
grep -A1 -F -- '- (BOOL)shouldAutorotate {' "$MF_PRESENTER" | grep -Fq 'return NO;' || fail 'the shell root controller does not refuse autorotation'
require "$MF_PRESENTER" 'CGRect windowFixedBounds = attachScreen.fixedCoordinateSpace.bounds;' 'the overlay window frame is not the fixed coordinate space'
require "$MF_PRESENTER" 'window.frame = windowFixedBounds;' 'the overlay window is not sized from the fixed bounds'
[ "$(count "$MF_PRESENTER" 'self.overlayWindow.frame = CGRectMake(')" -eq 0 ] || fail 'the scene-size update still rewrites the overlay window frame'
[ "$(count "$MF_PRESENTER" 'MFSmallWindowSizeAspectAgreesWithBounds(')" -eq 0 ] || fail 'the 459 transitional-size rule would block every landscape layout pass of a locked window'
[ "$(count "$MF_GEOMETRY" 'MFSmallWindowSizeAspectAgreesWithBounds(')" -eq 0 ] || fail 'the transitional-size helper is dead code'
echo 'overlay window orientation lock source tests passed'
