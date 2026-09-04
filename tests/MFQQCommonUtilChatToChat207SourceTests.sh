#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_RUNTIME="$MF_PROJECT_DIR/QuickReply/MFPlatformQuickReplyRuntime.m"
MF_ROUTE_HEADER="$MF_PROJECT_DIR/QuickReply/MFQQRemoteNotificationRoutePassiveProbe.h"
MF_ROUTE_SOURCE="$MF_PROJECT_DIR/QuickReply/MFQQRemoteNotificationRoutePassiveProbe.m"
MF_ROUTE_SLICE=$(mktemp /private/tmp/mf-qq-commonutil-chat-to-chat-207.XXXXXX)
MF_HOOK_SLICE=$(mktemp /private/tmp/mf-qq-commonutil-chat-to-chat-hook-207.XXXXXX)
trap 'rm -f "$MF_ROUTE_SLICE" "$MF_HOOK_SLICE"' EXIT HUP INT TERM

fail() {
    echo "MFQQCommonUtilChatToChat207 source test failed: $1" >&2
    exit 1
}

for required in \
    'com.xcode.meiflow.qq.commonutil.c2c.chat-to-chat.probe.207' \
    qqControlledRouteProbeTargetIdentity \
    runQQHighLevelC2CControlledProbe \
    observeQQHighLevelC2CControlledProbeControllerDidAppear; do
    grep -Fq "$required" "$MF_RUNTIME" ||
        fail "207 lifecycle contract is missing: $required"
done

grep -Fq 'isBasicRouteInstalled' "$MF_ROUTE_HEADER" ||
    fail 'CommonUtil basic-hook admission is missing from the header'
grep -Fq 'isBasicRouteInstalled' "$MF_ROUTE_SOURCE" ||
    fail 'CommonUtil basic-hook admission is missing from the implementation'

sed -n \
    '/^- (void)runQQHighLevelC2CControlledProbe {/,/^+ (instancetype)sharedRuntime {/p' \
    "$MF_RUNTIME" > "$MF_ROUTE_SLICE"
sed -n \
    '/^static void MFObservedViewDidAppearHook(/,/^static void MFObservedQQCollectionSelectHook(/p' \
    "$MF_RUNTIME" > "$MF_HOOK_SLICE"

for required in \
    RemoteNotificationCommonUtil \
    'jumpToAIOVC:originType:' \
    'v32@0:8@16Q24' \
    currentController \
    currentChatVisible \
    currentIdentity \
    'self.selectedIdentity' \
    'session.identity' \
    'targetDifferent=1' \
    'source=chat-to-chat' \
    'target.qqAvatarPeerUIN' \
    'originType=0' \
    'bodyProvided=0' \
    'userInfoProvided=0' \
    'listSelectionInvoked=0' \
    'rootResetInvoked=0' \
    'MFObservedQQIdentityFromController(controller)' \
    targetMatches; do
    grep -Fq "$required" "$MF_ROUTE_SLICE" ||
        fail "207 chat-to-chat route contract is missing: $required"
done

for forbidden in \
    'BOOL listVisible' \
    'listVisible=1' \
    qqListContextFromController \
    qqIndexPathForContact \
    collectionView:didSelectItemAtIndexPath: \
    popToRootViewController \
    MFObservedOriginalQQCollectionSelect \
    nativeAnchor \
    bodyContent \
    userInfoContent \
    implementationOffset \
    retry; do
    if grep -Fq "$forbidden" "$MF_ROUTE_SLICE"; then
        fail "207 contains forbidden list/fallback behavior: $forbidden"
    fi
done

MF_ROUTE_CALL_COUNT=$(grep -Fc \
    'routeClass, routeSelector, peerUIN, 0);' "$MF_ROUTE_SLICE" || true)
[ "$MF_ROUTE_CALL_COUNT" -eq 1 ] ||
    fail "207 CommonUtil route must execute exactly once (actual=$MF_ROUTE_CALL_COUNT)"

MF_OBSERVER_FORWARD_COUNT=$(grep -Fc \
    '[runtime observeQQHighLevelC2CControlledProbeControllerDidAppear:controller];' \
    "$MF_HOOK_SLICE" || true)
[ "$MF_OBSERVER_FORWARD_COUNT" -eq 1 ] ||
    fail "shared viewDidAppear hook must forward exactly once to the 207 settled observer (actual=$MF_OBSERVER_FORWARD_COUNT)"

grep -Fq '4.0 * NSEC_PER_SEC' "$MF_ROUTE_SLICE" ||
    fail '207 controlled route timeout is not exactly four seconds'
grep -Fq 'self.qqControlledRouteProbeTargetIdentity = nil;' \
    "$MF_ROUTE_SLICE" ||
    fail '207 does not clear the pending target identity'
grep -Fq 'targetMatches=1' "$MF_ROUTE_SLICE" ||
    fail '207 settled log does not require the requested target'

if grep -Fq 'com.xcode.meiflow.qq.commonutil.c2c.probe.206' "$MF_RUNTIME"; then
    fail 'consumed 206 notification remains registered in 207'
fi

echo 'MFQQCommonUtilChatToChat207 source tests passed'
