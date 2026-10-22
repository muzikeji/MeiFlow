#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_RESOLVER="$MF_PROJECT_DIR/QuickReply/Shared/MFABICapabilityResolver.m"
MF_CAPABILITY="$MF_PROJECT_DIR/QuickReply/App/MFDouyinRuntimeCapability.m"
MF_BINARY=$(mktemp /private/tmp/mf-douyin-runtime-capability.XXXXXX)
trap 'rm -f "$MF_BINARY"' EXIT HUP INT TERM

xcrun --sdk macosx clang -fobjc-arc -fblocks -Wall -Wextra -Werror \
    -framework Foundation \
    "$MF_RESOLVER" \
    "$MF_CAPABILITY" \
    "$MF_TEST_DIR/MFDouyinRuntimeCapabilityTests.m" \
    -o "$MF_BINARY"
"$MF_BINARY"
