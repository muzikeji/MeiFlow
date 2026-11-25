#!/bin/sh
# 2026-11-25 audit F12: every lock in Runtime/MFInterprocessBridgeCore.m is its
# message family's state object. The class methods locked the class object
# while the static functions locked the family object (afd1e52), so the App's
# foreground mailbox and keyboard state lost mutual exclusion across threads.
# The real unit runs under ThreadSanitizer (ports faked); a race fails the run.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
CORE="$ROOT/Runtime/MFInterprocessBridgeCore.m"
fail() { echo "MFBridgeCoreLockFamilyTests failed: $1" >&2; exit 1; }
if grep -Eq '@synchronized *\( *(self|MFInterprocessBridgeCore\.class|\[self class\]) *\)' "$CORE"; then
    fail 'a block locks the class object instead of its message family state'
fi
others=$(grep -Eo '@synchronized *\([^)]*\)+' "$CORE" | grep -Ev '@synchronized *\(MFBridge(Port|Barrage|Foreground|Keyboard|Diagnostics)\(\)\)' || true)
[ -z "$others" ] || fail "unexpected lock object: $others"
TMP=$(mktemp -d /private/tmp/mf-bridge-core-locks.XXXXXX)
trap 'rm -rf "$TMP"' EXIT HUP INT TERM
cc -fobjc-arc -fblocks -fsanitize=thread -g -O1 -Wall -Wextra -Werror -framework Foundation -I "$ROOT" \
    "$ROOT/tests/MFBridgeCoreLockFamilyTests.m" -o "$TMP/test"
for mode in foreground keyboard; do
    TSAN_OPTIONS="halt_on_error=1 exitcode=66" "$TMP/test" "$mode" > "$TMP/$mode.log" 2>&1 || {
        grep -E 'WARNING: ThreadSanitizer|SUMMARY' "$TMP/$mode.log" | head -4 >&2
        fail "$mode: the unit is not race-free under ThreadSanitizer"
    }
    grep -E '^PASS' "$TMP/$mode.log"
done
