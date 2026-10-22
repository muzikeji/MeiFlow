#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_SHARED="$MF_PROJECT_DIR/QuickReply/Shared/MFQQBlacklistLivePreview.m"
MF_CLIENT="$MF_PROJECT_DIR/prefs/MFQQBlacklistLivePreviewClient.m"
MF_OUTPUT=$(mktemp /private/tmp/mf-qq-blacklist-live-preview-client.XXXXXX)
trap 'rm -f "$MF_OUTPUT"' EXIT HUP INT TERM

if [ -f "$MF_CLIENT" ]; then
    xcrun --sdk macosx clang -fobjc-arc -fblocks -Wall -Wextra -Werror \
        -framework Foundation \
        "$MF_SHARED" "$MF_CLIENT" \
        "$MF_PROJECT_DIR/QuickReply/Shared/MFQuickReplyPlatform.m" \
        "$MF_TEST_DIR/MFQQBlacklistLivePreviewClientTests.m" \
        -o "$MF_OUTPUT"
else
    xcrun --sdk macosx clang -fobjc-arc -fblocks -Wall -Wextra -Werror \
        -framework Foundation \
        "$MF_SHARED" \
        "$MF_PROJECT_DIR/QuickReply/Shared/MFQuickReplyPlatform.m" \
        "$MF_TEST_DIR/MFQQBlacklistLivePreviewClientTests.m" \
        -o "$MF_OUTPUT"
fi
"$MF_OUTPUT" "$MF_PROJECT_DIR"
