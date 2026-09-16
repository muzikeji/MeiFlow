#!/bin/sh
set -eu
MF_TEST_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TEST_TMP=$(mktemp -d /private/tmp/mf-request-outcome.XXXXXX)
trap 'rm -rf "$MF_TEST_TMP"' EXIT HUP INT TERM
cc -fobjc-arc -Wall -Wextra -Werror -framework Foundation \
    -I"$MF_TEST_ROOT/SmallWindow/Core" \
    "$MF_TEST_ROOT/SmallWindow/Core/MFSmallWindowRequestOutcome.m" \
    "$MF_TEST_ROOT/tests/MFSmallWindowRequestOutcomeTests.m" \
    -o "$MF_TEST_TMP/test"
"$MF_TEST_TMP/test"
