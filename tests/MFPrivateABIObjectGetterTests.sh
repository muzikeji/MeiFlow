#!/bin/sh
# Behavior test of the strict read-only object getter in Runtime/MFPrivateABI.h
# (audit R22), compiled from the header as is.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
TMP=$(mktemp -d /private/tmp/mf-private-abi-getter.XXXXXX)
trap 'rm -rf "$TMP"' EXIT HUP INT TERM
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation -I "$ROOT" \
    "$ROOT/tests/MFPrivateABIObjectGetterTests.m" -o "$TMP/test"
"$TMP/test"
