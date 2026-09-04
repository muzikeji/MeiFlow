#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_RUNTIME="$MF_PROJECT_DIR/QuickReply/MFPlatformQuickReplyRuntime.m"
MF_INVENTORY="$MF_PROJECT_DIR/QuickReply/MFQQQuickReplyAdapter+Inventory.inc"
MF_SLICE=$(mktemp /private/tmp/mf-qq-controlled-route-197.XXXXXX)
trap 'rm -f "$MF_SLICE"' EXIT HUP INT TERM

fail() {
    echo "MFQQHighLevelRouteControlledProbe197 source test failed: $1" >&2
    exit 1
}

for required in \
    MFObservedQQControlledRouteProbeNotification \
    runQQHighLevelC2CControlledProbe \
    observeQQHighLevelC2CControlledProbeControllerDidAppear \
    'jumpToNTC2CAIOViewControllerWithUin:nick:' \
    'WECommonService' \
    'sharedInstance' \
    'qqControlledRouteProbeConsumed' \
    'qqControlledRouteProbeInFlight' \
    'systemActionExecuted=1' \
    'settled=1'; do
    grep -Fq "$required" "$MF_RUNTIME" ||
        fail "controlled route contract is missing: $required"
done

grep -Fq 'session.qqAvatarPeerUIN =' "$MF_INVENTORY" ||
    fail 'live C2C session does not retain its App-local peerUin route input'
grep -Fq 'session.qqAvatarChatType = key.chatType;' "$MF_INVENTORY" ||
    fail 'live session does not retain its observed chatType'

sed -n '/^- (void)runQQHighLevelC2CControlledProbe {/,/^- (void)observeQQHighLevelC2CControlledProbeControllerDidAppear:/p' \
    "$MF_RUNTIME" > "$MF_SLICE"
for forbidden in qqListContextFromController qqIndexPathForContact \
                 collectionView:didSelectItemAtIndexPath: \
                 popToRootViewController root-reset \
                 MFObservedOriginalQQCollectionSelect retry; do
    if grep -Fq "$forbidden" "$MF_SLICE"; then
        fail "controlled route contains forbidden fallback: $forbidden"
    fi
done

grep -Fq 'dispatch_after' "$MF_SLICE" ||
    fail 'controlled route lacks its one-shot settled timeout'
grep -Fq '4.0 * NSEC_PER_SEC' "$MF_SLICE" ||
    fail 'controlled route timeout is not exactly four seconds'

echo 'MFQQHighLevelRouteControlledProbe197 source tests passed'
