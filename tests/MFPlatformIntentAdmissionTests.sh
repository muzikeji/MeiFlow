#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp /private/tmp/mf-intent-admission.XXXXXX)
trap 'rm -f "$MF_TMP"' EXIT HUP INT TERM
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation \
 -I "$MF_ROOT/QuickReply/Shared" -I "$MF_ROOT/QuickReply/SpringBoard" -I "$MF_ROOT/QuickReply/WeChat" -I "$MF_ROOT/QuickReply/App" -I "$MF_ROOT/QuickReply/Extension" "$MF_ROOT/tests/MFPlatformIntentAdmissionTests.m" \
 "$MF_ROOT/QuickReply/Shared/MFQuickReplyPlatform.m" \
 "$MF_ROOT/QuickReply/Shared/MFQuickReplyLiveDisplayState.m" "$MF_ROOT/QuickReply/Shared/MFQQBlacklistLivePreview.m" \
 "$MF_ROOT/QuickReply/Shared/MFPlatformQuickReplyTransport.m" "$MF_ROOT/QuickReply/Shared/MFPlatformQuickReplyTransportClient.m" -o "$MF_TMP"
if [ "$#" -eq 0 ]; then set -- stale-handle disabled-handle missing-challenge expiring-challenge unavailable valid-dock valid-notification; fi
for MF_CASE in "$@"; do "$MF_TMP" "$MF_CASE"; done
