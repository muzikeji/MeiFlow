#!/bin/sh
set -eu
MF_SYSTEM_ORIENTATION_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_SYSTEM_ORIENTATION_TMP=$(mktemp -d /private/tmp/mf-system-orientation.XXXXXX)
trap 'rm -rf "$MF_SYSTEM_ORIENTATION_TMP"' EXIT HUP INT TERM
cat > "$MF_SYSTEM_ORIENTATION_TMP/substrate.h" <<'HEADER'
#include <objc/runtime.h>
void MSHookMessageEx(Class cls, SEL selector, IMP replacement, IMP *original);
HEADER
cc -fobjc-arc -Wall -Wextra -Werror -framework Foundation -framework CoreGraphics \
    -I "$MF_SYSTEM_ORIENTATION_TMP" -I "$MF_SYSTEM_ORIENTATION_ROOT" \
    -I "$MF_SYSTEM_ORIENTATION_ROOT/SmallWindow/Service" -I "$MF_SYSTEM_ORIENTATION_ROOT/SmallWindow/System" \
    "$MF_SYSTEM_ORIENTATION_ROOT/tests/MFSceneOrientationSystemObserverTests.m" "$MF_SYSTEM_ORIENTATION_ROOT/Runtime/MFPrivateABI.m" \
    -o "$MF_SYSTEM_ORIENTATION_TMP/test"
"$MF_SYSTEM_ORIENTATION_TMP/test"
