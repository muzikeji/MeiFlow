#!/bin/sh
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
TMP=$(mktemp -d /private/tmp/mf-prepared353.XXXXXX)
trap 'rm -rf "$TMP"' EXIT HUP INT TERM
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -Wno-incomplete-implementation -Wno-protocol -Wno-nullability-completeness \
 -framework Foundation -framework CoreGraphics -I "$ROOT/tests/fixtures/ExistingSceneUIKit" -I "$ROOT" \
 -I "$ROOT/SmallWindow/Core" -I "$ROOT/SmallWindow/Scene" -I "$ROOT/SmallWindow/Presentation" \
 "$ROOT/tests/MFPreparedReceiver353Tests.m" "$ROOT/SmallWindow/Core/MFSmallWindowCoordinator.m" \
 "$ROOT/SmallWindow/Core/MFSmallWindowRequest.m" "$ROOT/SmallWindow/Scene/MFSceneSurfaceHandoffRegistry.m" \
 "$ROOT/SmallWindow/Scene/MFSceneSurfaceColdCandidate.m" "$ROOT/Runtime/MFLiveObjects.m" -o "$TMP/test"
"$TMP/test"
