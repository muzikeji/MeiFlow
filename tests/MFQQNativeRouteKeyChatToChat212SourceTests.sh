#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_RUNTIME="$MF_PROJECT_DIR/QuickReply/MFPlatformQuickReplyRuntime.m"
MF_HELPER=$(mktemp /private/tmp/mf-qq-controller-route-values-212.XXXXXX)
MF_ROUTE=$(mktemp /private/tmp/mf-qq-native-route-key-212.XXXXXX)
trap 'rm -f "$MF_HELPER" "$MF_ROUTE"' EXIT HUP INT TERM

fail() {
    echo "MFQQNativeRouteKeyChatToChat212 source test failed: $1" >&2
    exit 1
}

sed -n \
    '/^static BOOL MFObservedQQControllerRouteValues(/,/^static NSString \*MFObservedQQIdentityFromCurrentContact(/p' \
    "$MF_RUNTIME" > "$MF_HELPER"
sed -n \
    '/^- (void)runQQHighLevelC2CControlledProbe {/,/^+ (instancetype)sharedRuntime {/p' \
    "$MF_RUNTIME" > "$MF_ROUTE"

for required in \
    MFObservedQQControllerRouteValues \
    identityOut \
    peerUINOut \
    chatTypeOut \
    MFObservedCollectDynamicMethodEvidence \
    peerUIN \
    chatType \
    MFObservedQQIdentityFromController; do
    grep -Fq "$required" "$MF_HELPER" ||
        fail "212 controller route-value helper is missing: $required"
done

for required in \
    qqControlledRouteProbeTargetPeerUIN \
    qqControlledRouteProbeTargetChatType \
    currentPeerUIN \
    currentChatType \
    currentRouteKeyReady \
    'session.qqAvatarPeerUIN' \
    'session.qqAvatarChatType' \
    targetDifferent \
    settledPeerUIN \
    settledChatType \
    settledRouteKeyReady \
    'targetMatches=1' \
    'currentRouteKeyReady=1' \
    'settledRouteKeyReady=1' \
    'source=chat-to-chat' \
    'listSelectionInvoked=0' \
    'rootResetInvoked=0'; do
    grep -Fq "$required" "$MF_ROUTE" ||
        fail "212 native route-key contract is missing: $required"
done

for forbidden in \
    qqControlledRouteProbeTargetIdentity \
    targetIdentity \
    '[session.identity isEqualToString:currentIdentity]' \
    qqListContextFromController \
    qqIndexPathForContact \
    collectionView:didSelectItemAtIndexPath: \
    popToRootViewController \
    MFObservedOriginalQQCollectionSelect \
    retry; do
    if grep -Fq "$forbidden" "$MF_ROUTE"; then
        fail "212 route retains invalid identity/list behavior: $forbidden"
    fi
done

MF_ROUTE_CALL_COUNT=$(grep -Fc \
    'routeClass, routeSelector, peerUIN, 0);' "$MF_ROUTE" || true)
[ "$MF_ROUTE_CALL_COUNT" -eq 1 ] ||
    fail "212 CommonUtil route must execute exactly once (actual=$MF_ROUTE_CALL_COUNT)"

for required in \
    'com.xcode.meiflow.qq.commonutil.c2c.chat-to-chat.probe.212' \
    'activationAvailable": @NO'; do
    grep -Fq "$required" "$MF_RUNTIME" ||
        fail "212 notification/HOLD contract is missing: $required"
done

if grep -Fq 'com.xcode.meiflow.qq.commonutil.c2c.chat-to-chat.probe.211' \
    "$MF_RUNTIME"; then
    fail 'consumed 211 route notification remains registered in 212'
fi

echo 'MFQQNativeRouteKeyChatToChat212 source tests passed'
