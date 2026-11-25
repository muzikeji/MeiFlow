#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_PRODUCER="$MF_PROJECT_DIR/QuickReply/WeChat/MFWeChatLiveDisplayProducer.m"
MF_EXTENSION="$MF_PROJECT_DIR/QuickReply/Shared/MFWeChatNotificationServiceIdentity.m"
MF_NOTIFICATION="$MF_PROJECT_DIR/Notification/MFNotificationConversationLookup.m"
MF_SMALL_WINDOW="$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowService+Router.inc"
# 2026-11-25 audit D24: the transport is a wire header, a server and a client unit.
MF_TRANSPORT=$(mktemp /private/tmp/mf-transport-text.XXXXXX)
trap 'rm -f "$MF_TRANSPORT"' EXIT HUP INT TERM
sh "$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)/materialize_transport_text.sh" > "$MF_TRANSPORT"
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

# The WeChat envelope path of the lookup is behavior-tested on the real lookup
# (MFNotificationConversationLookupTests, 2026-10-27); the log tokens stay.
for required in \
    'event=wechat-envelope-resolved' \
    'genericFallback=%d'; do
    grep -Fq -- "$required" "$MF_NOTIFICATION" ||
        fail "SpringBoard exact envelope consumer is missing: $required"
done

# A lookup ACK that dispatches the activation is drained by the client with its
# active request cleared first: MFPlatformAcknowledgementTests (lookup-loss) and
# MFPlatformCommandDrainTests (lookup-conversion), 2026-10-27.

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
