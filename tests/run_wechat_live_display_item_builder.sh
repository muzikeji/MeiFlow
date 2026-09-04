#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_OUTPUT=$(mktemp /private/tmp/mf-wechat-live-display-builder.XXXXXX)
trap 'rm -f "$MF_OUTPUT"' EXIT HUP INT TERM

xcrun --sdk macosx clang -fobjc-arc -fblocks -Wall -Wextra -Werror \
    -framework Foundation \
    "$MF_PROJECT_DIR/QuickReply/MFQuickReplyLiveDisplayState.m" \
    "$MF_PROJECT_DIR/QuickReply/MFWeChatStableSessionPseudonym.m" \
    "$MF_PROJECT_DIR/QuickReply/MFWeChatLiveDisplayItemBuilder.m" \
    "$MF_TEST_DIR/MFWeChatLiveDisplayItemBuilderTests.m" \
    -o "$MF_OUTPUT"
"$MF_OUTPUT"
