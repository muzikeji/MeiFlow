#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp /private/tmp/mf-live-unread-authority.XXXXXX)
trap 'rm -f "$MF_TMP"' EXIT HUP INT TERM
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation \
 -I "$MF_ROOT/QuickReply/Shared" -I "$MF_ROOT/QuickReply/SpringBoard" -I "$MF_ROOT/QuickReply/WeChat" -I "$MF_ROOT/QuickReply/App" -I "$MF_ROOT/QuickReply/Extension" "$MF_ROOT/tests/MFLiveUnreadAuthorityTests.m" \
 "$MF_ROOT/QuickReply/Shared/MFQuickReplyPlatform.m" \
 "$MF_ROOT/QuickReply/Shared/MFQuickReplyLiveDisplayState.m" "$MF_ROOT/QuickReply/Shared/MFQQBlacklistLivePreview.m" \
 "$MF_ROOT/QuickReply/Shared/MFPlatformQuickReplyTransport.m" "$MF_ROOT/QuickReply/Shared/MFPlatformQuickReplyTransportClient.m" -o "$MF_TMP"
if [ "$#" -eq 0 ]; then set -- replay selection-same selection-change fresh-full activation-ack ack-new-unread ack-new-unread-refetch new-native-unread ack-new-full ack-other-notification ack-new-request read-override-replay wechat-ack-new-unread wechat-ack-new-full wechat-new-native-unread; fi
for MF_CASE in "$@"; do "$MF_TMP" "$MF_CASE"; done
