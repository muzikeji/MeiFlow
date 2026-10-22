#!/bin/sh
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
PROBE_H="$ROOT/SmallWindow/Presentation/MFSmallWindowSurfaceReader.h"
PROBE_M="$ROOT/SmallWindow/Presentation/MFSmallWindowSurfaceReader.m"
PRESENTER="$ROOT/SmallWindow/Presentation/MFSmallWindowShellPresenter.m"
MAKEFILE="$ROOT/Makefile"

fail() {
    echo "MFSmallWindowSurfaceReader source test failed: $1" >&2
    exit 1
}

[ -f "$PROBE_H" ] || fail 'surface probe header must exist'
[ -f "$PROBE_M" ] || fail 'surface probe implementation must exist'
grep -Fq 'SmallWindow/Presentation/MFSmallWindowSurfaceReader.m' "$MAKEFILE" ||
    fail 'surface probe must be compiled independently'
grep -Fq '#import "MFSmallWindowSurfaceReader.h"' "$PRESENTER" ||
    fail 'Shell presenter must consume the independent surface probe'
for symbol in \
    MFSmallWindowSurfaceObjectToken \
    MFSmallWindowSurfaceLayerSnapshot \
    MFSmallWindowSurfaceReadPresentationView \
    MFSmallWindowSurfaceClientSurfaceEvidence; do
    grep -Fq "$symbol" "$PROBE_H" || fail "surface probe API missing: $symbol"
done
for old in \
    'static NSString *MFShellObjectToken' \
    'static NSDictionary<NSString *, id> *MFShellLayerSnapshot' \
    'static UIView *MFShellReadPresentationView' \
    'static NSDictionary<NSString *, id> *MFShellClientSurfaceEvidence'; do
    if grep -Fq "$old" "$PRESENTER"; then
        fail "Shell presenter still owns extracted observation helper: $old"
    fi
done
for forbidden in \
    'MSHookMessageEx' \
    'dispatch_after' \
    'closeActiveWindow' \
    'recordReportEvent'; do
    if grep -Fq "$forbidden" "$PROBE_M"; then
        fail "surface probe contains mutable Service ownership: $forbidden"
    fi
done
echo 'PASS SmallWindow surface observation probe ownership source wiring'
