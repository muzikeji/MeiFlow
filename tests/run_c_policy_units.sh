#!/bin/sh
# Pure C policy units that have no other runner: async operation validation
# and the small-window display-basis policy.
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_TMP=$(mktemp -d /private/tmp/mf-c-policy-units.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM

cc -std=c11 -Wall -Wextra -Werror \
    "$MF_PROJECT_DIR/Runtime/MFAsyncOperationPolicy.c" \
    "$MF_TEST_DIR/MFAsyncOperationPolicyTests.c" \
    -o "$MF_TMP/async-operation-policy"
"$MF_TMP/async-operation-policy"

cc -std=c11 -Wall -Wextra -Werror \
    "$MF_PROJECT_DIR/SmallWindow/Geometry/MFSmallWindowDisplayBasisPolicy.c" \
    "$MF_TEST_DIR/MFSmallWindowDisplayBasisPolicyTests.c" \
    -o "$MF_TMP/display-basis-policy"
"$MF_TMP/display-basis-policy"

echo "C policy units passed"
