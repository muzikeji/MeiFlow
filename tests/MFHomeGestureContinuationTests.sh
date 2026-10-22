#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-home-continuation.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
cc -fobjc-arc -Wall -Wextra -Werror -Wno-unused-function -Wno-nullability-completeness -framework Foundation -framework CoreGraphics -framework QuartzCore \
 -I "$MF_ROOT" "$MF_ROOT/tests/MFHomeGestureContinuationTests.m" "$MF_ROOT/Runtime/MFPrivateABI.m" -o "$MF_TMP/test"
"$MF_TMP/test"
