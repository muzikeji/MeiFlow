#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_TEST_BINARY=$(mktemp /private/tmp/mf-notification-conversation-lookup.XXXXXX)
trap 'rm -f "$MF_TEST_BINARY"' EXIT HUP INT TERM

# The real lookup, traversal, challenge and envelope code; only the transport
# is a stand-in (in the test file).
xcrun --sdk macosx clang -fobjc-arc -fblocks -Wall -Wextra -Werror \
    -framework Foundation \
    -I "$MF_PROJECT_DIR" -I "$MF_PROJECT_DIR/SmallWindow/Interaction" -I "$MF_PROJECT_DIR/QuickReply" \
    "$MF_PROJECT_DIR/SmallWindow/Interaction/MFNotificationConversationLookup.m" \
    "$MF_PROJECT_DIR/SmallWindow/Interaction/MFWeChatNotificationIdentityProbe.m" \
    "$MF_PROJECT_DIR/QuickReply/MFNotificationIdentityChallenge.m" \
    "$MF_PROJECT_DIR/QuickReply/MFQQNotificationIdentityMaterial.m" \
    "$MF_PROJECT_DIR/QuickReply/MFQQNotificationIdentityEnvelope.m" \
    "$MF_PROJECT_DIR/QuickReply/MFWeChatNotificationIdentityMaterial.m" \
    "$MF_PROJECT_DIR/QuickReply/MFWeChatNotificationIdentityEnvelope.m" \
    "$MF_PROJECT_DIR/QuickReply/MFDouyinSessionIdentity.m" \
    "$MF_TEST_DIR/MFNotificationConversationLookupTests.m" \
    -o "$MF_TEST_BINARY"

"$MF_TEST_BINARY"
