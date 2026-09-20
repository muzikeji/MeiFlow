#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_RUNTIME="$MF_PROJECT_DIR/QuickReply/MFPlatformQuickReplyRuntime.m"
MF_IDENTITY=$(mktemp /private/tmp/mf-qq-dynamic-identity-211.XXXXXX)
MF_ROUTE=$(mktemp /private/tmp/mf-qq-chat-to-chat-route-211.XXXXXX)
trap 'rm -f "$MF_IDENTITY" "$MF_ROUTE"' EXIT HUP INT TERM

fail() {
    echo "MFQQDynamicIdentityChatToChat211 source test failed: $1" >&2
    exit 1
}

sed -n \
    '/^static NSString \*MFObservedQQIdentityFromController(/,/^static NSString \*MFObservedQQIdentityFromCurrentContact(/p' \
    "$MF_RUNTIME" > "$MF_IDENTITY"
sed -n \
    '/^- (void)runQQHighLevelC2CControlledProbe {/,/^- (void)observeQQHighLevelC2CControlledProbeControllerDidAppear:/p' \
    "$MF_RUNTIME" > "$MF_ROUTE"

for required in \
    MFObservedCollectDynamicMethodEvidence \
    contextEvidence \
    peerUIDEvidence \
    peerUINEvidence \
    chatTypeEvidence \
    'contextEvidence.dynamicContractReady' \
    'peerUIDEvidence.dynamicContractReady' \
    'peerUINEvidence.dynamicContractReady' \
    'chatTypeEvidence.dynamicContractReady' \
    object_getClass \
    MFQuickReplyStringFromValue \
    MFQuickReplyIdentityComponentIsValid; do
    grep -Fq "$required" "$MF_IDENTITY" ||
        fail "211 dynamic identity resolver is missing: $required"
done

for forbidden in \
    'MFObservedMethodContract(' \
    MFObservedInvokeObjectGetter \
    MFObservedQQContextOffset \
    MFObservedQQPeerUIDOffset \
    MFObservedQQPeerUINOffset \
    MFObservedQQChatTypeOffset \
    legacyOffsetMatches; do
    if grep -Fq "$forbidden" "$MF_IDENTITY"; then
        fail "211 identity resolver retains fixed-offset behavior: $forbidden"
    fi
done

for required in \
    currentChatVisible \
    currentIdentityReady \
    targetDifferent \
    target.qqAvatarPeerUIN \
    RemoteNotificationCommonUtil \
    'jumpToAIOVC:originType:' \
    'originType=0' \
    'bodyProvided=0' \
    'userInfoProvided=0' \
    'source=chat-to-chat' \
    'systemActionExecuted=1' \
    'listSelectionInvoked=0' \
    'rootResetInvoked=0'; do
    grep -Fq "$required" "$MF_ROUTE" ||
        fail "211 controlled route is missing: $required"
done

MF_ROUTE_CALL_COUNT=$(grep -Fc \
    'routeClass, routeSelector, peerUIN, 0);' "$MF_ROUTE" || true)
[ "$MF_ROUTE_CALL_COUNT" -eq 1 ] ||
    fail "211 CommonUtil route must execute exactly once (actual=$MF_ROUTE_CALL_COUNT)"

for forbidden in \
    qqListContextFromController \
    qqIndexPathForContact \
    collectionView:didSelectItemAtIndexPath: \
    popToRootViewController \
    MFObservedOriginalQQCollectionSelect \
    retry; do
    if grep -Fq "$forbidden" "$MF_ROUTE"; then
        fail "211 route contains forbidden list fallback: $forbidden"
    fi
done

for required in \
    'com.xcode.meiflow.qq.commonutil.c2c.chat-to-chat.probe.211' \
    MFObservedQQCommonUtilControlledRouteProbeNotification \
    MFObservedQQCommonUtilControlledRouteDarwinCallback \
    registerQQCommonUtilControlledRouteProbeListener \
    '[runtime runQQHighLevelC2CControlledProbe];' \
    'targetMatches=1' \
    'activationAvailable": @NO'; do
    grep -Fq "$required" "$MF_RUNTIME" ||
        fail "211 lifecycle/HOLD contract is missing: $required"
done

for forbidden in \
    'com.xcode.meiflow.qq.chat-identity.dynamic-contract.probe.210'; do
    if grep -Fq "$forbidden" "$MF_RUNTIME"; then
        fail "210 diagnostic surface remains active in 211: $forbidden"
    fi
done

echo 'MFQQDynamicIdentityChatToChat211 source tests passed'
