#!/bin/sh
# 2026-11-25 audit D23: Runtime/MFVerboseLogging.h is header-only for fixtures
# (one cached value and one Darwin observer per translation unit). The main
# dylib is built with MF_VERBOSE_LOGGING_SHARED_UNIT, so that state exists
# once, in Runtime/MFVerboseLogging.m, and the other units call the exported
# MFVerboseLoggingEnabled().
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
fail() { echo "MFVerboseLoggingSharedUnitTests failed: $1" >&2; exit 1; }
grep -Eq '^MeiFlow_CFLAGS = .*-DMF_VERBOSE_LOGGING_SHARED_UNIT=1' "$ROOT/Makefile" || fail 'the main dylib is not built with the shared-unit flag'
grep -Fq 'Runtime/MFVerboseLogging.m' "$ROOT/Makefile" || fail 'the shared unit is not in the main dylib'
grep -E '^MeiFlowCamera_(CFLAGS|FILES)' "$ROOT/Makefile" | grep -q 'MF_VERBOSE_LOGGING_SHARED_UNIT\|MFVerboseLogging.m' && fail 'the camera dylib must stay header-only'
grep -q 'MF_VERBOSE_LOGGING_SHARED_UNIT' "$ROOT/prefs/Makefile" "$ROOT/Diagnostics/Makefile" && fail 'the settings bundle and the diagnostics service must stay header-only'
[ "$(grep -c 'CFNotificationCenterAddObserver(' "$ROOT/Runtime/MFVerboseLogging.h")" -eq 1 ] || fail 'the gate registers exactly one observer per definition'
TMP=$(mktemp -d /private/tmp/mf-verbose-shared.XXXXXX)
trap 'rm -rf "$TMP"' EXIT HUP INT TERM
cat > "$TMP/a.m" <<'SRC'
#import <Foundation/Foundation.h>
#import "Runtime/MFVerboseLogging.h"
BOOL MFTestOtherUnitEnabled(void);
int main(void) { MFVerboseLog(@"x"); return (MFVerboseLoggingEnabled() == MFTestOtherUnitEnabled()) ? 0 : 1; }
SRC
cat > "$TMP/b.m" <<'SRC'
#import <Foundation/Foundation.h>
#import "Runtime/MFVerboseLogging.h"
BOOL MFTestOtherUnitEnabled(void) { return MFVerboseLoggingEnabled(); }
SRC
# Header-only: every unit carries its own definition and links by itself.
cc -fobjc-arc -Wall -Wextra -Werror -framework Foundation -I "$ROOT" "$TMP/a.m" "$TMP/b.m" -o "$TMP/header" || fail 'the header-only mode no longer compiles'
"$TMP/header" || fail 'header-only units disagree'
# Shared unit: the two units reference one exported function.
cc -fobjc-arc -Wall -Wextra -Werror -DMF_VERBOSE_LOGGING_SHARED_UNIT=1 -framework Foundation -I "$ROOT" \
    "$TMP/a.m" "$TMP/b.m" "$ROOT/Runtime/MFVerboseLogging.m" -o "$TMP/shared" || fail 'the shared-unit mode does not link'
"$TMP/shared" || fail 'shared units disagree'
[ "$(nm "$TMP/shared" | grep -c 'MFVerboseLoggingCachedValue')" -eq 1 ] || fail 'the shared build must hold exactly one cached value'
[ "$(nm "$TMP/header" | grep -c 'MFVerboseLoggingCachedValue')" -eq 2 ] || fail 'the header-only build is expected to hold one cached value per unit'
if cc -fobjc-arc -DMF_VERBOSE_LOGGING_SHARED_UNIT=1 -framework Foundation -I "$ROOT" "$TMP/a.m" "$TMP/b.m" -o "$TMP/missing" 2>/dev/null; then
    fail 'with the flag a unit must not define the gate itself'
fi
echo 'PASS verbose logging: header-only for fixtures, one shared state in the main dylib'
