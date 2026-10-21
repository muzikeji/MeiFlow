#!/bin/sh
# 463 (B35): the keyboard carrier window never rotates with UIKit, like the
# launcher (458) and the shell overlay (461). Its root controller declares
# portrait only, the window is built in the screen's fixed coordinate space
# (SpringBoard's main scene coordinate space lagged the display on the device)
# and never resized from the scene; a display orientation change reaches the
# carrier through the presenter's reflow and re-bases the mounted keyboard
# through the existing display-basis geometry. Only when that re-base cannot
# run is the keyboard dismissed (462's rule as the fallback).
set -eu
MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_PRESENTER="$MF_PROJECT_DIR/SmallWindow/Presentation/MFSmallWindowShellPresenter.m"
MF_CARRIER="$MF_PROJECT_DIR/SmallWindow/Presentation/MFKeyboardCarrierController.m"
MF_CARRIER_H="$MF_PROJECT_DIR/SmallWindow/Presentation/MFKeyboardCarrierController.h"
fail() { echo "keyboard carrier orientation lock source test failed: $1" >&2; exit 1; }
require() { grep -Fq -- "$2" "$1" || fail "$3"; }
count() { grep -Fc -- "$2" "$1" || true; }
grep -A2 -F -- '@implementation MFKeyboardCarrierRootController' "$MF_CARRIER" | grep -Fq -- '- (UIInterfaceOrientationMask)supportedInterfaceOrientations {' || fail 'the carrier root controller does not declare its orientations'
grep -A3 -F -- '@implementation MFKeyboardCarrierRootController' "$MF_CARRIER" | grep -Fq 'return UIInterfaceOrientationMaskPortrait;' || fail 'the carrier root controller is not portrait-only'
grep -A6 -F -- '@implementation MFKeyboardCarrierRootController' "$MF_CARRIER" | grep -Fq -- '- (BOOL)shouldAutorotate {' || fail 'the carrier root controller does not refuse autorotation'
require "$MF_CARRIER" 'CGRect carrierFixedBounds = windowScene.screen.fixedCoordinateSpace.bounds;' 'the carrier window is not built from the fixed coordinate space'
require "$MF_CARRIER" 'window.frame = carrierFixedBounds;' 'the carrier window frame is not the fixed bounds'
[ "$(count "$MF_CARRIER" 'self.carrierWindow.frame = currentSceneBounds;')" -eq 0 ] || fail 'the carrier still resizes its window from the scene coordinate space'
require "$MF_CARRIER_H" '- (BOOL)handleDisplayChangeForReason:(NSString *)reason;' 'the carrier has no display-change entry point'
require "$MF_CARRIER" 'stringWithFormat:@"display-change:%@"' 'a display change does not schedule a carrier reconcile'
require "$MF_CARRIER" '- (BOOL)dismissMountedKeyboardIfDisplayMappingStale:(NSString *)reason {' 'there is no dismissal fallback for a stale mapping'
require "$MF_CARRIER" 'stage=display-mapping-stale-dismiss' 'the fallback dismissal is not logged'
require "$MF_CARRIER" '[self dismissMountedKeyboardIfDisplayMappingStale:reason];' 'a failed re-base does not fall back to the dismissal'
require "$MF_PRESENTER" 'handleDisplayChangeForReason:reason];' 'the reflow does not hand display changes to the carrier'
[ "$(count "$MF_PRESENTER" 'dismissMountedKeyboardForOrientationChange:')" -eq 0 ] || fail 'the reflow still dismisses the keyboard outright (462)'
require "$MF_PRESENTER" '@"keyboardDisplayChangeScheduled": @(keyboardDisplayChangeScheduled)' 'the commit event does not record the carrier hand-off'
echo 'keyboard carrier orientation lock source tests passed'
