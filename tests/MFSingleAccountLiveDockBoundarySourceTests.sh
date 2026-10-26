#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_RUNTIME="$MF_PROJECT_DIR/QuickReply/App/MFPlatformQuickReplyRuntime.m"
# Audit D6: the runtime's state is declared in its private header.
MF_RUNTIME_PRIVATE="$MF_PROJECT_DIR/QuickReply/App/MFPlatformQuickReplyRuntime+Private.h"
# Audit D6, second step: the QQ state is declared in the QQ adapter's private header.
MF_QQ_PRIVATE="$MF_PROJECT_DIR/QuickReply/App/MFQQQuickReplyAdapter+Private.h"
MF_HOOK="$MF_PROJECT_DIR/QuickReply/App/MFPlatformQuickReplyHookCoordinator.m"
MF_INVENTORY="$MF_PROJECT_DIR/QuickReply/App/MFQQQuickReplyAdapter+Inventory.inc"
MF_TRANSPORT="$MF_PROJECT_DIR/QuickReply/Shared/MFPlatformQuickReplyTransport.m"
MF_COORDINATOR="$MF_PROJECT_DIR/QuickReply/SpringBoard/MFQuickSessionDockCoordinator.m"
MF_UNREAD="$MF_PROJECT_DIR/QuickReply/App/MFQuickReplyUnreadPipeline.inc"
MF_LIVE_SLICE=$(mktemp /private/tmp/mf-qq-live-slice.XXXXXX)
trap 'rm -f "$MF_LIVE_SLICE"' EXIT HUP INT TERM

fail() {
    echo "MFSingleAccountLiveDock192 boundary source test failed: $1" >&2
    exit 1
}

require() {
    grep -Fq "$2" "$1" || fail "$3"
}

reject() {
    if grep -Fq "$2" "$1"; then fail "$3"; fi
}

reject "$MF_RUNTIME" '#import "MFQQAccountScopeMetadataProbe.h"' \
    'QQ account metadata probe remains imported by production'
reject "$MF_RUNTIME" '#import "MFDouyinAccountScopeMetadataProbe.h"' \
    'Douyin account metadata probe remains imported by production'
reject "$MF_RUNTIME" '[[MFQQAccountScopeMetadataProbe sharedProbe] start]' \
    'QQ account metadata scan still starts'
reject "$MF_RUNTIME" '[[MFDouyinAccountScopeMetadataProbe sharedProbe] start]' \
    'Douyin account metadata scan still starts'

require "$MF_TRANSPORT" 'MFPlatformQuickReplyLiveDisplayMessageID = 105' \
    'live display transport message is missing'
require "$MF_TRANSPORT" '@"publish-live-display-v2"' \
    'live display operation is missing'
require "$MF_COORDINATOR" 'MFQuickReplyLiveDisplayChannelIdentifier' \
    'Dock does not recognize the live channel'
require "$MF_COORDINATOR" 'preferenceActionsAvailable:preferenceActionsAvailable' \
    'live preference actions do not use the authoritative v2 gate'
require "$MF_COORDINATOR" 'self.pseudonymPreferencesReady' \
    'live preference actions lack the key-bound preference gate'

sed -n '/^- (BOOL)refreshQQLiveDisplayInventoryFromController:/,/^- (void)refreshQQInventoryFromController:/p' \
    "$MF_INVENTORY" > "$MF_LIVE_SLICE"
require "$MF_LIVE_SLICE" 'MFQQDisplayCapabilitySessionRawData' \
    'QQ live inventory does not read the native session array'
require "$MF_LIVE_SLICE" 'MFQQLiveDisplayNativeKey' \
    'QQ live inventory lacks a typed App-local key'
require "$MF_LIVE_SLICE" 'activationRequired=0' \
    'QQ display is still coupled to activation'
require "$MF_LIVE_SLICE" \
    'MFQQDisplayCapabilityRegistry *capabilities = self.qqDisplayCapabilities;' \
    'QQ live inventory re-resolves an already frozen registry'
require "$MF_QQ_PRIVATE" 'qqLiveRefreshBatchSequence' \
    'QQ live refresh lacks a batch identity'
require "$MF_QQ_PRIVATE" 'qqLiveRefreshDirtySequence' \
    'QQ live refresh lacks a trailing dirty sequence'
require "$MF_RUNTIME" 'MFObservedQQLiveRefreshMaximumLatency' \
    'QQ continuous avatar events lack a maximum-latency debounce bound'
if grep -Eq 'NSLog\(.*qq-avatar.*hook|NSLog\(.*qq-avatar-native' "$MF_HOOK"; then
    fail 'QQ native avatar hook logging must stay observer-only and bounded'
fi
for forbidden in sessionIndexMap qqIndexPathForContact \
                 collectionView:didSelectItemAtIndexPath: dataTaskWithURL \
                 MFObservedMethodContract CFBundleShortVersionString \
                 CFBundleVersion; do
    if grep -Fq "$forbidden" "$MF_LIVE_SLICE"; then
        fail "QQ live inventory contains forbidden dependency: $forbidden"
    fi
done

# Current boundaries above remain regression guards. The candidate-192
# protected-path diff belongs to historical release evidence, not every build.

echo 'MFSingleAccountLiveDock192 boundary source tests passed'
