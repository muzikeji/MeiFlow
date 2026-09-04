#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_OUTPUT=$(mktemp /private/tmp/mf-qq-caller-streaming-range.XXXXXX)
trap 'rm -f "$MF_OUTPUT"' EXIT HUP INT TERM

clang -std=c11 -Wall -Wextra -Werror \
    "$MF_PROJECT_DIR/QuickReply/MFQQCallerStreamingRange.c" \
    "$MF_TEST_DIR/MFQQCallerStreamingRangeTests.c" \
    -o "$MF_OUTPUT"
"$MF_OUTPUT"
