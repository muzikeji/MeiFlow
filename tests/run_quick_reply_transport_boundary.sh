#!/bin/sh
set -eu
MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_OUTPUT=$(mktemp /private/tmp/mf-transport-boundary.XXXXXX)
trap 'rm -f "$MF_OUTPUT"' EXIT HUP INT TERM
cc -fobjc-arc -Wall -Wextra -Werror -framework Foundation \
    "$MF_PROJECT_DIR/QuickReply/MFQuickReplyTransport.m" \
    "$MF_PROJECT_DIR/QuickReply/MFQuickReplyLiveDisplayState.m" \
    "$MF_PROJECT_DIR/QuickReply/MFQQBlacklistLivePreview.m" \
    "$MF_PROJECT_DIR/QuickReply/MFPlatformQuickReplyTransport.m" \
    "$MF_PROJECT_DIR/QuickReply/MFQuickReplyDockPreferences.m" \
    "$MF_PROJECT_DIR/QuickReply/MFQuickReplySpringBoardStore.m" \
    "$MF_TEST_DIR/MFQuickReplyTransportBoundaryTests.m" -o "$MF_OUTPUT"
"$MF_OUTPUT"
