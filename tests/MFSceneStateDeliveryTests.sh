#!/bin/sh
# Executes the production publisher, serial queue, retry timers and receiver.
# Only UIKit, libSandy and the cross-process CFMessagePort boundary are faked.
set -eu
MF_DELIVERY_PROJECT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_DELIVERY_SOURCE_ROOT=${MF_SCENE_DELIVERY_SOURCE_ROOT:-"$MF_DELIVERY_PROJECT"}
MF_DELIVERY_TMP=$(mktemp -d /private/tmp/mf-scene-state-delivery.XXXXXX)
trap 'rm -rf "$MF_DELIVERY_TMP"' EXIT HUP INT TERM
cc -fobjc-arc -Wall -Wextra -Werror -framework Foundation -framework CoreGraphics \
    -I "$MF_DELIVERY_PROJECT/tests/fixtures/SceneStateUIKit" \
    -I "$MF_DELIVERY_SOURCE_ROOT" -I "$MF_DELIVERY_PROJECT" \
    "$MF_DELIVERY_PROJECT/tests/MFSceneStateDeliveryTests.m" \
    -o "$MF_DELIVERY_TMP/test"
if [ "$#" -eq 0 ]; then
    set -- profile no-port latest burst bounded stale rejected timeout \
        loader-latest loader-expired in-flight recovery-event invalid-generation server-restart foreground-refresh server-refresh-latest port-latest port-expired window-geometry content-layout-isolation immediate-key-window
fi
for scenario do
    "$MF_DELIVERY_TMP/test" "$scenario"
done
