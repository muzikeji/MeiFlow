#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_TEST_BINARY=$(mktemp /private/tmp/mf-wechat-notification-material.XXXXXX)
trap 'rm -f "$MF_TEST_BINARY"' EXIT HUP INT TERM

xcrun --sdk macosx clang -fobjc-arc -fblocks -Wall -Wextra -Werror \
    -framework Foundation \
    "$MF_PROJECT_DIR/QuickReply/MFWeChatStableSessionPseudonym.m" \
    "$MF_PROJECT_DIR/QuickReply/MFWeChatNotificationIdentityMaterial.m" \
    "$MF_TEST_DIR/MFWeChatNotificationIdentityMaterialTests.m" \
    -o "$MF_TEST_BINARY"

"$MF_TEST_BINARY"
