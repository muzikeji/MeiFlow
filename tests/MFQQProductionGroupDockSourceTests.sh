#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_RUNTIME="$MF_PROJECT_DIR/QuickReply/App/MFPlatformQuickReplyRuntime.m"
MF_ACTIVATION="$MF_PROJECT_DIR/QuickReply/App/MFQuickReplyActivationPipeline.inc"
MF_APPEAR="$MF_PROJECT_DIR/QuickReply/App/MFDouyinQuickReplyAdapter.inc"
MF_GROUP_CONTRACT=$(mktemp /private/tmp/mf-qq-production-group-contract-222.XXXXXX)
MF_PUBLISH=$(mktemp /private/tmp/mf-qq-production-group-publish-222.XXXXXX)
trap 'rm -f "$MF_GROUP_CONTRACT" "$MF_PUBLISH"' EXIT HUP INT TERM

fail() {
    echo "MFQQProductionGroupDock222 source test failed: $1" >&2
    exit 1
}

for forbidden in \
    MFObservedQQGroupHighLevelControlledProbeNotification \
    MFObservedQQGroupHighLevelControlledProbeDarwinCallback \
    registerQQGroupHighLevelControlledProbeListener \
    runQQGroupHighLevelControlledProbe \
    observeQQGroupHighLevelControlledProbeControllerDidAppear \
    qqGroupHighLevelControlledProbeListenerRegistered \
    qqGroupHighLevelControlledProbeConsumed \
    qqGroupHighLevelControlledProbePending \
    qqGroupHighLevelControlledProbeTargetPeerUIN \
    qqGroupHighLevelControlledProbeTargetChatType \
    qqGroupHighLevelControlledProbeSequence \
    latestQQVisibleGroupController \
    source-anchor-updated \
    'group-to-group-exact-source.probe.221'; do
    if grep -Fq "$forbidden" "$MF_RUNTIME" "$MF_APPEAR"; then
        fail "221 development surface remains in production: $forbidden"
    fi
done

sed -n \
    '/^static BOOL MFObservedQQGroupProductionRouteContract(/,/^static void MFObservedQQRecentListChanged(/p' \
    "$MF_RUNTIME" > "$MF_GROUP_CONTRACT"
for required in \
    MFObservedQQGroupProductionRouteContract \
    MFObservedQQGroupRemoteNotificationHandlerClass \
    GroupRemoteNotificationHandler \
    'jumpToGroupAIOVCWithGroupCode:originType:jumpGroupGuild:bodyContent:userInfo:' \
    'v52@0:8@16Q24B32@36@44' \
    object_getClass \
    MFObservedCollectDynamicMethodEvidence \
    dynamicContractReady \
    routeClassOut \
    routeSelectorOut \
    implementationOut; do
    grep -Fq "$required" "$MF_GROUP_CONTRACT" ||
        fail "222 group production ABI contract is missing: $required"
done
for forbidden in \
    implementationOffset \
    expectedOffset \
    MFObservedMethodContract \
    version \
    RemoteNotificationCommonUtil \
    QQNTAIOGenerateService \
    createChatViewController \
    pushViewController \
    presentViewController; do
    if grep -Fq "$forbidden" "$MF_GROUP_CONTRACT"; then
        fail "222 group production ABI contract contains forbidden behavior: $forbidden"
    fi
done

sed -n \
    '/^- (void)publishQQLiveDisplaySessions {/,/^- (void)publishSessions {/p' \
    "$MF_RUNTIME" > "$MF_PUBLISH"
for required in \
    c2cRouteCapabilityReady \
    groupRouteCapabilityReady \
    c2cActivationAvailable \
    groupActivationAvailable \
    'session.qqAvatarChatType == 1' \
    'session.qqAvatarChatType == 2' \
    'MFQQDockChatTypeIsSupported(selectedChatType) &&' \
    'selectedChatTypeSupported = MFQQDockChatTypeIsSupported(selectedChatType);' \
    c2cActivationAvailableCount \
    groupActivationAvailableCount \
    'activationAvailable": @(activationAvailable)'; do
    grep -Fq "$required" "$MF_PUBLISH" ||
        fail "222 publication/selection contract is missing: $required"
done

for required in \
    'MFQQDockChatTypeIsSupported(session.qqAvatarChatType) &&' \
    'session.qqAvatarChatType == 2' \
    'MFQQDockChatTypeIsSupported(self.pendingQQActivationChatType) &&' \
    'MFQQDockChatTypeIsSupported(settledChatType) &&' \
    c2cRouteRequested \
    groupRouteRequested \
    MFObservedQQCommonUtilRouteContract \
    MFObservedQQGroupProductionRouteContract \
    MFQQGroupHighLevelRouteIMP \
    'provider=commonutil-c2c' \
    'provider=groupremote-group' \
    'bodyProvided=0' \
    'userInfoProvided=0' \
    pendingQQRouteKeyReady \
    pendingQQRouteKeyMatches \
    'systemActionExecuted=1' \
    'listSelectionInvoked=0' \
    'rootResetInvoked=0' \
    'identityLogged=0'; do
    grep -Fq "$required" "$MF_ACTIVATION" ||
        fail "222 production activation/settlement contract is missing: $required"
done

MF_C2C_CALL_COUNT=$(grep -Fc \
    'routeClass, routeSelector, peerUIN, 0);' \
    "$MF_ACTIVATION" || true)
[ "$MF_C2C_CALL_COUNT" -eq 1 ] ||
    fail "222 C2C native route call count changed (actual=$MF_C2C_CALL_COUNT)"
MF_GROUP_CALL_COUNT=$(grep -Fc \
    'routeClass, routeSelector, peerUIN, 0, NO, nil, nil);' \
    "$MF_ACTIVATION" || true)
[ "$MF_GROUP_CALL_COUNT" -eq 1 ] ||
    fail "222 group native route must execute exactly once (actual=$MF_GROUP_CALL_COUNT)"

for forbidden in \
    qqListContextFromController \
    qqIndexPathForContact \
    collectionView:didSelectItemAtIndexPath: \
    popToRootViewController \
    MFObservedOriginalQQCollectionSelect \
    QQNTAIOGenerateService \
    createChatViewController \
    pushViewController \
    presentViewController \
    performSelector \
    method_invoke; do
    if grep -Fq "$forbidden" "$MF_ACTIVATION"; then
        fail "222 production activation contains forbidden fallback: $forbidden"
    fi
done

echo 'MFQQProductionGroupDock222 source tests passed'
