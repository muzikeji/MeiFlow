#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_PRODUCER="$MF_PROJECT_DIR/QuickReply/WeChat/MFWeChatLiveDisplayProducer.m"
MF_EXTENSION="$MF_PROJECT_DIR/QuickReply/Shared/MFWeChatNotificationServiceIdentity.m"
MF_NOTIFICATION="$MF_PROJECT_DIR/Notification/MFNotificationConversationLookup.m"
MF_SMALL_WINDOW="$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowService+Router.inc"
MF_TRANSPORT="$MF_PROJECT_DIR/QuickReply/Shared/MFPlatformQuickReplyTransport.m"
MF_ROUTER="$MF_PROJECT_DIR/QuickReply/WeChat/MFWeChatSourceRelativeRouter.m"
MF_MAKEFILE="$MF_PROJECT_DIR/Makefile"

fail() {
    echo "MFWeChatNotificationIdentityActivation source test failed: $1" >&2
    exit 1
}

for file in "$MF_PRODUCER" "$MF_EXTENSION" "$MF_NOTIFICATION" \
            "$MF_SMALL_WINDOW" "$MF_TRANSPORT" "$MF_ROUTER" \
            "$MF_MAKEFILE"; do
    [ -s "$file" ] || fail "required E1b source is missing: $file"
done

# Shared envelope / material code since 436, called with the WeChat platform.
for required in \
    'MFMirrorNotificationIdentityMaterial(' \
    mainWeChatSoleWriter=1 \
    extensionReadOnly=1 \
    MFWeChatNotificationIdentityActivationPolicyDecision \
    MFWeChatNotificationIdentityActivationDecision \
    'activationAllowed=%d' \
    'completion(decision.clientRecordID, decision.reasonCode)'; do
    grep -Fq -- "$required" "$MF_PRODUCER" ||
        fail "main WeChat activation contract is missing: $required"
done
for forbidden in MFWeChatNotificationIdentityDryRunPolicy \
                 dryRunMatched dry-run-wechat-match; do
    if grep -Fq -- "$forbidden" "$MF_PRODUCER"; then
        fail "retired WeChat dry-run path remains in production: $forbidden"
    fi
done

for required in \
    'MFLoadNotificationIdentityMaterialReadOnly(' \
    MFWeChatNotificationServiceWrapContentHandlerWithTransformer \
    MFWeChatNotificationServiceContentByAttachingIdentityEnvelope \
    envelopeAttached=%d \
    notificationCopyOnly=1 \
    identityProducer=1 \
    originalNotificationMutated=0 \
    sharedStateWritten=0; do
    grep -Fq -- "$required" "$MF_EXTENSION" ||
        fail "extension identity producer contract is missing: $required"
done
for forbidden in 'dryRun=1' 'observerOnly=1'; do
    if grep -Fq -- "$forbidden" "$MF_EXTENSION"; then
        fail "extension retains a misleading E0/E1a log flag: $forbidden"
    fi
done
if grep -Fq 'MFMirrorNotificationIdentityMaterial' "$MF_EXTENSION"; then
    fail 'the extension contains the main-only material writer'
fi

for required in \
    'MFResolveNotificationIdentityEnvelope(MFQuickReplyPlatformWeChat' \
    'event=wechat-envelope-resolved' \
    'genericFallback=%d'; do
    grep -Fq -- "$required" "$MF_NOTIFICATION" ||
        fail "SpringBoard exact envelope consumer is missing: $required"
done

MF_CLIENT_FINISH_REGION=$(sed -n \
    '/static void MFPlatformClientFinishCommand(/,/static void MFPlatformClientFetchCommand(void) {/p' \
    "$MF_TRANSPORT")
MF_CLIENT_FETCH_REGION=$(sed -n \
    '/static void MFPlatformClientFetchCommand(void) {/,/static void MFPlatformCommandDarwinCallback/p' \
    "$MF_TRANSPORT")
for required in nextCommand MFPlatformCommandKindActivation \
                activationCommandReady notificationLookupReady \
                MFPlatformClientFinishCommand; do
    printf '%s\n' "$MF_CLIENT_FETCH_REGION" | grep -Fq -- "$required" ||
        fail "lookup ACK cannot directly drain activation: $required"
done
clear_line=$(printf '%s\n' "$MF_CLIENT_FINISH_REGION" |
    grep -nF 'MFPlatformClientActiveRequestIdentifier = nil;' |
    head -n 1 | cut -d: -f1)
fetch_line=$(printf '%s\n' "$MF_CLIENT_FINISH_REGION" |
    grep -nF 'MFPlatformClientFetchCommand();' |
    head -n 1 | cut -d: -f1)
[ -n "$clear_line" ] && [ -n "$fetch_line" ] &&
    [ "$clear_line" -lt "$fetch_line" ] ||
    fail 'the active lookup must clear before the direct activation fetch'

for required in \
    'state.latestSnapshot = @{' \
    '@"revision": @0' \
    '@"rebindComplete": @NO' \
    'if (rebindComplete && generationReady && revisionReady && handlePresent)' \
    enqueueNotificationActivationForBundleIdentifier; do
    grep -Fq -- "$required" "$MF_TRANSPORT" "$MF_SMALL_WINDOW" ||
        fail "cold current-generation wait contract is missing: $required"
done

for required in \
    'PushOtherBaseMsgControllerByContact:navigationController:animated:' \
    'event=preflight' \
    'event=settle-observed' \
    'event=transaction-committed'; do
    grep -Fq -- "$required" "$MF_ROUTER" ||
        fail "source-relative route/settle contract is missing: $required"
done

grep -Fq 'QuickReply/WeChat/MFWeChatNotificationIdentityActivationPolicy.m' \
    "$MF_MAKEFILE" || fail 'activation policy is absent from the compile set'
if grep -Fq 'MFWeChatNotificationIdentityDryRunPolicy.m' "$MF_MAKEFILE"; then
    fail 'retired dry-run policy remains in the compile set'
fi

echo 'MFWeChatNotificationIdentityActivation source tests passed'
