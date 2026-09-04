#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_RUNTIME="$MF_PROJECT_DIR/QuickReply/MFPlatformQuickReplyRuntime.m"
MF_SLICE=$(mktemp /private/tmp/mf-qq-chat-identity-diagnostic-208.XXXXXX)
trap 'rm -f "$MF_SLICE"' EXIT HUP INT TERM

fail() {
    echo "MFQQChatIdentityDiagnostic208 source test failed: $1" >&2
    exit 1
}

for required in \
    MFObservedQQChatIdentityDiagnosticProbeNotification \
    MFObservedQQChatIdentityDiagnosticDarwinCallback \
    qqChatIdentityDiagnosticProbeConsumed \
    qqChatIdentityDiagnosticProbeListenerRegistered \
    registerQQChatIdentityDiagnosticProbeListener \
    runQQChatIdentityDiagnosticProbe \
    'com.xcode.meiflow.qq.chat-identity.diagnostic.probe.208'; do
    grep -Fq "$required" "$MF_RUNTIME" ||
        fail "208 diagnostic lifecycle is missing: $required"
done

sed -n \
    '/^- (void)runQQChatIdentityDiagnosticProbe {/,/^- (void)runQQHighLevelC2CControlledProbe {/p' \
    "$MF_RUNTIME" > "$MF_SLICE"

for required in \
    currentChatVisible \
    controllerIdentityPresent \
    selectedIdentityPresent \
    selectedMatchesCurrent \
    currentSessionPresent \
    currentSessionRouteReady \
    routeReadyC2CCount \
    alternativeTargetCount \
    alternativeTargetCountKnown \
    'event=identity-diagnostic' \
    'observerOnly=1' \
    'systemActionExecuted=0' \
    'listSelectionInvoked=0' \
    'rootResetInvoked=0' \
    'identityLogged=0'; do
    grep -Fq "$required" "$MF_SLICE" ||
        fail "208 diagnostic field is missing: $required"
done

for forbidden in \
    RemoteNotificationCommonUtil \
    jumpToAIOVC:originType: \
    routeImplementation \
    routeSelector \
    qqListContextFromController \
    qqIndexPathForContact \
    collectionView:didSelectItemAtIndexPath: \
    popToRootViewController \
    MFObservedOriginalQQCollectionSelect \
    retry \
    dispatch_after; do
    if grep -Fq "$forbidden" "$MF_SLICE"; then
        fail "208 observer-only diagnostic contains forbidden behavior: $forbidden"
    fi
done

if grep -Fq '%@' "$MF_SLICE"; then
    fail '208 diagnostic must not format any identity-bearing object'
fi

MF_CALLBACK_COUNT=$(grep -Fc \
    '[runtime runQQChatIdentityDiagnosticProbe];' "$MF_RUNTIME" || true)
[ "$MF_CALLBACK_COUNT" -eq 1 ] ||
    fail "208 callback must dispatch exactly one diagnostic sample (actual=$MF_CALLBACK_COUNT)"

if grep -Fq \
    'com.xcode.meiflow.qq.commonutil.c2c.chat-to-chat.probe.207' \
    "$MF_RUNTIME"; then
    fail 'consumed 207 route notification remains registered in 208'
fi

echo 'MFQQChatIdentityDiagnostic208 source tests passed'
