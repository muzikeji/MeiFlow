#!/bin/sh
set -eu

MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-douyin-inventory-refresh.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM

cc -std=c11 -Wall -Wextra -Werror \
    -I "$MF_ROOT/QuickReply" \
    "$MF_ROOT/tests/MFDouyinInventoryRefreshPolicyTests.c" \
    "$MF_ROOT/QuickReply/MFDouyinInventoryRefreshPolicy.c" \
    -o "$MF_TMP/test"
"$MF_TMP/test"
