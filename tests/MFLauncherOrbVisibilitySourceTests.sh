#!/bin/sh
# 454: the panda orb decision has two inputs that change at runtime without a
# follow-up refresh (lock state, unresolved orientation). The launcher now
# re-evaluates on every lock-state change, re-samples an unresolved verdict a
# bounded number of times while an App is in front, and keeps every change of
# the decision in a durable file so a vanished orb can be explained later.
set -eu
MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_LAUNCHER="$MF_PROJECT_DIR/SmallWindow/Interaction/MFSmallWindowLauncherController.m"
MF_MAKEFILE="$MF_PROJECT_DIR/Makefile"
fail() { echo "launcher orb visibility source test failed: $1" >&2; exit 1; }
require() { grep -Fq -- "$2" "$1" || fail "$3"; }
require "$MF_LAUNCHER" 'name:MFSystemLockStateDidChangeNotification' 'the launcher does not observe lock-state changes (through the shared observer, audit R28)'
require "$MF_LAUNCHER" '[self reloadPreferencesForReason:@"lock-state-changed"];' 'a lock-state change does not re-evaluate the orb'
require "$MF_LAUNCHER" 'refreshOrientationForReason:@"unresolved-resample"' 'an unresolved orientation verdict is never re-sampled'
require "$MF_LAUNCHER" 'if (attempt >= 4) {' 'the re-sample series is not bounded'
require "$MF_LAUNCHER" 'self.orientationRefreshGeneration != generation' 'a re-sample is not cancelled by a newer refresh'
require "$MF_LAUNCHER" 'if (!resolved && frontmostApplication) {' 'the re-sample is not limited to an App in front'
require "$MF_LAUNCHER" '@"kind": @"orb-decision",' 'orb decisions are not written to the durable log'
require "$MF_LAUNCHER" '@"kind": @"window-visibility",' 'window visibility changes are not written to the durable log'
require "$MF_LAUNCHER" 'self.lastShowPandaDecision != showPanda' 'the durable log is not limited to decision changes'
require "$MF_MAKEFILE" 'SmallWindow/Interaction/MFLauncherVisibilityLog.m' 'the durable log is not compiled into the main dylib'
echo 'launcher orb visibility source tests passed'
