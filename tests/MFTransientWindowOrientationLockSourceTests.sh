#!/bin/sh
# 464 (B34 residual): the two transient full-screen windows, the shrink
# takeover canvas and the handoff curtain, follow the launcher (458), the shell
# overlay (461) and the keyboard carrier (463): a portrait-only root
# controller, a frame from the screen's fixed coordinate space (SpringBoard's
# main scene coordinate space lagged the display on the device) and no frame
# rewrite from the scene. Both already place their content through the fixed
# coordinate space; the curtain's rotation bookkeeping reads the display, not
# the canvas, since the canvas no longer rotates.
set -eu
MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_TAKEOVER="$MF_PROJECT_DIR/SmallWindow/Presentation/MFFullscreenShrinkTakeover.m"
MF_CURTAIN="$MF_PROJECT_DIR/SmallWindow/Presentation/MFFullscreenHandoffCurtain.m"
fail() { echo "transient window orientation lock source test failed: $1" >&2; exit 1; }
require() { grep -Fq -- "$2" "$1" || fail "$3"; }
count() { grep -Fc -- "$2" "$1" || true; }
for f in "$MF_TAKEOVER" "$MF_CURTAIN"; do
    n=$(basename "$f" .m)
    require "$f" '- (UIInterfaceOrientationMask)supportedInterfaceOrientations {' "$n: the window root controller does not declare its orientations"
    grep -A1 -F -- '- (UIInterfaceOrientationMask)supportedInterfaceOrientations {' "$f" | grep -Fq 'return UIInterfaceOrientationMaskPortrait;' || fail "$n: the window root controller is not portrait-only"
    grep -A1 -F -- '- (BOOL)shouldAutorotate {' "$f" | grep -Fq 'return NO;' || fail "$n: the window root controller does not refuse autorotation"
    [ "$(count "$f" 'UIViewController *root = [UIViewController new];')" -eq 0 ] || fail "$n: the window still uses a plain root controller"
    [ "$(count "$f" 'scene.coordinateSpace.bounds')" -eq 0 ] || fail "$n: the window is still sized from the scene coordinate space"
    require "$f" 'screen.fixedCoordinateSpace.bounds;' "$n: the window frame is not the fixed coordinate space"
done
require "$MF_TAKEOVER" 'MFFullscreenShrinkTakeoverRootController *root = [MFFullscreenShrinkTakeoverRootController new];' 'the takeover window root controller is not the locked one'
require "$MF_CURTAIN" 'MFFullscreenHandoffCurtainRootController *root = [MFFullscreenHandoffCurtainRootController new];' 'the curtain window root controller is not the locked one'
require "$MF_CURTAIN" 'static BOOL MFFullscreenHandoffCurtainDisplayLandscape(UIScreen *screen) {' 'the curtain has no display-based landscape rule'
[ "$(count "$MF_CURTAIN" 'canvas.bounds.size.width > canvas.bounds.size.height')" -eq 0 ] || fail 'the curtain still reads its rotation from the canvas bounds'
echo 'transient window orientation lock source tests passed'
