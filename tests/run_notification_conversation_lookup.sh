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
    -I "$MF_PROJECT_DIR" -I "$MF_PROJECT_DIR/SmallWindow/Interaction" -I "$MF_PROJECT_DIR/QuickReply/Shared" -I "$MF_PROJECT_DIR/QuickReply/SpringBoard" -I "$MF_PROJECT_DIR/QuickReply/WeChat" -I "$MF_PROJECT_DIR/QuickReply/App" -I "$MF_PROJECT_DIR/QuickReply/Extension" \
    "$MF_PROJECT_DIR/Notification/MFNotificationConversationLookup.m" \
    "$MF_PROJECT_DIR/QuickReply/Shared/MFQuickReplyPlatform.m" \
    "$MF_PROJECT_DIR/Notification/MFNotificationIdentityCandidates.m" \
    "$MF_PROJECT_DIR/QuickReply/Shared/MFNotificationIdentityChallenge.m" \
    "$MF_PROJECT_DIR/QuickReply/Shared/MFNotificationIdentityMaterial.m" \
    "$MF_PROJECT_DIR/QuickReply/Shared/MFNotificationIdentityEnvelope.m" \
    "$MF_PROJECT_DIR/QuickReply/Shared/MFDouyinSessionIdentity.m" \
    "$MF_TEST_DIR/MFNotificationConversationLookupTests.m" \
    -o "$MF_TEST_BINARY"

"$MF_TEST_BINARY"
