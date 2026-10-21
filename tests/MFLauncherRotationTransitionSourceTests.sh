#!/bin/sh
# 453 (B32 experiment): the launcher window is rotated by UIKit together with
# SpringBoard's main window scene. Its root controller reports every
# interface rotation; the launcher hides the window for the duration of the
# transition (restored by the coordinator's completion or a 1.5 s safety
# timer) and records a launcher-rotation-transition event so the capture gets
# the rotation timing from SpringBoard's own process.
set -eu
MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_LAUNCHER="$MF_PROJECT_DIR/SmallWindow/Interaction/MFSmallWindowLauncherController.m"
fail() { echo "launcher rotation transition source test failed: $1" >&2; exit 1; }
require() { grep -Fq -- "$2" "$1" || fail "$3"; }
require "$MF_LAUNCHER" '@interface MFLauncherRootViewController : UIViewController' 'the launcher window has no rotation-aware root controller'
require "$MF_LAUNCHER" '- (void)viewWillTransitionToSize:(CGSize)size' 'the root controller does not observe interface rotations'
require "$MF_LAUNCHER" '[super viewWillTransitionToSize:size withTransitionCoordinator:coordinator];' 'the root controller skips the UIKit transition'
require "$MF_LAUNCHER" 'MFLauncherRootViewController *rootController = [MFLauncherRootViewController new];' 'the launcher window still uses a plain root controller'
require "$MF_LAUNCHER" 'rootController.rotationTransitionHandler = ^(BOOL began, CGSize size) {' 'the rotation handler is not wired'
require "$MF_LAUNCHER" 'MFLauncherHidesWindowDuringRotation && self.rotationTransitionInFlight' 'the rotation-time hide fallback is gone'
require "$MF_LAUNCHER" '@"launcher-rotation-transition"' 'rotation transitions are not recorded'
require "$MF_LAUNCHER" '(int64_t)(1.5 * NSEC_PER_SEC)' 'a missed completion would keep the orb hidden (no safety timer)'
require "$MF_LAUNCHER" 'self.rotationTransitionGeneration == generation' 'the safety timer is not generation-guarded'
echo 'launcher rotation transition source tests passed'
