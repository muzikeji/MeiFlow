#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-native-startup.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation -framework CoreGraphics \
 -I "$MF_ROOT/tests/fixtures/ExistingSceneUIKit" -I "$MF_ROOT" \
 -I "$MF_ROOT/SmallWindow/Core" -I "$MF_ROOT/SmallWindow/Scene" -I "$MF_ROOT/SmallWindow/Presentation" \
 "$MF_ROOT/tests/MFNativeStartupLifecycleTests.m" \
 "$MF_ROOT/SmallWindow/Core/MFSmallWindowCoordinator.m" "$MF_ROOT/SmallWindow/Core/MFSmallWindowRequest.m" "$MF_ROOT/Runtime/MFLiveObjects.m" -o "$MF_TMP/test"
"$MF_TMP/test"
