#!/bin/sh
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
HEADER="$ROOT/SmallWindow/Scene/MFSceneOwnerHandoffRuntimeProbe.h"
IMPL="$ROOT/SmallWindow/Scene/MFSceneOwnerHandoffRuntimeProbe.m"
CONTROLLER="$ROOT/SmallWindow/Scene/MFSceneOwnerHandoffController.m"
MAKEFILE="$ROOT/Makefile"

fail() { echo "MFSceneOwnerHandoffRuntimeProbe source test failed: $1" >&2; exit 1; }
[ -f "$HEADER" ] || fail 'owner handoff read-only probe header must exist'
[ -f "$IMPL" ] || fail 'owner handoff read-only probe implementation must exist'
grep -Fq 'SmallWindow/Scene/MFSceneOwnerHandoffRuntimeProbe.m' "$MAKEFILE" || \
    fail 'owner handoff read-only probe must be independently compiled'
grep -Fq '#import "MFSceneOwnerHandoffRuntimeProbe.h"' "$CONTROLLER" || \
    fail 'owner handoff controller must consume the independent probe'
for symbol in \
    MFSceneOwnerHandoffRuntimeMethodTypes \
    MFSceneOwnerHandoffRuntimeDirectInstanceMethod \
    MFSceneOwnerHandoffRuntimeClassRelationship \
    MFSceneOwnerHandoffRuntimeObjectToken; do
    grep -Fq "$symbol" "$HEADER" || fail "probe API missing: $symbol"
done
for old in \
    'static char MFSceneOwnerHandoffUnqualifiedType' \
    'static NSString *MFSceneOwnerHandoffMethodTypes' \
    'static Method MFSceneOwnerHandoffDirectInstanceMethod' \
    'static BOOL MFSceneOwnerHandoffClassIsSubclassOfClass' \
    'static NSString *MFSceneOwnerHandoffClassRelationship' \
    'static NSString *MFSceneOwnerHandoffObjectToken'; do
    if grep -Fq "$old" "$CONTROLLER"; then
        fail 'owner handoff controller still owns extracted read-only probe implementation'
    fi
done
echo 'PASS owner handoff read-only probe ownership source wiring'
