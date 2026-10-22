#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_TEST_BINARY=$(mktemp /private/tmp/mf-wechat-notification-activation.XXXXXX)
trap 'rm -f "$MF_TEST_BINARY"' EXIT HUP INT TERM

xcrun --sdk macosx clang -fobjc-arc -fblocks -Wall -Wextra -Werror \
    -framework Foundation \
    "$MF_PROJECT_DIR/QuickReply/WeChat/MFWeChatNotificationIdentityActivationPolicy.m" \
    "$MF_TEST_DIR/MFWeChatNotificationIdentityActivationPolicyTests.m" \
    -o "$MF_TEST_BINARY"

"$MF_TEST_BINARY"
