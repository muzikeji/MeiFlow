#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_TEST_BINARY=$(mktemp /private/tmp/mf-wechat-local-notification-producer.XXXXXX)
trap 'rm -f "$MF_TEST_BINARY"' EXIT HUP INT TERM

xcrun --sdk macosx clang -fobjc-arc -fblocks -Wall -Wextra -Werror \
    -framework Foundation \
    -I"$MF_PROJECT_DIR" \
    "$MF_PROJECT_DIR/QuickReply/MFABIContractMetadata.m" \
    "$MF_PROJECT_DIR/QuickReply/MFQuickReplyPlatform.m" \
    "$MF_PROJECT_DIR/QuickReply/MFWeChatNotificationIdentityMaterial.m" \
    "$MF_PROJECT_DIR/QuickReply/MFWeChatNotificationIdentityEnvelope.m" \
    "$MF_PROJECT_DIR/QuickReply/MFWeChatNotificationServiceIdentityProbe.m" \
    "$MF_PROJECT_DIR/QuickReply/MFWeChatLocalNotificationIdentityProducer.m" \
    "$MF_TEST_DIR/MFWeChatLocalNotificationIdentityProducerTests.m" \
    -o "$MF_TEST_BINARY"

"$MF_TEST_BINARY"
