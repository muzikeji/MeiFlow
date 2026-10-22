#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_OUTPUT=$(mktemp /private/tmp/mf-wechat-display-capability.XXXXXX)
trap 'rm -f "$MF_OUTPUT"' EXIT HUP INT TERM

xcrun --sdk macosx clang -fobjc-arc -fblocks -Wall -Wextra -Werror \
    -DMF_WECHAT_DISPLAY_CAPABILITY_TESTING \
    -framework Foundation \
    "$MF_PROJECT_DIR/QuickReply/Shared/MFABICapabilityResolver.m" \
    "$MF_PROJECT_DIR/QuickReply/WeChat/MFWeChatDisplayCapabilityRegistry.m" \
    "$MF_TEST_DIR/MFWeChatDisplayCapabilityRegistryTests.m" \
    -o "$MF_OUTPUT"
"$MF_OUTPUT"
