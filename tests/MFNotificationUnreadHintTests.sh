#!/bin/sh
# 2026-11-27: an unread mark made from a notification waits for the App to
# confirm it and is withdrawn otherwise. Real server units, a short lifetime.
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp /private/tmp/mf-notification-unread-hint.XXXXXX)
trap 'rm -f "$MF_TMP"' EXIT HUP INT TERM
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation -DMF_NOTIFICATION_UNREAD_HINT_SECONDS=0.6 \
 -I "$MF_ROOT/QuickReply/Shared" -I "$MF_ROOT/QuickReply/SpringBoard" -I "$MF_ROOT/QuickReply/WeChat" -I "$MF_ROOT/QuickReply/App" -I "$MF_ROOT/QuickReply/Extension" "$MF_ROOT/tests/MFNotificationUnreadHintTests.m" \
 "$MF_ROOT/QuickReply/Shared/MFQuickReplyPlatform.m" \
 "$MF_ROOT/QuickReply/Shared/MFQuickReplyLiveDisplayState.m" "$MF_ROOT/QuickReply/Shared/MFQQBlacklistLivePreview.m" \
 "$MF_ROOT/QuickReply/Shared/MFPlatformQuickReplyTransport.m" "$MF_ROOT/QuickReply/Shared/MFPlatformQuickReplyTransportClient.m" -o "$MF_TMP"
if [ "$#" -eq 0 ]; then
    set -- unconfirmed-expires qq-unconfirmed-expires douyin-unconfirmed-expires confirmed-by-inventory confirmed-by-app-delta \
        app-read-delta renewed-by-next-bulletin inventory-without-it-waits selection-does-not-confirm activation-clears \
        douyin-expiry-restores-app-read open-conversation-not-marked new-process-drops-marks
fi
for MF_CASE in "$@"; do "$MF_TMP" "$MF_CASE"; done
