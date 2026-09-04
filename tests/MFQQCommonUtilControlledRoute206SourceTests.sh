#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_RUNTIME="$MF_PROJECT_DIR/QuickReply/MFPlatformQuickReplyRuntime.m"
MF_ROUTE_HEADER="$MF_PROJECT_DIR/QuickReply/MFQQRemoteNotificationRoutePassiveProbe.h"
MF_ROUTE_SOURCE="$MF_PROJECT_DIR/QuickReply/MFQQRemoteNotificationRoutePassiveProbe.m"
MF_INVENTORY="$MF_PROJECT_DIR/QuickReply/MFQQQuickReplyAdapter+Inventory.inc"
MF_SLICE=$(mktemp /private/tmp/mf-qq-commonutil-route-206.XXXXXX)
trap 'rm -f "$MF_SLICE"' EXIT HUP INT TERM

fail() {
    echo "MFQQCommonUtilControlledRoute206 source test failed: $1" >&2
    exit 1
}

for required in \
    MFObservedQQCommonUtilControlledRouteProbeNotification \
    MFObservedQQCommonUtilControlledRouteDarwinCallback \
    registerQQCommonUtilControlledRouteProbeListener \
    qqControlledRouteProbeListenerRegistered \
    'com.xcode.meiflow.qq.commonutil.c2c.probe.206' \
    CFNotificationCenterAddObserver \
    CFNotificationCenterGetDarwinNotifyCenter \
    CFNotificationSuspensionBehaviorDeliverImmediately \
    runQQHighLevelC2CControlledProbe \
    observeQQHighLevelC2CControlledProbeControllerDidAppear; do
    grep -Fq "$required" "$MF_RUNTIME" ||
        fail "206 trigger/lifecycle contract is missing: $required"
done

MF_CALLBACK_SIGNATURE=$(sed -n \
    '/^static void MFObservedQQCommonUtilControlledRouteDarwinCallback(/,/^) {/p' \
    "$MF_RUNTIME")
printf '%s\n' "$MF_CALLBACK_SIGNATURE" | \
    grep -Eq '^[[:space:]]*void \*observer,$' ||
    fail '206 Darwin callback observer does not match CFNotificationCallback ABI'

grep -Fq 'isBasicRouteInstalled' "$MF_ROUTE_HEADER" ||
    fail 'passive route probe does not expose basic-hook admission'
grep -Fq 'isBasicRouteInstalled' "$MF_ROUTE_SOURCE" ||
    fail 'passive route probe does not implement basic-hook admission'
grep -Fq 'session.qqAvatarPeerUIN =' "$MF_INVENTORY" ||
    fail 'live C2C session does not retain App-local peerUIN'
grep -Fq 'session.qqAvatarChatType = key.chatType;' "$MF_INVENTORY" ||
    fail 'live session does not retain observed chatType'

sed -n '/^- (void)runQQHighLevelC2CControlledProbe {/,/^- (void)observeQQHighLevelC2CControlledProbeControllerDidAppear:/p' \
    "$MF_RUNTIME" > "$MF_SLICE"

for required in \
    RemoteNotificationCommonUtil \
    'jumpToAIOVC:originType:' \
    'v32@0:8@16Q24' \
    object_getClass \
    class_getInstanceMethod \
    method_getTypeEncoding \
    method_getNumberOfArguments \
    method_getImplementation \
    MFObservedMethodOwner \
    isBasicRouteInstalled \
    target.qqAvatarPeerUIN \
    'originType=0' \
    'routeInputReady=1' \
    'routeOwner=RemoteNotificationCommonUtil' \
    'bodyProvided=0' \
    'userInfoProvided=0' \
    'systemActionExecuted=1' \
    'listSelectionInvoked=0' \
    'rootResetInvoked=0'; do
    grep -Fq "$required" "$MF_SLICE" ||
        fail "206 CommonUtil route contract is missing: $required"
done

for forbidden in \
    WECommonService \
    jumpToNTAIOViewControllerWithUid:uin:nick: \
    jumpToNTC2CAIOViewControllerWithUin:nick: \
    peerUid \
    peerName \
    nativeAnchor \
    bodyContent \
    MFABICapabilityResolve \
    implementationOffset \
    qqListContextFromController \
    qqIndexPathForContact \
    collectionView:didSelectItemAtIndexPath: \
    popToRootViewController \
    MFObservedOriginalQQCollectionSelect \
    retry; do
    if grep -Fq "$forbidden" "$MF_SLICE"; then
        fail "206 contains forbidden route/fallback behavior: $forbidden"
    fi
done

MF_ROUTE_CALL_COUNT=$(grep -Fc \
    'routeClass, routeSelector, peerUIN, 0);' "$MF_SLICE" || true)
[ "$MF_ROUTE_CALL_COUNT" -eq 1 ] ||
    fail "CommonUtil basic route must execute exactly once (actual=$MF_ROUTE_CALL_COUNT)"

grep -Fq 'dispatch_after' "$MF_SLICE" ||
    fail '206 controlled route lacks settled timeout'
grep -Fq '4.0 * NSEC_PER_SEC' "$MF_SLICE" ||
    fail '206 controlled route timeout is not exactly four seconds'
grep -Fq '@"C2CAIOChatViewController"' "$MF_RUNTIME" ||
    fail '206 settled observer does not recognize the real C2C class'
grep -Fq 'event=settled sequence=%llu settled=1' "$MF_RUNTIME" ||
    fail '206 settled observer does not emit successful settlement'

if grep -Fq 'com.xcode.meiflow.qq.highlevel.c2c.probe.198' "$MF_RUNTIME"; then
    fail 'failed 198 trigger remains registered in 206'
fi

echo 'MFQQCommonUtilControlledRoute206 source tests passed'
