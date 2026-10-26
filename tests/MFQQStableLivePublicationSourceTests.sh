#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_RUNTIME="$MF_PROJECT_DIR/QuickReply/App/MFPlatformQuickReplyRuntime.m"
# Audit D6: the runtime's state is declared in its private header.
MF_RUNTIME_PRIVATE="$MF_PROJECT_DIR/QuickReply/App/MFPlatformQuickReplyRuntime+Private.h"
# Audit D6, second step: the QQ state is declared in the QQ adapter's private header.
MF_QQ_PRIVATE="$MF_PROJECT_DIR/QuickReply/App/MFQQQuickReplyAdapter+Private.h"
MF_INVENTORY="$MF_PROJECT_DIR/QuickReply/App/MFQQQuickReplyAdapter+Inventory.inc"
MF_TRANSPORT="$MF_PROJECT_DIR/QuickReply/Shared/MFPlatformQuickReplyTransport.m"
MF_LIVE_STATE="$MF_PROJECT_DIR/QuickReply/Shared/MFQuickReplyLiveDisplayState.m"
MF_PUBLISH=$(mktemp /private/tmp/mf-qq-stable-publish.XXXXXX)
trap 'rm -f "$MF_PUBLISH"' EXIT HUP INT TERM

fail() {
    echo "MFQQStableLivePublication225 source test failed: $1" >&2
    exit 1
}

require() {
    grep -Fq "$2" "$1" || fail "$3"
}

require "$MF_RUNTIME" '#import "MFQQStableSessionPseudonym.h"' \
    'runtime does not import the QQ pseudonym boundary'
require "$MF_QQ_PRIVATE" 'MFQuickReplyPseudonymKeyMaterial *qqPseudonymKeyMaterial' \
    'runtime does not own current QQ key material'
require "$MF_RUNTIME" 'loadOrCreateNamedInCurrentContainer:@"qq" magic:@"MFQQKEY1"' \
    'QQ does not load its App-private persistent key (record name and magic unchanged since 225)'
require "$MF_RUNTIME_PRIVATE" '@property (nonatomic, copy, nullable) NSData *stableSessionPseudonym' \
    'session model lacks the stable/current identity split'
require "$MF_INVENTORY" 'MFQQStableSessionPseudonym(' \
    'inventory does not derive a stable pseudonym from its validated native key'
require "$MF_INVENTORY" 'session.stableSessionPseudonym = stablePseudonym;' \
    'derived pseudonym is not bound to the current session'

sed -n '/^- (void)publishQQLiveDisplaySessions {/,/^- (void)publishSessions {/p' \
    "$MF_RUNTIME" > "$MF_PUBLISH"
require "$MF_PUBLISH" '@"stableSessionPseudonym": session.stableSessionPseudonym' \
    'live item omits the stable pseudonym'
require "$MF_PUBLISH" 'NSString *pseudonymKeyID = [self.qqAdapter.qqPseudonymKeyMaterial.keyID copy];' \
    'live publication omits the current key ID'
require "$MF_PUBLISH" 'pseudonymKeyID:pseudonymKeyID' \
    'live publication does not submit the current key ID'
if grep -Eq '@"(peerUID|peerUIN|identity)"' "$MF_PUBLISH"; then
    fail 'raw session/display identity entered the QQ live wire item'
fi
require "$MF_TRANSPORT" '@"publish-live-display-v2"' \
    'transport did not advance to the exact v2 live operation'
if grep -Fq 'MFQuickReplySpringBoardStore' "$MF_LIVE_STATE"; then
    fail 'live state imported the legacy raw/snapshot Store'
fi

echo 'MFQQStableLivePublication225 source tests passed'
