#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_MAKEFILE="$MF_PROJECT_DIR/Makefile"
MF_PROBE="$MF_PROJECT_DIR/QuickReply/WeChat/MFWeChatQuickReplyEntry.m"
MF_INVENTORY="$MF_PROJECT_DIR/QuickReply/WeChat/MFWeChatSessionInventory.m"
MF_PRODUCER="$MF_PROJECT_DIR/QuickReply/WeChat/MFWeChatLiveDisplayProducer.m"
MF_AVATAR="$MF_PROJECT_DIR/QuickReply/WeChat/MFWeChatAvatarProvider.m"
MF_NICKNAME="$MF_PROJECT_DIR/QuickReply/WeChat/MFWeChatNicknameProvider.m"
MF_INVENTORY_HEADER="$MF_PROJECT_DIR/QuickReply/WeChat/MFWeChatSessionInventory.h"
MF_UNREAD="$MF_PROJECT_DIR/QuickReply/WeChat/MFWeChatUnreadEvents.m"
MF_COORDINATOR="$MF_PROJECT_DIR/QuickReply/SpringBoard/MFQuickSessionDockCoordinator.m"
MF_PROFILE="$MF_PROJECT_DIR/layout/Library/libSandy/MeiFlowQuickReplyWeChatV2.plist"
MF_RUN_REGION=$(mktemp /private/tmp/mf-wechat-inventory-run.XXXXXX)
MF_START_REGION=$(mktemp /private/tmp/mf-wechat-probe-start.XXXXXX)
trap 'rm -f "$MF_RUN_REGION" "$MF_START_REGION"' EXIT HUP INT TERM

fail() {
    echo "MFWeChat live display 234 source test failed: $1" >&2
    exit 1
}

require() {
    grep -Fq "$2" "$1" || fail "$3"
}

for file in \
    QuickReply/WeChat/MFWeChatStableSessionPseudonym.m \
    QuickReply/WeChat/MFWeChatDisplayCapabilityRegistry.m \
    QuickReply/WeChat/MFWeChatLiveDisplayItemBuilder.m \
    QuickReply/WeChat/MFWeChatLiveDisplayProducer.m; do
    require "$MF_MAKEFILE" "$file" "main target omits $file"
done
require "$MF_PROFILE" 'com.tencent.xin' \
    'WeChat v2 profile omits the exact App'
require "$MF_PROFILE" 'com.xcode.meiflow.quickreply.wechat.v2.ipc' \
    'WeChat v2 profile omits the isolated port'

sed -n '/^- (void)start {/,/^}/p' "$MF_PROBE" > "$MF_START_REGION"
require "$MF_START_REGION" '[[MFWeChatLiveDisplayProducer sharedProducer] start]' \
    'WeChat probe does not start the new authoritative producer'
if grep -Fq 'startWeChatClientWithProcessGeneration' "$MF_START_REGION"; then
    fail 'WeChat probe still starts the old Store-backed client'
fi

sed -n '/^- (void)runInventoryAttempt:/,/^- (void)scheduleInventoryAttempt:/p' \
    "$MF_INVENTORY" > "$MF_RUN_REGION"
require "$MF_RUN_REGION" 'MFWeChatDisplayCapabilityRegistry' \
    'WeChat inventory does not consume the versionless registry'
require "$MF_RUN_REGION" 'publishInventoryCandidates:rebindCandidates' \
    'WeChat inventory does not hand off to the new live producer'
if grep -Fq 'MFInventoryMethodContract(' "$MF_RUN_REGION"; then
    fail 'WeChat production inventory still admits by fixed offset'
fi

require "$MF_INVENTORY_HEADER" 'requestRefreshForReason:' \
    'WeChat inventory does not expose an event-driven refresh entrypoint'
require "$MF_INVENTORY" 'UIApplicationDidBecomeActiveNotification' \
    'WeChat foreground does not refresh current inventory'
require "$MF_UNREAD" 'requestRefreshForSessionEvent:source' \
    'WeChat new-message events do not refresh current order'
unread_contract=$(sed -n '/^static BOOL MFUnreadMethodContract(/,/^}/p' \
    "$MF_UNREAD")
printf '%s\n' "$unread_contract" | grep -Fq 'offset == expectedOffset' && \
    fail 'WeChat unread production hook still admits by fixed offset'
if grep -Fq 'rebindEnumeratedConversationCandidates:' "$MF_RUN_REGION"; then
    fail 'WeChat production inventory still publishes through the old Store path'
fi

require "$MF_PRODUCER" 'publishLiveDisplayItems:' \
    'WeChat producer does not publish through common live-display v2'
require "$MF_PRODUCER" 'publishPending' \
    'WeChat producer does not retain an in-flight latest-wins marker'
require "$MF_PRODUCER" 'pendingInventoryCandidates' \
    'WeChat producer does not retain the newest in-flight inventory input'
require "$MF_PRODUCER" 'drainPendingInventory' \
    'WeChat producer does not drain the newest state after completion'
require "$MF_PRODUCER" 'BOOL ownsFlight = strongSelf.revision == revision;' \
    'a stale completion can still clear a newer in-flight publication'
MF_PUBLISH_ENTRY=$(sed -n \
    '/^- (BOOL)publishInventoryCandidates:/,/CFAbsoluteTime processingStartedAt/p' \
    "$MF_PRODUCER")
if printf '%s\n' "$MF_PUBLISH_ENTRY" |
        grep -Fq '!self.started || self.publishInFlight ||'; then
    fail 'WeChat producer still drops every inventory update received in flight'
fi
require "$MF_PRODUCER" 'avatarForConversationObject:contact' \
    'WeChat producer does not use its process-local avatar cache'
require "$MF_PRODUCER" 'admittedImplementation:avatarImplementation' \
    'WeChat cached avatar path does not receive the admitted native IMP'
require "$MF_PRODUCER" 'MFWeChatCopyConversationNicknameUsingImplementation' \
    'WeChat producer does not use the admitted native nickname IMP'
require "$MF_AVATAR" 'MFWeChatCopyConversationAvatarUsingImplementation' \
    'avatar provider lacks a versionless admitted-IMP entrypoint'
require "$MF_AVATAR" 'MFWeChatCopyConversationAvatarUsingCache' \
    'avatar provider lacks the conservative cache wrapper'
require "$MF_NICKNAME" 'MFWeChatCopyConversationNicknameUsingImplementation' \
    'nickname provider lacks a versionless admitted-IMP entrypoint'
if grep -Fq 'MFQuickReplyTransport' "$MF_COORDINATOR"; then
    fail 'Dock must not reference the retired WeChat transport'
fi
if sed -n '/NSDictionary<NSString \*, id> \*snapshot =/,/if (snapshot != nil)/p' \
        "$MF_COORDINATOR" | grep -Fq \
            'MFQuickReplyTransport latestSpringBoardSnapshotDictionary'; then
    fail 'WeChat coordinator still bootstraps from the retired Store snapshot'
fi

echo 'MFWeChat live display 234 source tests passed'
