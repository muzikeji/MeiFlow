#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_RUNTIME="$MF_PROJECT_DIR/QuickReply/MFPlatformQuickReplyRuntime.m"
MF_INVENTORY="$MF_PROJECT_DIR/QuickReply/MFQQQuickReplyAdapter+Inventory.inc"
MF_TRANSPORT="$MF_PROJECT_DIR/QuickReply/MFPlatformQuickReplyTransport.m"
MF_COORDINATOR="$MF_PROJECT_DIR/QuickReply/MFQuickSessionDockCoordinator.m"
MF_UNREAD="$MF_PROJECT_DIR/QuickReply/MFQuickReplyUnreadPipeline.inc"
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
require "$MF_RUNTIME" 'qqLiveRefreshBatchSequence' \
    'QQ live refresh lacks a batch identity'
require "$MF_RUNTIME" 'qqLiveRefreshDirtySequence' \
    'QQ live refresh lacks a trailing dirty sequence'
require "$MF_RUNTIME" 'MFObservedQQLiveRefreshMaximumLatency' \
    'QQ continuous avatar events lack a maximum-latency debounce bound'
require "$MF_RUNTIME" 'MFObservedQQLiveHookLogLimit' \
    'QQ native avatar hook logging remains unbounded'
for forbidden in sessionIndexMap qqIndexPathForContact \
                 collectionView:didSelectItemAtIndexPath: dataTaskWithURL \
                 MFObservedMethodContract CFBundleShortVersionString \
                 CFBundleVersion; do
    if grep -Fq "$forbidden" "$MF_LIVE_SLICE"; then
        fail "QQ live inventory contains forbidden dependency: $forbidden"
    fi
done

for protected in QuickReply/MFDouyinQuickReplyAdapter.inc \
                 QuickReply/MFDouyinQuickReplyAdapter+Selection.inc \
                 SmallWindow Tweak.xm MFVersion.h; do
    git -C "$MF_PROJECT_DIR" diff --quiet \
        554ad3f8ddea8e1d0c885bffb4371d231bb5f0f4 -- "$protected" ||
        fail "candidate 192 changed protected path: $protected"
done

echo 'MFSingleAccountLiveDock192 boundary source tests passed'
