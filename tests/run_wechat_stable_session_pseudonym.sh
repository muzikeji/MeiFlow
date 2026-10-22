#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_OUTPUT=$(mktemp /private/tmp/mf-wechat-stable-session-pseudonym.XXXXXX)
trap 'rm -f "$MF_OUTPUT"' EXIT HUP INT TERM

xcrun --sdk macosx clang -fobjc-arc -fblocks -Wall -Wextra -Werror \
    -framework Foundation \
    "$MF_PROJECT_DIR/QuickReply/Shared/MFQuickReplyPseudonymKeyMaterial.m" \
    "$MF_PROJECT_DIR/QuickReply/WeChat/MFWeChatStableSessionPseudonym.m" \
    "$MF_TEST_DIR/MFWeChatStableSessionPseudonymTests.m" \
    -o "$MF_OUTPUT"
"$MF_OUTPUT"
