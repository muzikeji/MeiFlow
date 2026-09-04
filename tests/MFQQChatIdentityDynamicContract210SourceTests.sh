#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_RUNTIME="$MF_PROJECT_DIR/QuickReply/MFPlatformQuickReplyRuntime.m"
MF_SLICE=$(mktemp /private/tmp/mf-qq-chat-identity-dynamic-contract-210.XXXXXX)
trap 'rm -f "$MF_SLICE"' EXIT HUP INT TERM

fail() {
    echo "MFQQChatIdentityDynamicContract210 source test failed: $1" >&2
    exit 1
}

for required in \
    MFObservedDynamicMethodEvidence \
    MFObservedCollectDynamicMethodEvidence \
    methodPresent \
    directOwnerMatches \
    typeMatches \
    argumentCountMatches \
    imageMatches \
    legacyOffsetMatches \
    dynamicContractReady \
    'com.xcode.meiflow.qq.chat-identity.dynamic-contract.probe.210'; do
    grep -Fq "$required" "$MF_RUNTIME" ||
        fail "210 dynamic evidence contract is missing: $required"
done

sed -n \
    '/^- (void)runQQChatIdentityDiagnosticProbe {/,/^- (void)runQQHighLevelC2CControlledProbe {/p' \
    "$MF_RUNTIME" > "$MF_SLICE"

for prefix in context peerUID peerUIN chatType; do
    for suffix in \
        MethodPresent \
        DirectOwnerMatches \
        TypeMatches \
        ArgumentCountMatches \
        ImageMatches \
        LegacyOffsetMatches \
        DynamicContractReady; do
        grep -Fq "${prefix}${suffix}" "$MF_SLICE" ||
            fail "210 ${prefix} evidence field is missing: ${suffix}"
    done
done

for required in \
    currentChatVisible \
    contextPresent \
    contextExactClass \
    contextKindOfExpectedClass \
    peerUIDPresent \
    peerUIDComponentValid \
    peerUINPresent \
    peerUINComponentValid \
    chatTypeKnown \
    chatTypeNonnegative \
    dynamicIdentityWouldBuild \
    'contextEvidence.dynamicContractReady' \
    'peerUIDEvidence.dynamicContractReady' \
    'peerUINEvidence.dynamicContractReady' \
    'chatTypeEvidence.dynamicContractReady' \
    'event=dynamic-contract-diagnostic' \
    'oneShot=1' \
    'observerOnly=1' \
    'systemActionExecuted=0' \
    'identityLogged=0'; do
    grep -Fq "$required" "$MF_SLICE" ||
        fail "210 dynamic diagnostic is missing: $required"
done

for forbidden in \
    'MFObservedMethodContract(' \
    MFObservedQQIdentityFromController \
    RemoteNotificationCommonUtil \
    jumpToAIOVC:originType: \
    qqListContextFromController \
    collectionView:didSelectItemAtIndexPath: \
    popToRootViewController \
    MFObservedOriginalQQCollectionSelect \
    dispatch_after \
    retry; do
    if grep -Fq "$forbidden" "$MF_SLICE"; then
        fail "210 observer-only diagnostic contains forbidden behavior: $forbidden"
    fi
done

if grep -Fq '%@' "$MF_SLICE"; then
    fail '210 dynamic diagnostic must not format identity or class values'
fi

if grep -Fq 'com.xcode.meiflow.qq.chat-identity.getter-diagnostic.probe.209' \
    "$MF_RUNTIME"; then
    fail 'consumed 209 diagnostic notification remains registered in 210'
fi

echo 'MFQQChatIdentityDynamicContract210 source tests passed'
