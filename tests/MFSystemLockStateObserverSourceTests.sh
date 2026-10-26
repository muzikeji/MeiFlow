#!/bin/sh
# Audit R28 (2026-10-22): com.apple.springboard.lockstate is observed once, by
# Runtime/MFSystemLockState on the main queue, and re-posted as
# MFSystemLockStateDidChangeNotification. The small-window service (lock
# recovery diagnostics), the launcher (orb decision) and the keyboard carrier
# observe that notification; nothing else registers for the Darwin name, and
# the service no longer reloads the launcher's preferences on a lock change.
set -eu
MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
fail() { echo "MFSystemLockStateObserverSourceTests failed: $1" >&2; exit 1; }
require() { grep -Fq -- "$2" "$1" || fail "$3"; }
MF_LOCK="$MF_PROJECT_DIR/Runtime/MFSystemLockState.m"
MF_COMPOSITION="$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowComposition.m"
MF_RECOVERY="$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowLockRecoveryController.inc"
MF_LAUNCHER="$MF_PROJECT_DIR/SmallWindow/Interaction/MFSmallWindowLauncherController.m"
MF_CARRIER="$MF_PROJECT_DIR/SmallWindow/Presentation/MFKeyboardCarrierController.m"
# one registration, in the shared unit, on the main queue, failing closed
registrations=$(grep -rl 'MF_NOTIFY_SPRINGBOARD_LOCKSTATE' "$MF_PROJECT_DIR/Runtime" "$MF_PROJECT_DIR/SmallWindow" "$MF_PROJECT_DIR/QuickReply" "$MF_PROJECT_DIR/Barrage" "$MF_PROJECT_DIR/Tweak.xm" "$MF_PROJECT_DIR/prefs" | grep -v 'README' | sort | tr '\n' ' ')
[ "$registrations" = "$MF_PROJECT_DIR/Runtime/MFConstants.h $MF_PROJECT_DIR/Runtime/MFSystemLockState.m " ] ||
    fail "the lockstate name is referenced outside its definition and the shared observer: $registrations"
[ "$(grep -c 'notify_register_dispatch(' "$MF_LOCK")" -eq 1 ] || fail 'the shared unit must register exactly once'
require "$MF_LOCK" 'MF_NOTIFY_SPRINGBOARD_LOCKSTATE, &token, dispatch_get_main_queue()' 'the registration is not on the main queue'
require "$MF_LOCK" 'BOOL locked = status != NOTIFY_STATUS_OK || rawState != 0;' 'an unreadable state must count as locked'
require "$MF_LOCK" 'postNotificationName:MFSystemLockStateDidChangeNotification' 'the change is not re-posted'
require "$MF_LOCK" 'if (MFSystemLockStateToken >= 0) {' 'the registration is not idempotent'
for f in "$MF_COMPOSITION" "$MF_LAUNCHER" "$MF_CARRIER"; do
    require "$f" 'name:MFSystemLockStateDidChangeNotification' "$(basename "$f") does not observe the shared notification"
    require "$f" 'MFSystemLockStateStartObserving()' "$(basename "$f") does not start the shared observer"
done
! grep -rq 'notify_register_check(\|notify_register_dispatch(' "$MF_PROJECT_DIR/SmallWindow" || fail 'SmallWindow still registers notify observers of its own'
# the service handler only runs the lock diagnostics; the launcher reloads itself
python3 - "$MF_RECOVERY" "$MF_LAUNCHER" <<'PYCODE'
import sys
recovery, launcher = (open(p).read() for p in sys.argv[1:])
a = recovery.index('- (void)handleSystemLockStateDidChangeNotification:(NSNotification *)notification {')
b = recovery.index('\n}\n', a)
body = recovery[a:b]
assert 'handleLockStateDiagnosticNotification' in body and 'reloadPreferences' not in body, 'the service handler must only run the lock diagnostics'
a = launcher.index('- (void)systemLockStateDidChange:(NSNotification *)notification {')
b = launcher.index('\n}\n', a)
assert '[self reloadPreferencesForReason:@"lock-state-changed"];' in launcher[a:b]
print('PASS lock-state observer: one registration, three observers, launcher reloads itself')
PYCODE
echo 'MFSystemLockStateObserverSourceTests passed'
