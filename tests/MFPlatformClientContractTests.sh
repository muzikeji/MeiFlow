#!/bin/sh
# The client's wire contract on the real client transport unit; the harness
# fakes only the CFMessagePort to SpringBoard (tests/fixtures/MFPlatformTransportHarness.h).
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-client-contract.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation \
 -I "$MF_ROOT" -I "$MF_ROOT/tests/fixtures" \
 -sectcreate __TEXT __info_plist "$MF_ROOT/tests/fixtures/MFPlatformTransportHost.plist" \
 "$MF_ROOT/tests/MFPlatformClientContractTests.m" \
 "$MF_ROOT/QuickReply/Shared/MFQuickReplyPlatform.m" \
 "$MF_ROOT/QuickReply/Shared/MFQuickReplyLiveDisplayState.m" \
 "$MF_ROOT/QuickReply/Shared/MFQQBlacklistLivePreview.m" -o "$MF_TMP/QQ"
if [ "$#" -eq 0 ]; then set -- hello-schema port authenticated-tuple identity-gate publish publish-session-invalid publish-exhausted publish-rejected lookup-not-found lookup-not-ready lookup-unknown-reason lookup-matched lookup-matched-bad-record lookup-ambiguous process-gate; fi
for MF_CASE in "$@"; do
    if [ "$MF_CASE" = process-gate ]; then
        # The same binary under a name that is not the platform's process.
        cp "$MF_TMP/QQ" "$MF_TMP/NotQQ"; "$MF_TMP/NotQQ" process-gate
    else
        "$MF_TMP/QQ" "$MF_CASE"
    fi
done
