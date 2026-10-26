#!/bin/sh
# 452: a small window opened beside a landscape App belongs to that App's
# screen. When the front display becomes the home screen, the router closes
# every worker whose shell is still in the landscape workspace instead of
# letting it continue as a portrait lightweight window over the home screen
# (user decision 2026-10-20). Lock-screen and in-flight transitions are
# excluded so the lock freeze/restore contract and running handoffs stay as
# they are.
set -eu
MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_LIFECYCLE="$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowService+Lifecycle.inc"
# Audit D1: the worker half of the lifecycle slice compiles into the bundle session.
MF_BUNDLE_LIFECYCLE="$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowBundleSession+Lifecycle.inc"
fail() { echo "landscape home-return close source test failed: $1" >&2; exit 1; }
require() { grep -Fq -- "$2" "$1" || fail "$3"; }
# D20: the front-display policy is the method the composition root hands the
# event to, not a block inside start.
observer_start=$(grep -n -- '- (void)handleFrontDisplayDidChangeAtRoot:(id)frontDisplay {' "$MF_LIFECYCLE" | head -n 1 | cut -d: -f1)
observer_end=$(grep -n -- '- (void)handleSceneHandle:(id)sceneHandle didDestroySceneAtRoot:(id)scene {' "$MF_LIFECYCLE" | head -n 1 | cut -d: -f1)
[ -n "$observer_start" ] && [ -n "$observer_end" ] && [ "$observer_start" -lt "$observer_end" ] || fail 'front display observer not found'
observer=$(sed -n "${observer_start},${observer_end}p" "$MF_LIFECYCLE")
echo "$observer" | grep -Fq 'MFFrontmostApplicationResolutionStateHome' || fail 'the observer does not classify the home screen'
echo "$observer" | grep -Fq 'landscapeWorkspaceActive' || fail 'the observer does not look at the landscape workspace state before the shell reconciles it'
echo "$observer" | grep -Fq 'landscapeWorkspaceEverActive' || fail 'the observer does not use the sticky landscape marker (the live flag is already NO once the display is portrait)'
MF_PRESENTER_H="$MF_PROJECT_DIR/SmallWindow/Presentation/MFSmallWindowShellPresenter.h"
MF_PRESENTER_M="$MF_PROJECT_DIR/SmallWindow/Presentation/MFSmallWindowShellPresenter.m"
require "$MF_PRESENTER_H" 'BOOL landscapeWorkspaceEverActive;' 'the shell presenter does not expose the sticky landscape marker'
require "$MF_PRESENTER_M" 'self.landscapeWorkspaceEverActive = YES;' 'the sticky landscape marker is never set'
require "$MF_PRESENTER_M" 'self.landscapeWorkspaceEverActive = NO;' 'the sticky landscape marker is never reset on detach'
echo "$observer" | grep -Fq 'reason:@"landscape-host-left-to-home"' || fail 'landscape windows are not closed when the host App is left for the home screen'
echo "$observer" | grep -Fq 'MFSystemLockStateResolutionUnlocked' || fail 'the home-return close does not exclude the lock screen'
echo "$observer" | grep -Fq 'routerTransitionInFlight' || fail 'the home-return close does not exclude in-flight router transitions'
# The close must be decided before the worker reconciles its workspace for the
# new (portrait) display, otherwise the landscape flag is already gone.
close_line=$(echo "$observer" | grep -n 'landscape-host-left-to-home' | head -n 1 | cut -d: -f1)
reconcile_line=$(echo "$observer" | grep -n 'handleFrontDisplayDidChange:frontDisplay' | head -n 1 | cut -d: -f1)
[ -n "$close_line" ] && [ -n "$reconcile_line" ] && [ "$close_line" -lt "$reconcile_line" ] || fail 'the home-return close must precede the per-worker front-display reconcile'
# 453: the close must not wait for the front-display event. When the display
# turns portrait the shell leaves the landscape workspace and tells the worker,
# which closes at once if the frontmost is already the home screen or another
# App; a game rotating itself (frontmost unchanged) keeps the window.
MF_OPEN_PIPELINE="$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowBundleSession+OpenPipeline.inc"
require "$MF_PRESENTER_H" 'landscapeWorkspaceExitHandler)(NSString *reason);' 'the shell presenter has no landscape workspace exit handler'
require "$MF_PRESENTER_M" 'BOOL exitedLandscapeWorkspace = self.landscapeWorkspaceActive;' 'the shell does not remember that it was in the landscape workspace before dropping the flag'
require "$MF_PRESENTER_M" 'if (exitedLandscapeWorkspace && self.landscapeWorkspaceExitHandler != nil) {' 'the shell does not report leaving the landscape workspace'
require "$MF_OPEN_PIPELINE" 'presenter.landscapeWorkspaceExitHandler = ^(NSString *exitReason) {' 'the worker does not wire the landscape workspace exit handler'
require "$MF_BUNDLE_LIFECYCLE" '- (void)handleLandscapeWorkspaceExitForReason:(NSString *)reason {' 'the worker has no landscape workspace exit handler'
require "$MF_BUNDLE_LIFECYCLE" '@"landscape-workspace-exited"' 'the landscape workspace exit is not recorded for diagnosis'
require "$MF_BUNDLE_LIFECYCLE" '![frontmostBundleIdentifier isEqualToString:hostBundleIdentifier]' 'a game rotating itself would close the window (host bundle not compared)'
exit_method=$(awk '/^- \(void\)handleLandscapeWorkspaceExitForReason:/{p=1} p{print} p&&/^}/{exit}' "$MF_BUNDLE_LIFECYCLE")
echo "$exit_method" | grep -Fq 'MFFrontmostApplicationResolutionStateHome' || fail 'the exit handler does not treat the home screen as leaving the host'
echo "$exit_method" | grep -Fq 'MFSystemLockStateResolutionUnlocked' || fail 'the exit handler does not exclude the lock screen'
echo "$exit_method" | grep -Fq 'reason:@"landscape-host-left-to-home"' || fail 'the exit handler does not close with the home-return reason'
echo 'landscape home-return close source tests passed'
