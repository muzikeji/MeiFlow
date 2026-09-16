#!/bin/sh
set -eu
MF_TRANS_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TRANS_TMP=$(mktemp -d /private/tmp/mf-trans-test.XXXXXX)
trap 'rm -rf "$MF_TRANS_TMP"' EXIT HUP INT TERM
cc -std=c11 -Wall -Wextra -Werror "$MF_TRANS_ROOT/SmallWindow/Geometry/MFSmallWindowTransitionGeometry.c" "$MF_TRANS_ROOT/tests/MFSmallWindowTransitionGeometryTests.c" -lm -o "$MF_TRANS_TMP/test"
"$MF_TRANS_TMP/test"
cc -std=c11 -Wall -Wextra -Werror "$MF_TRANS_ROOT/SmallWindow/Geometry/MFSmallWindowTransitionGeometry.c" "$MF_TRANS_ROOT/tests/MFInteractiveTransitionPolicyTests.c" -lm -o "$MF_TRANS_TMP/policy"
"$MF_TRANS_TMP/policy"
