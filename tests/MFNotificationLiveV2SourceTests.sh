#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_MAKEFILE="$MF_PROJECT_DIR/Makefile"
MF_NOTIFICATION="$MF_PROJECT_DIR/Notification/MFNotificationSmallWindowController.m"
MF_NOTIFICATION_LOOKUP="$MF_PROJECT_DIR/Notification/MFNotificationConversationLookup.m"
MF_TRANSPORT="$MF_PROJECT_DIR/QuickReply/Shared/MFPlatformQuickReplyTransport.m"
MF_TRANSPORT_HEADER="$MF_PROJECT_DIR/QuickReply/Shared/MFPlatformQuickReplyTransport.h"
MF_RUNTIME="$MF_PROJECT_DIR/QuickReply/App/MFPlatformQuickReplyRuntime.m"
# Audit D6: the runtime's state is declared in its private header.
MF_RUNTIME_PRIVATE="$MF_PROJECT_DIR/QuickReply/App/MFPlatformQuickReplyRuntime+Private.h"
MF_QQ_INVENTORY="$MF_PROJECT_DIR/QuickReply/App/MFQQQuickReplyAdapter+Inventory.inc"
MF_WECHAT="$MF_PROJECT_DIR/QuickReply/WeChat/MFWeChatLiveDisplayProducer.m"
MF_DOUYIN="$MF_PROJECT_DIR/QuickReply/App/MFDouyinQuickReplyAdapter.inc"
MF_SERVICE=$(mktemp /private/tmp/mf-notification-live-v2-service.XXXXXX)
trap 'rm -f "$MF_SERVICE"' EXIT HUP INT TERM
# Audit D14: the service text the pins read is the admission controller (the
# Router slice), the service, and the internal header both share.
sh "$MF_TEST_DIR/materialize_service_text.sh" > "$MF_SERVICE"

fail() {
    echo "MFNotificationLiveV2SourceTests failed: $1" >&2
    exit 1
}

require() {
    grep -Fq "$2" "$1" || fail "$3"
}

reject() {
    if grep -Fq "$2" "$1"; then
        fail "$3"
    fi
}

require "$MF_MAKEFILE" 'QuickReply/Shared/MFNotificationIdentityChallenge.m' \
    'notification token implementation is omitted from the production target'
require "$MF_NOTIFICATION_LOOKUP" 'MFNotificationIdentityChallengeDiagnostic(' \
    'notification object graphs are not converted to bounded one-time tokens'
require "$MF_NOTIFICATION_LOOKUP" 'registerNotificationIdentityChallengeForBundleIdentifier:' \
    'QQ/WeChat notification admission does not register a short-lived challenge'
require "$MF_SERVICE" 'enqueueNotificationActivationForBundleIdentifier:' \
    'post-surface routing does not resolve the current generation challenge'
require "$MF_TRANSPORT_HEADER" 'clientRecordID' \
    'current-generation notification resolution has no client record contract'
require "$MF_TRANSPORT" '@"notification-lookup"' \
    'transport has no authenticated notification lookup command phase'
require "$MF_TRANSPORT" 'currentOpaqueHandleForClientRecordID:' \
    'lookup response is not rebound through the current live-state mapping'
require "$MF_RUNTIME_PRIVATE" 'notificationIdentityCandidates' \
    'QQ does not expose current process-local identity candidates to its resolver'
require "$MF_QQ_INVENTORY" '@"identityCandidates"' \
    'QQ current resolver does not build value-only identity candidate records'
require "$MF_WECHAT" 'identityCandidates' \
    'WeChat does not expose current process-local identity candidates to its resolver'

# WeChat / QQ notification lookups never read the legacy Store (only Douyin's
# handle lookup goes through the transport, which owns that Store).
for file in "$MF_NOTIFICATION" "$MF_NOTIFICATION_LOOKUP"; do
    if grep -Fq 'MFQuickReplySpringBoardStore' "$file" ||
       grep -Fq 'storeForPlatformBundleIdentifier' "$file"; then
        fail 'notification admission still reads the legacy Store'
    fi
done

reject "$MF_SERVICE" '[MFQuickReplyTransport latestSpringBoardSnapshotDictionary]' \
    'SmallWindow still reads the retired WeChat snapshot'
reject "$MF_SERVICE" '[MFQuickReplyTransport enqueueActivationForOpaqueSessionHandle:' \
    'post-surface WeChat activation still uses the retired transport'

reject "$MF_NOTIFICATION_LOOKUP" 'opaqueHandleForNotificationThreadIdentifier:' \
    'Douyin notifications must not be matched against SpringBoard-held identities (425)'
require "$MF_NOTIFICATION_LOOKUP" 'MFDouyinNotificationThreadCandidates(threadIdentifier)' \
    'Douyin notifications must become one-time challenge tokens'
reject "$MF_DOUYIN" 'NSSelectorFromString(@"create")' \
    'Douyin factory lifecycle was guessed from selector existence'

echo 'MFNotificationLiveV2SourceTests passed'
