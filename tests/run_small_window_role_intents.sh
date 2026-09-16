#!/bin/sh
set -eu
MF_TEST_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TEST_TMP=$(mktemp -d /private/tmp/mf-three-roles.XXXXXX)
trap 'rm -rf "$MF_TEST_TMP"' EXIT HUP INT TERM
cc -fobjc-arc -Wall -Wextra -Werror -framework Foundation \
 "$MF_TEST_ROOT/SmallWindow/Core/MFSmallWindowSessionRegistry.m" \
 "$MF_TEST_ROOT/tests/MFSmallWindowRoleIntentTests.m" -o "$MF_TEST_TMP/test"
"$MF_TEST_TMP/test"
