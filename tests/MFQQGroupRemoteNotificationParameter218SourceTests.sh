#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_RUNTIME="$MF_PROJECT_DIR/QuickReply/MFPlatformQuickReplyRuntime.m"
MF_ACTIVATION="$MF_PROJECT_DIR/QuickReply/MFQuickReplyActivationPipeline.inc"
MF_PACKAGE_218="$MF_PROJECT_DIR/packages/com.xcode.meiflow_0.8.8-218_iphoneos-arm64e.deb"
MF_PACKAGE_218_SHA256=5052b6470d2f63a3b09a0cb5f81d4700aa5d8f4ed91b0570b0c9dbc73fb18a53
MF_HOOK=$(mktemp /private/tmp/mf-qq-group-notification-hook-218.XXXXXX)
MF_OBSERVER=$(mktemp /private/tmp/mf-qq-group-notification-observer-218.XXXXXX)
MF_PUBLISH=$(mktemp /private/tmp/mf-qq-group-notification-publish-218.XXXXXX)
MF_QQ_BRANCH=$(mktemp /private/tmp/mf-qq-group-notification-production-218.XXXXXX)
trap 'rm -f "$MF_HOOK" "$MF_OBSERVER" "$MF_PUBLISH" "$MF_QQ_BRANCH"' \
    EXIT HUP INT TERM

fail() {
    echo "MFQQGroupRemoteNotificationParameter218 source test failed: $1" >&2
    exit 1
}

sed -n \
    '/^static void MFObservedQQGroupRemoteNotificationOpenHook(/,/^static /p' \
    "$MF_RUNTIME" > "$MF_HOOK"
sed -n \
    '/^- (uint64_t)observeQQGroupRemoteNotificationInvocationWithIsInGroupAssistant:/,/^- (void)/p' \
    "$MF_RUNTIME" > "$MF_OBSERVER"
sed -n \
    '/^- (void)publishQQLiveDisplaySessions {/,/^- (void)publishSessions {/p' \
    "$MF_RUNTIME" > "$MF_PUBLISH"
sed -n \
    '/if (\[self.platformIdentifier isEqualToString:@"qq"\]) {/,/^    } else {/p' \
    "$MF_ACTIVATION" > "$MF_QQ_BRANCH"

for required in \
    MFObservedQQGroupRemoteNotificationHandlerClass \
    GroupRemoteNotificationHandler \
    'openAIOWithIsInGroupAssistant:groupCode:type:jumpGroupGuild:bodyContent:userInfo:' \
    'v56@0:8B16@20Q28B36@40@48' \
    MFQQGroupRemoteNotificationOpenIMP \
    MFObservedOriginalQQGroupRemoteNotificationOpen \
    MFObservedQQGroupRemoteNotificationOpenAdmission \
    MFObservedQQGroupRemoteNotificationOpenHook \
    installQQGroupRemoteNotificationParameterProbeIfPossible \
    observeQQGroupRemoteNotificationInvocationWithIsInGroupAssistant \
    object_getClass \
    MFObservedCollectDynamicMethodEvidence \
    dynamicContractReady \
    argumentCountMatches \
    directOwnerMatches \
    imageMatches \
    MSHookMessageEx \
    MFObservedIMPMatches \
    'qq-group-notification-parameter event=installed' \
    'qq-group-notification-parameter event=invoked' \
    'qq-group-notification-parameter event=forwarded'; do
    grep -Fq "$required" "$MF_RUNTIME" ||
        fail "218 passive ABI/lifecycle contract is missing: $required"
done

for required in \
    isInGroupAssistant=%d \
    groupCodePresent=%d \
    groupCodeClass=%@ \
    groupCodeNormalized=%d \
    type=%llu \
    jumpGroupGuild=%d \
    bodyContentPresent=%d \
    bodyContentClass=%@ \
    userInfoPresent=%d \
    userInfoClass=%@ \
    liveGroupCandidateCount=%lu \
    liveGroupMatchCount=%lu \
    uniqueLiveGroupMatch=%d \
    currentInventoryMatch=%d \
    groupCodeValueLogged=0 \
    identityLogged=0 \
    payloadLogged=0 \
    selectorInvokedByProbe=0 \
    navigationMutated=0; do
    grep -Fq "$required" "$MF_OBSERVER" ||
        fail "218 parameter responsibility evidence is missing: $required"
done

for required in \
    MFQuickReplyStringFromValue \
    'session.qqDisplayInventoryRevision ==' \
    self.qqDisplayInventoryRevision \
    session.qqAvatarBindingKnown \
    'session.qqAvatarChatType == 2' \
    'session.qqAvatarPeerUIN.length > 0' \
    'isEqualToString:normalizedGroupCode'; do
    grep -Fq "$required" "$MF_OBSERVER" ||
        fail "218 live group equality boundary is missing: $required"
done

MF_ORIGINAL_CALL_COUNT=$(grep -Fc \
    'MFObservedOriginalQQGroupRemoteNotificationOpen(' "$MF_HOOK" || true)
[ "$MF_ORIGINAL_CALL_COUNT" -eq 1 ] ||
    fail "218 must forward the App original exactly once (actual=$MF_ORIGINAL_CALL_COUNT)"
MF_OBSERVE_LINE=$(grep -nF \
    'observeQQGroupRemoteNotificationInvocationWithIsInGroupAssistant:' \
    "$MF_HOOK" | head -n 1 | cut -d: -f1)
MF_ORIGINAL_LINE=$(grep -nF \
    'MFObservedOriginalQQGroupRemoteNotificationOpen(' \
    "$MF_HOOK" | head -n 1 | cut -d: -f1)
[ -n "$MF_OBSERVE_LINE" ] && [ -n "$MF_ORIGINAL_LINE" ] &&
    [ "$MF_OBSERVE_LINE" -lt "$MF_ORIGINAL_LINE" ] ||
    fail '218 must observe inputs before forwarding the unchanged original'

for forbidden in \
    implementationOffset \
    expectedOffset \
    0xd91a9f4 \
    groupCode=%@ \
    peerUIN=%@ \
    bodyContent=%@ \
    userInfo=%@ \
    performSelector \
    NSInvocation \
    objc_msgSend \
    method_invoke \
    pushViewController \
    presentViewController; do
    if grep -Fq "$forbidden" "$MF_HOOK" "$MF_OBSERVER"; then
        fail "218 contains fixed offset, value logging, or active behavior: $forbidden"
    fi
done

grep -Fq 'installQQGroupRemoteNotificationParameterProbeIfPossible' \
    "$MF_RUNTIME" || fail '218 owner hook is never installed'

grep -Fq 'session.qqAvatarChatType == 1' "$MF_PUBLISH" ||
    fail '218 production publication no longer keeps C2C enabled'
grep -Fq 'session.qqAvatarChatType == 1' "$MF_QQ_BRANCH" ||
    fail '218 production activation no longer preserves C2C'

[ -f "$MF_PACKAGE_218" ] ||
    fail 'verified 218 passive parameter package is missing'
MF_ACTUAL_PACKAGE_218_SHA256=$(shasum -a 256 "$MF_PACKAGE_218" |
    awk '{print $1}')
[ "$MF_ACTUAL_PACKAGE_218_SHA256" = "$MF_PACKAGE_218_SHA256" ] ||
    fail 'verified 218 passive parameter package changed'

echo 'MFQQGroupRemoteNotificationParameter218 source tests passed'
