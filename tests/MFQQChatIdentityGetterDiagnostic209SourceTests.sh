#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_RUNTIME="$MF_PROJECT_DIR/QuickReply/MFPlatformQuickReplyRuntime.m"
MF_SLICE=$(mktemp /private/tmp/mf-qq-chat-identity-getter-diagnostic-209.XXXXXX)
trap 'rm -f "$MF_SLICE"' EXIT HUP INT TERM

fail() {
    echo "MFQQChatIdentityGetterDiagnostic209 source test failed: $1" >&2
    exit 1
}

grep -Fq 'com.xcode.meiflow.qq.chat-identity.getter-diagnostic.probe.209' \
    "$MF_RUNTIME" ||
    fail '209 getter diagnostic notification is missing'

sed -n \
    '/^- (void)runQQChatIdentityDiagnosticProbe {/,/^- (void)runQQHighLevelC2CControlledProbe {/p' \
    "$MF_RUNTIME" > "$MF_SLICE"

for required in \
    currentChatVisible \
    controllerOwnerAvailable \
    contextGetterContractReady \
    contextPresent \
    contextExpectedClassAvailable \
    contextExactClass \
    contextKindOfExpectedClass \
    peerUIDGetterReady \
    peerUIDPresent \
    peerUIDComponentValid \
    peerUINGetterReady \
    peerUINPresent \
    peerUINComponentValid \
    chatTypeGetterReady \
    chatTypeKnown \
    chatTypeNonnegative \
    identityWouldBuild \
    MFObservedMethodContract \
    MFQuickReplyStringFromValue \
    MFQuickReplyIdentityComponentIsValid \
    object_getClass \
    isKindOfClass \
    'event=getter-diagnostic' \
    'oneShot=1' \
    'observerOnly=1' \
    'systemActionExecuted=0' \
    'listSelectionInvoked=0' \
    'rootResetInvoked=0' \
    'identityLogged=0'; do
    grep -Fq "$required" "$MF_SLICE" ||
        fail "209 getter boundary is missing: $required"
done

for forbidden in \
    MFObservedQQIdentityFromController \
    RemoteNotificationCommonUtil \
    jumpToAIOVC:originType: \
    routeImplementation \
    qqListContextFromController \
    qqIndexPathForContact \
    collectionView:didSelectItemAtIndexPath: \
    popToRootViewController \
    MFObservedOriginalQQCollectionSelect \
    dispatch_after \
    retry; do
    if grep -Fq "$forbidden" "$MF_SLICE"; then
        fail "209 observer-only diagnostic contains forbidden behavior: $forbidden"
    fi
done

if grep -Fq '%@' "$MF_SLICE"; then
    fail '209 getter diagnostic must not format identity or class values'
fi

MF_CALLBACK_COUNT=$(grep -Fc \
    '[runtime runQQChatIdentityDiagnosticProbe];' "$MF_RUNTIME" || true)
[ "$MF_CALLBACK_COUNT" -eq 1 ] ||
    fail "209 callback must dispatch exactly one diagnostic sample (actual=$MF_CALLBACK_COUNT)"

if grep -Fq 'com.xcode.meiflow.qq.chat-identity.diagnostic.probe.208' \
    "$MF_RUNTIME"; then
    fail 'consumed 208 diagnostic notification remains registered in 209'
fi

echo 'MFQQChatIdentityGetterDiagnostic209 source tests passed'
