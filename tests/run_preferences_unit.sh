#!/bin/sh
set -eu
MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_TMP=$(mktemp -d /private/tmp/mf-preferences.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation \
    "$MF_PROJECT_DIR/Runtime/MFPreferences.m" "$MF_TEST_DIR/MFPreferencesTests.m" -o "$MF_TMP/test"
"$MF_TMP/test"
