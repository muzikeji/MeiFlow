#!/bin/sh
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
TMP=$(mktemp -d /private/tmp/mf-launcher-visibility-log.XXXXXX)
trap 'rm -rf "$TMP"' EXIT HUP INT TERM
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation -I "$ROOT" \
    "$ROOT/tests/MFLauncherVisibilityLogTests.m" \
    "$ROOT/SmallWindow/Interaction/MFLauncherVisibilityLog.m" -o "$TMP/test"
"$TMP/test"
