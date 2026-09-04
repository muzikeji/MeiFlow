#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_RUNTIME="$MF_PROJECT_DIR/QuickReply/MFPlatformQuickReplyRuntime.m"
MF_ACTIVATION="$MF_PROJECT_DIR/QuickReply/MFQuickReplyActivationPipeline.inc"
MF_PACKAGE_213="$MF_PROJECT_DIR/packages/com.xcode.meiflow_0.8.8-213_iphoneos-arm64e.deb"
MF_PACKAGE_213_SHA256=0ad31bc0ca4488e54ed9dedd877f1eaa905d6a021b57b9f089d37bfaf9bfbbd7
MF_ROUTE_HELPER=$(mktemp /private/tmp/mf-qq-production-route-helper-213.XXXXXX)
MF_PUBLISH=$(mktemp /private/tmp/mf-qq-production-publish-213.XXXXXX)
MF_QQ_BRANCH=$(mktemp /private/tmp/mf-qq-production-activation-213.XXXXXX)
trap 'rm -f "$MF_ROUTE_HELPER" "$MF_PUBLISH" "$MF_QQ_BRANCH"' \
    EXIT HUP INT TERM

fail() {
    echo "MFQQProductionDockProvider213 source test failed: $1" >&2
    exit 1
}

sed -n \
    '/^static BOOL MFObservedQQCommonUtilRouteContract(/,/^static /p' \
    "$MF_RUNTIME" > "$MF_ROUTE_HELPER"
sed -n \
    '/^- (void)publishQQLiveDisplaySessions {/,/^- (void)publishSessions {/p' \
    "$MF_RUNTIME" > "$MF_PUBLISH"
sed -n \
    '/if (\[self.platformIdentifier isEqualToString:@"qq"\]) {/,/^    } else {/p' \
    "$MF_ACTIVATION" > "$MF_QQ_BRANCH"

for required in \
    MFObservedQQCommonUtilRouteContract \
    RemoteNotificationCommonUtil \
    'jumpToAIOVC:originType:' \
    'v32@0:8@16Q24' \
    MFObservedMethodOwner \
    isBasicRouteInstalled; do
    grep -Fq "$required" "$MF_ROUTE_HELPER" ||
        fail "213 CommonUtil production contract is missing: $required"
done

for forbidden in \
    implementationOffset \
    version \
    MFObservedMethodContract; do
    if grep -Fq "$forbidden" "$MF_ROUTE_HELPER"; then
        fail "213 CommonUtil production contract is version/offset gated: $forbidden"
    fi
done

for required in \
    selectedRouteKeyReady \
    selectedNavigationTop \
    messagesTabSelected \
    selectedPeerUIN \
    selectedChatType \
    'session.qqAvatarPeerUIN' \
    'session.qqAvatarChatType == 1' \
    'selected": @(selected)' \
    'activationAvailable": @(activationAvailable)' \
    activationAvailableCount; do
    grep -Fq "$required" "$MF_PUBLISH" ||
        fail "213 live Dock publication is missing: $required"
done

if grep -Fq 'activationAvailable": @NO' "$MF_PUBLISH"; then
    fail '213 QQ live Dock remains hard-disabled'
fi

for required in \
    'route=qq-native-high-level' \
    'provider=commonutil-c2c' \
    MFObservedQQCommonUtilRouteContract \
    foregroundSceneReady \
    UIApplicationStateActive \
    UISceneActivationStateForegroundActive \
    'session.qqAvatarPeerUIN' \
    'session.qqAvatarChatType == 1' \
    request-in-flight \
    beginPendingActivationForSession \
    beginNavigationActivationForSurface \
    'routeClass, routeSelector, peerUIN, 0);' \
    'systemActionExecuted=1' \
    'listSelectionInvoked=0' \
    'rootResetInvoked=0'; do
    grep -Fq "$required" "$MF_QQ_BRANCH" ||
        fail "213 production activation route is missing: $required"
done

for forbidden in \
    popToRootViewControllerAnimated \
    qqListContextFromController \
    qqIndexPathForContact \
    collectionView:didSelectItemAtIndexPath: \
    MFObservedOriginalQQCollectionSelect \
    qq-row-resolved \
    qq-root-reset; do
    if grep -Fq "$forbidden" "$MF_QQ_BRANCH"; then
        fail "213 production QQ branch retains list fallback: $forbidden"
    fi
done

MF_BEGIN_LINE=$(grep -n 'beginPendingActivationForSession' \
    "$MF_QQ_BRANCH" | head -n 1 | cut -d: -f1)
MF_INVOKE_LINE=$(grep -n 'routeClass, routeSelector, peerUIN, 0);' \
    "$MF_QQ_BRANCH" | head -n 1 | cut -d: -f1)
[ -n "$MF_BEGIN_LINE" ] && [ -n "$MF_INVOKE_LINE" ] &&
    [ "$MF_BEGIN_LINE" -lt "$MF_INVOKE_LINE" ] ||
    fail '213 must arm pending ACK before invoking CommonUtil'

for required in \
    pendingQQActivationPeerUIN \
    pendingQQActivationChatType \
    pendingQQRouteKeyReady \
    pendingQQRouteKeyMatches \
    'reason:@"completed"' \
    'activationAvailableCount'; do
    grep -Fq "$required" "$MF_RUNTIME" "$MF_ACTIVATION" ||
        fail "213 pending/ACK contract is missing: $required"
done

for forbidden in \
    'com.xcode.meiflow.qq.commonutil.c2c.chat-to-chat.probe.212' \
    registerQQCommonUtilControlledRouteProbeListener; do
    if grep -Fq "$forbidden" "$MF_RUNTIME"; then
        fail "212 controlled entry remains active in 213: $forbidden"
    fi
done

[ -f "$MF_PACKAGE_213" ] ||
    fail 'verified 213 baseline package is missing'
MF_ACTUAL_PACKAGE_213_SHA256=$(shasum -a 256 "$MF_PACKAGE_213" |
    awk '{print $1}')
[ "$MF_ACTUAL_PACKAGE_213_SHA256" = "$MF_PACKAGE_213_SHA256" ] ||
    fail 'verified 213 baseline package changed'

echo 'MFQQProductionDockProvider213 source tests passed'
