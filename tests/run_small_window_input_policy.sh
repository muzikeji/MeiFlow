#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-input-policy.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
cc -std=c11 -Wall -Wextra -Werror "$MF_ROOT/SmallWindow/Geometry/MFSmallWindowInputPolicy.c" "$MF_ROOT/tests/MFSmallWindowInputPolicyTests.c" -lm -o "$MF_TMP/test"
"$MF_TMP/test"
