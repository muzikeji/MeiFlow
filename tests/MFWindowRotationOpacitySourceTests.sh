#!/bin/sh
# 455/457 (B32): MeiFlow's windows sit in SpringBoard's main window scene and
# are rotated by UIKit with it. 455 made both long-lived windows (launcher,
# shell overlay) and their root views non-opaque and switched the 453
# hide-during-rotation off; the device showed the black canvas back at once,
# so 457 keeps the non-opaque flags (harmless) and turns the hide back on: the
# launcher window is off screen for the rotation transition.
set -eu
MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_LAUNCHER="$MF_PROJECT_DIR/SmallWindow/Interaction/MFSmallWindowLauncherController.m"
MF_PRESENTER="$MF_PROJECT_DIR/SmallWindow/Presentation/MFSmallWindowShellPresenter.m"
fail() { echo "window rotation opacity source test failed: $1" >&2; exit 1; }
count() { grep -Fc -- "$2" "$1" || true; }
[ "$(count "$MF_LAUNCHER" 'window.opaque = NO;')" -ge 1 ] || fail 'the launcher window is still opaque-flagged'
[ "$(count "$MF_LAUNCHER" 'rootController.view.opaque = NO;')" -ge 1 ] || fail 'the launcher root view is still opaque-flagged'
[ "$(count "$MF_PRESENTER" 'window.opaque = NO;')" -ge 1 ] || fail 'the shell overlay window is still opaque-flagged'
[ "$(count "$MF_PRESENTER" 'rootController.view.opaque = NO;')" -ge 1 ] || fail 'the shell root view is still opaque-flagged'
grep -Fq -- 'static BOOL const MFLauncherHidesWindowDuringRotation = YES;' "$MF_LAUNCHER" || fail 'the rotation-time hide is off (455 regression: black canvas and orb swing on every flip)'
grep -Fq -- '!(MFLauncherHidesWindowDuringRotation && self.rotationTransitionInFlight)' "$MF_LAUNCHER" || fail 'the rotation hide is not gated by the switch'
echo 'window rotation opacity source tests passed'
