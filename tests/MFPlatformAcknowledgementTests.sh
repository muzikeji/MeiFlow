#!/bin/sh
# Acknowledgement recovery on the real client transport unit; the harness
# fakes only the CFMessagePort to SpringBoard (tests/fixtures/MFPlatformTransportHarness.h).
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-ack-recovery.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation \
 -I "$MF_ROOT" -I "$MF_ROOT/tests/fixtures" \
 -sectcreate __TEXT __info_plist "$MF_ROOT/tests/fixtures/MFPlatformTransportHost.plist" \
 "$MF_ROOT/tests/MFPlatformAcknowledgementTests.m" \
 "$MF_ROOT/QuickReply/Shared/MFQuickReplyPlatform.m" \
 "$MF_ROOT/QuickReply/Shared/MFQuickReplyLiveDisplayState.m" \
 "$MF_ROOT/QuickReply/Shared/MFQQBlacklistLivePreview.m" -o "$MF_TMP/QQ"
if [ "$#" -eq 0 ]; then set -- activation-loss lookup-loss lookup-reply-loss lookup-permanent-failure negative-loss activation-replay permanent-failure explicit-rejection expired; fi
for MF_CASE in "$@"; do "$MF_TMP/QQ" "$MF_CASE"; done
