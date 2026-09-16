#!/bin/sh
set -eu
MF_RESET_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_RESET_TMP=$(mktemp -d /private/tmp/mf-reset-test.XXXXXX)
trap 'rm -rf "$MF_RESET_TMP"' EXIT HUP INT TERM
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation "$MF_RESET_ROOT/tests/MFFactoryResetTests.m" -o "$MF_RESET_TMP/test"
"$MF_RESET_TMP/test"
