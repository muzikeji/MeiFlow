#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_OUTPUT=$(mktemp /private/tmp/mf-wechat-avatar-cache-policy.XXXXXX)
trap 'rm -f "$MF_OUTPUT"' EXIT HUP INT TERM

MF_POLICY_SOURCE="$MF_PROJECT_DIR/QuickReply/WeChat/MFWeChatAvatarCachePolicy.c"
if [ -f "$MF_POLICY_SOURCE" ]; then
    cc -std=c11 -Wall -Wextra -Werror \
        -I"$MF_PROJECT_DIR" \
        "$MF_POLICY_SOURCE" \
        "$MF_TEST_DIR/MFWeChatAvatarCachePolicyTests.c" \
        -o "$MF_OUTPUT"
else
    cc -std=c11 -Wall -Wextra -Werror \
        -I"$MF_PROJECT_DIR" \
        "$MF_TEST_DIR/MFWeChatAvatarCachePolicyTests.c" \
        -o "$MF_OUTPUT"
fi
"$MF_OUTPUT"
