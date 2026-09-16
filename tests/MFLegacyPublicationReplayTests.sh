#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp /private/tmp/mf-legacy-publication-replay.XXXXXX)
trap 'rm -f "$MF_TMP"' EXIT HUP INT TERM
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation \
 -I "$MF_ROOT/QuickReply" "$MF_ROOT/tests/MFLegacyPublicationReplayTests.m" \
 "$MF_ROOT/QuickReply/MFQuickReplyPlatform.m" "$MF_ROOT/QuickReply/MFQuickReplyTransport.m" \
 "$MF_ROOT/QuickReply/MFQuickReplyLiveDisplayState.m" "$MF_ROOT/QuickReply/MFQQBlacklistLivePreview.m" \
 "$MF_ROOT/QuickReply/MFPlatformQuickReplyTransport.m" "$MF_ROOT/QuickReply/MFQuickReplyDockPreferences.m" \
 "$MF_ROOT/QuickReply/MFQuickReplySpringBoardStore.m" -o "$MF_TMP"
if [ "$#" -eq 0 ]; then set -- notification-replay ack-replay divergent-replay stale-publication fresh-publication new-generation no-revision ack-new-notification ack-new-full membership-unissued membership-issued membership-returned membership-empty membership-retained membership-authoritative-empty; fi
for MF_CASE in "$@"; do "$MF_TMP" "$MF_CASE"; done
