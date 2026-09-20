#!/bin/sh
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
PROBE_H="$ROOT/SmallWindow/Scene/MFSceneSessionRuntimeProbe.h"
PROBE_M="$ROOT/SmallWindow/Scene/MFSceneSessionRuntimeProbe.m"
PROVIDER="$ROOT/SmallWindow/Scene/MFIOS17SceneSessionProvider.m"
MAKEFILE="$ROOT/Makefile"

fail() { echo "MFSceneSessionRuntimeProbe source test failed: $1" >&2; exit 1; }
[ -f "$PROBE_H" ] || fail 'read-only Scene probe header must exist'
[ -f "$PROBE_M" ] || fail 'read-only Scene probe implementation must exist'
grep -Fq 'SmallWindow/Scene/MFSceneSessionRuntimeProbe.m' "$MAKEFILE" || \
    fail 'read-only Scene probe must be compiled as an independent source'
grep -Fq '#import "MFSceneSessionRuntimeProbe.h"' "$PROVIDER" || \
    fail 'Scene provider must consume the independent read-only probe'
for symbol in \
    MFSceneSessionRuntimeMethodTypes \
    MFSceneSessionRuntimeHasExactMethod \
    MFSceneSessionRuntimeObjectGetter \
    MFSceneSessionRuntimeObjectToken; do
    grep -Fq "$symbol" "$PROBE_H" || fail "probe API missing: $symbol"
done
if grep -Eq '^static (Method MFSceneSessionMethod|NSString \*MFSceneSessionMethodTypes|BOOL MFSceneSessionHasExactMethod|id MFSceneSessionObjectGetter|NSString \*MFSceneSessionObjectToken)\(' "$PROVIDER"; then
    fail 'provider still owns extracted read-only probe implementation'
fi
echo 'PASS Scene session read-only probe ownership source wiring'
