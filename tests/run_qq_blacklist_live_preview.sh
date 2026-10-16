#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_SOURCE="$MF_PROJECT_DIR/QuickReply/MFQQBlacklistLivePreview.m"
MF_OUTPUT=$(mktemp /private/tmp/mf-qq-blacklist-live-preview.XXXXXX)
trap 'rm -f "$MF_OUTPUT"' EXIT HUP INT TERM

if [ -f "$MF_SOURCE" ]; then
    set -- "$MF_SOURCE" "$MF_PROJECT_DIR/QuickReply/MFQuickReplyPlatform.m"
else
    set --
fi

xcrun --sdk macosx clang -fobjc-arc -fblocks -Wall -Wextra -Werror \
    -framework Foundation \
    "$@" \
    "$MF_TEST_DIR/MFQQBlacklistLivePreviewTests.m" \
    -o "$MF_OUTPUT"
"$MF_OUTPUT"
