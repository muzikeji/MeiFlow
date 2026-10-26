#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_INVENTORY="$MF_PROJECT_DIR/QuickReply/App/MFQQQuickReplyAdapter+Inventory.inc"
MF_RUNTIME="$MF_PROJECT_DIR/QuickReply/App/MFPlatformQuickReplyRuntime.m"

fail() {
    echo "MFQQ realtime nickname 232 source test failed: $1" >&2
    exit 1
}

require() {
    grep -Fq "$2" "$1" || fail "$3"
}

require "$MF_INVENTORY" \
    'MFQQDisplayCapabilityPeerName' \
    'QQ live inventory does not resolve the versionless peerName capability'
require "$MF_INVENTORY" \
    'session.nickname = MFQuickReplyNormalizedNickname(' \
    'QQ live session does not retain the bounded current nickname'
require "$MF_RUNTIME" \
    '@"nickname": session.nickname ?: @""' \
    'QQ live publication omits the current nickname'

echo 'MFQQ realtime nickname 232 source tests passed'
