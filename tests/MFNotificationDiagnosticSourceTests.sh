#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_NOTIFICATION="$MF_PROJECT_DIR/SmallWindow/Interaction/MFNotificationSmallWindowController.m"
MF_NOTIFICATION_PROBE="$MF_PROJECT_DIR/SmallWindow/Interaction/MFWeChatNotificationIdentityProbe.m"
MF_NOTIFICATION_PROBE_TEST="$MF_TEST_DIR/MFWeChatNotificationIdentityProbeTests.m"
MF_BRIDGE="$MF_PROJECT_DIR/Runtime/MFInterprocessBridgeCore.m"

fail() {
    echo "MF notification diagnostic source test failed: $1" >&2
    exit 1
}

contains() {
    file=$1
    needle=$2
    label=$3
    grep -Fq -- "$needle" "$file" || fail "$label"
}

for file in "$MF_NOTIFICATION" "$MF_NOTIFICATION_PROBE" \
            "$MF_NOTIFICATION_PROBE_TEST" "$MF_BRIDGE"; do
    [ -s "$file" ] || fail "required notification diagnostic input is missing: $file"
done

# QQ/Douyin notification evidence remains bound to the public controller
# entrypoints and must stay action-free and value-free.
for contract in \
    'MFNotificationDouyinBundleIdentifier =' \
    '- (void)observePublishedBulletin:' \
    '- (BOOL)handleBannerTransitionForRequestPresenter:' \
    'MFWeChatNotificationIdentityDiagnostic(' \
    'systemActionExecuted=0 candidateValuesLogged=0 identityLogged=0 nicknameLogged=0 bodyLogged=0' \
    'opaqueHandleForNotificationThreadIdentifier:' \
    'openNotificationBundleIdentifierIfAdmissible:sectionIdentifier'
do
    contains "$MF_NOTIFICATION" "$contract" \
        "notification bulletin/banner boundary is missing: $contract"
done

# The separate probe owns bounded, opaque fingerprint rows. Its implementation
# accepts a provider but returns only provider tokens, paths, and lengths.
for contract in \
    'MFWeChatNotificationIdentityDiagnosticWithFingerprintProvider(' \
    'MFNotificationIdentityFingerprintProvider' \
    'MFNotificationMaximumFingerprintEntries = 24' \
    '@"candidateFingerprints"' \
    '@"fingerprint"' \
    'MFNotificationPathMayIdentifyConversation'
do
    contains "$MF_NOTIFICATION_PROBE" "$contract" \
        "notification provider boundary is missing: $contract"
done

# HMAC keys and values remain process-private in the bridge. This source guard
# complements the probe's behavioral test, which verifies provider rows omit
# the raw thread and body values.
for contract in \
    'MFBridgeConversationDiagnosticFingerprintKey' \
    'arc4random_buf(fingerprintKey.mutableBytes' \
    'CCHmac(kCCHmacAlgSHA256' \
    'keyLogged=0 identityLogged=0 contentCaptured=0'
do
    contains "$MF_BRIDGE" "$contract" \
        "notification HMAC privacy boundary is missing: $contract"
done

for contract in \
    'fingerprint diagnostics must not expose identities' \
    'fingerprint diagnostics must not expose message bodies' \
    'only identity-shaped paths may emit fingerprints'
do
    contains "$MF_NOTIFICATION_PROBE_TEST" "$contract" \
        "notification provider behavioral coverage is missing: $contract"
done

for selector in \
    'threadIdentifier' \
    'targetContentIdentifier' \
    'categoryIdentifier'
do
    contains "$MF_NOTIFICATION_PROBE" "$selector" \
        "notification schema selector is missing: $selector"
done

echo "MF notification diagnostic source tests passed"
