#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_RUNTIME="$MF_PROJECT_DIR/QuickReply/App/MFPlatformQuickReplyRuntime.m"
MF_INVENTORY="$MF_PROJECT_DIR/QuickReply/App/MFQQQuickReplyAdapter+Inventory.inc"
# 2026-11-25 audit D24: the transport is a wire header, a server and a client unit.
MF_TRANSPORT=$(mktemp /private/tmp/mf-transport-text.XXXXXX)
trap 'rm -f "$MF_TRANSPORT"' EXIT HUP INT TERM
sh "$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)/materialize_transport_text.sh" > "$MF_TRANSPORT"
MF_NOTIFICATION="$MF_PROJECT_DIR/Notification/MFNotificationConversationLookup.m"
MF_EXTENSION="$MF_PROJECT_DIR/QuickReply/Extension/MFQQNotificationServiceIdentity.m"
MF_MAKEFILE="$MF_PROJECT_DIR/Makefile"

fail() {
    echo "MFQQNotificationIdentityActivation source test failed: $1" >&2
    exit 1
}

for file in "$MF_RUNTIME" "$MF_INVENTORY" "$MF_TRANSPORT" \
            "$MF_NOTIFICATION" "$MF_EXTENSION" "$MF_MAKEFILE"; do
    [ -s "$file" ] || fail "required E1b input is missing: $file"
done

MF_HANDLER_REGION=$(sed -n \
    '/- (BOOL)installQQNotificationIdentityHandler/,/- (BOOL)qqListContextFromController/p' \
    "$MF_INVENTORY")
for required in MFQQNotificationIdentityActivationPolicyDecision \
                MFQQNotificationIdentityActivationDecision \
                'completion(decision.clientRecordID, decision.reasonCode)' \
                'activationAllowed=%d' 'matchedC2C=%d' 'matchedGroup=%d'; do
    printf '%s\n' "$MF_HANDLER_REGION" | grep -Fq -- "$required" ||
        fail "production QQ resolution is missing: $required"
done
if printf '%s\n' "$MF_HANDLER_REGION" | grep -Fq 'dry-run-c2c-match'; then
    fail 'the production handler still contains the E1a dry-run result'
fi

# The client drains a resumed lookup after an accepted publication and after a
# lookup ACK, clearing its active request first: MFPlatformClientContractTests
# (publish) and MFPlatformCommandDrainTests (lookup-conversion), 2026-10-27.

for required in notification-lookup-deferred notification-lookup-resumed \
                notification-lookup-ack notificationLookupReady \
                activationQueued=1; do
    grep -Fq -- "$required" "$MF_TRANSPORT" ||
        fail "production transport contract is missing: $required"
done
if grep -Fq 'not-c2c' "$MF_TRANSPORT" ||
   printf '%s\n' "$MF_HANDLER_REGION" | grep -Fq -- 'not-c2c'; then
    fail 'the retired C2C-only notification rejection remains active'
fi
if grep -Fq 'dry-run-c2c-match' "$MF_TRANSPORT"; then
    fail 'transport still accepts the retired dry-run reason'
fi

grep -Fq 'QuickReply/App/MFQQNotificationIdentityActivationPolicy.m' \
    "$MF_MAKEFILE" || fail 'activation policy is absent from the compile set'
if grep -Fq 'MFQQNotificationIdentityDryRunPolicy.m' "$MF_MAKEFILE"; then
    fail 'retired dry-run policy remains in the compile set'
fi

# Shared envelope / material code since 436, called with the QQ platform.
for required in 'MFMirrorNotificationIdentityMaterial(' \
                'MFNotificationIdentityAppGroupDirectoryURL(MFQuickReplyPlatformQQ)'; do
    grep -Fq -- "$required" "$MF_RUNTIME" ||
        fail "verified shared-key path was lost: $required"
done
for required in MFQQNotificationPeerUINPseudonym \
                'MFNotificationPseudonymCandidateString('; do
    grep -Fq -- "$required" "$MF_INVENTORY" ||
        fail "verified inventory pseudonym path was lost: $required"
done
# The QQ envelope path of the lookup is behavior-tested on the real lookup
# (MFNotificationConversationLookupTests, 2026-10-27); the log tokens stay.
for required in 'qqEnvelopeRequired=1' 'genericQQFallback=0'; do
    grep -Fq -- "$required" "$MF_NOTIFICATION" ||
        fail "verified SpringBoard envelope path was lost: $required"
done
grep -Fq 'MFQQNotificationServiceContentByAttachingIdentityEnvelope' \
    "$MF_EXTENSION" || fail 'verified extension producer was lost'

echo 'MFQQNotificationIdentityActivation source tests passed'
