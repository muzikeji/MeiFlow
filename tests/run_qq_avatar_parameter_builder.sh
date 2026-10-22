#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_HEADER="$MF_PROJECT_DIR/QuickReply/App/MFQQAvatarParameterBuilder.h"
MF_SOURCE="$MF_PROJECT_DIR/QuickReply/App/MFQQAvatarParameterBuilder.m"
MF_MAKEFILE="$MF_PROJECT_DIR/Makefile"
MF_BINARY=$(mktemp /private/tmp/mf-qq-avatar-parameter-builder.XXXXXX)
trap 'rm -f "$MF_BINARY"' EXIT HUP INT TERM

fail() {
    echo "MFQQ avatar parameter builder test failed: $1" >&2
    exit 1
}

[ -f "$MF_HEADER" ] || fail 'parameter builder header is missing'
[ -f "$MF_SOURCE" ] || fail 'parameter builder implementation is missing'

xcrun --sdk macosx clang -fobjc-arc -Wall -Wextra -Werror \
    -framework Foundation \
    "$MF_SOURCE" \
    "$MF_TEST_DIR/MFQQAvatarParameterBuilderTests.m" \
    -o "$MF_BINARY"
"$MF_BINARY"

grep -Fq 'QuickReply/App/MFQQAvatarParameterBuilder.m' "$MF_MAKEFILE" ||
    fail 'parameter builder is not compiled'

echo 'MFQQ avatar parameter builder source tests passed'
