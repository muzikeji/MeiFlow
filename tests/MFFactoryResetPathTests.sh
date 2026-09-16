#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-reset-path.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation -I "$MF_ROOT/tests/fixtures/FactoryResetRootHide" "$MF_ROOT/tests/MFFactoryResetPathTests.m" -o "$MF_TMP/test"
"$MF_TMP/test"
