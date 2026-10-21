#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_NOTIFICATION="$MF_PROJECT_DIR/SmallWindow/Interaction/MFNotificationSmallWindowController.m"
MF_NOTIFICATION_LOOKUP="$MF_PROJECT_DIR/SmallWindow/Interaction/MFNotificationConversationLookup.m"
MF_NOTIFICATION_PROBE="$MF_PROJECT_DIR/SmallWindow/Interaction/MFWeChatNotificationIdentityProbe.m"
MF_NOTIFICATION_PROBE_TEST="$MF_TEST_DIR/MFWeChatNotificationIdentityProbeTests.m"
MF_BRIDGE="$MF_PROJECT_DIR/Runtime/MFInterprocessBridgeCore.m"
MF_BRIDGE_HEADER="$MF_PROJECT_DIR/Runtime/MFInterprocessBridgeCore.h"
MF_MAKEFILE="$MF_PROJECT_DIR/Makefile"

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

reject() {
    file=$1
    needle=$2
    label=$3
    if grep -Fq -- "$needle" "$file"; then
        fail "$label"
    fi
}

region_contains() {
    region=$1
    needle=$2
    label=$3
    printf '%s\n' "$region" | grep -Fq -- "$needle" || fail "$label"
}

region_rejects() {
    region=$1
    needle=$2
    label=$3
    if printf '%s\n' "$region" | grep -Fq -- "$needle"; then
        fail "$label"
    fi
}

region_contains_compact() {
    region=$1
    needle=$2
    label=$3
    compact_region=$(printf '%s' "$region" | tr -d '[:space:]')
    printf '%s\n' "$compact_region" | grep -Fq -- "$needle" || fail "$label"
}

for file in "$MF_NOTIFICATION" "$MF_NOTIFICATION_LOOKUP" "$MF_NOTIFICATION_PROBE" \
            "$MF_NOTIFICATION_PROBE_TEST" "$MF_BRIDGE" \
            "$MF_BRIDGE_HEADER" "$MF_MAKEFILE"; do
    [ -s "$file" ] || fail "required notification diagnostic input is missing: $file"
done

# QQ/Douyin notification evidence remains bound to their controller-owned
# bulletin/banner entrypoints. Keeping the regions separate prevents source
# labels from being crossed or disconnected from their section identity.
MF_BULLETIN_REGION=$(sed -n \
    '/- (void)observePublishedBulletin:/,/- (BOOL)handleBannerTransition/p' \
    "$MF_NOTIFICATION")
MF_BANNER_REGION=$(sed -n \
    '/- (BOOL)handleBannerTransitionForRequestPresenter:/,/^}/p' \
    "$MF_NOTIFICATION")

for contract in \
    'MFQuickReplyPlatformFromBundleIdentifier(' \
    '- (void)observePublishedBulletin:' \
    '- (BOOL)handleBannerTransitionForRequestPresenter:' \
    'MFNotificationConversationReferenceResolve(' \
    'systemActionExecuted=0 candidateValuesLogged=0 identityLogged=0 recordIDLogged=0' \
    'openNotificationBundleIdentifierIfAdmissible:sectionIdentifier'
do
    contains "$MF_NOTIFICATION" "$contract" \
        "notification bulletin/banner boundary is missing: $contract"
done
# The shared lookup (424) owns the platform branches: exact section
# comparisons, the WeChat / QQ challenge and the Douyin handle with its
# bounded object-graph fallback.
for contract in \
    '[bundleIdentifier isEqualToString:MFLookupWeChatBundleIdentifier]' \
    '[bundleIdentifier isEqualToString:MFLookupQQBundleIdentifier]' \
    '[bundleIdentifier isEqualToString:MFLookupDouyinBundleIdentifier]' \
    'MFLookupDouyinBundleIdentifier = MF_NS(MF_BUNDLE_ID_DOUYIN)' \
    'MFDouyinNotificationThreadCandidates(threadIdentifier)' \
    'MFNotificationIdentityChallengeDiagnostic(' \
    'registerNotificationIdentityChallengeForBundleIdentifier:'
do
    contains "$MF_NOTIFICATION_LOOKUP" "$contract" \
        "shared notification lookup is missing: $contract"
done

for contract in \
    'MFNotificationConversationReferenceResolve(bulletin, sectionIdentifier)' \
    'hasLiveClientGenerationForBundleIdentifier:sectionIdentifier]' \
    'event=background-bulletin platform=%@'
do
    region_contains "$MF_BULLETIN_REGION" "$contract" \
        "bulletin source is disconnected from its section identity: $contract"
done
for contract in \
    'MFQuickReplyPlatformFromBundleIdentifier(sectionIdentifier)' \
    'kind==MFNotificationConversationReferenceKindChallenge'
do
    region_contains_compact "$MF_BULLETIN_REGION" "$contract" \
        "bulletin platform admission is not an exact section comparison: $contract"
done
# The platform name comes from the shared mapping (audit R23), which compares
# the bundle identifier exactly and admits nothing else.
for contract in \
    '[bundleIdentifier isEqualToString:' \
    'return MFQuickReplyPlatformUnknown;'
do
    contains "$MF_PROJECT_DIR/QuickReply/MFQuickReplyPlatform.m" "$contract" \
        "shared platform mapping is not an exact bundle comparison: $contract"
done

for contract in \
    '- (BOOL)handleBannerTransitionForRequestPresenter:(id)requestPresenter' \
    'MFNotificationSectionIdentifierFromObject(requestPresenter)' \
    'MFNotificationConversationReferenceResolve(requestPresenter, sectionIdentifier)' \
    'MFNotificationConversationReferenceDiscard(reference, sectionIdentifier)' \
    'openNotificationBundleIdentifierIfAdmissible:sectionIdentifier'
do
    region_contains "$MF_BANNER_REGION" "$contract" \
        "banner source is disconnected from its section identity: $contract"
done
for contract in \
    'reference.kind==MFNotificationConversationReferenceKindChallenge'
do
    region_contains_compact "$MF_BANNER_REGION" "$contract" \
        "banner platform admission is not an exact section comparison: $contract"
done

# The controller may read only through the separately type-gated selector
# helper. Bulletin/banner routes cannot directly invoke a private selector,
# capture raw content, or mutate the SpringBoard store.
MF_SELECTOR_HELPER=$(sed -n \
    '/static id MFNotificationObjectByCallingSelector(/,/^}/p' \
    "$MF_NOTIFICATION")
MF_LOOKUP_SELECTOR_HELPER=$(sed -n \
    '/static id MFLookupObject(/,/^}/p' \
    "$MF_NOTIFICATION_LOOKUP")
# Both helpers delegate to the shared strict object getter (audit R22), which
# carries the read-only ABI gate.
region_contains "$MF_SELECTOR_HELPER" 'MFPrivateABIObjectGetter(' \
    'selector helper does not delegate to the shared strict object getter'
region_contains "$MF_LOOKUP_SELECTOR_HELPER" 'MFPrivateABIObjectGetter(' \
    'lookup selector helper does not delegate to the shared strict object getter'
MF_SHARED_SELECTOR_HELPER=$(sed -n \
    '/static inline id MFPrivateABIObjectForSelector(/,/^}/p' \
    "$MF_PROJECT_DIR/Runtime/MFPrivateABI.h")
for contract in \
    'method_getTypeEncoding(method)' \
    "types[0] != '@'" \
    'method_getNumberOfArguments(method) != 2'
do
    region_contains "$MF_SHARED_SELECTOR_HELPER" "$contract" \
        "shared selector helper no longer enforces its read-only ABI gate: $contract"
done

for forbidden in \
    objc_msgSend \
    performSelector \
    NSInvocation \
    valueForKey \
    object_getIvar \
    class_getInstanceVariable \
    messageContent \
    contentText \
    bodyText \
    messageBody \
    bodyData \
    writeToFile \
    upsertInternalUsername \
    upsertValues \
    replaceValues \
    mergeActivationCounts \
    setUnreadState \
    setUnreadStatesByOpaqueHandle
do
    region_rejects "$MF_BULLETIN_REGION" "$forbidden" \
        "bulletin route regained forbidden private/content/store behavior: $forbidden"
    region_rejects "$MF_BANNER_REGION" "$forbidden" \
        "banner route regained forbidden private/content/store behavior: $forbidden"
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

# The compiled bridge must fail closed: it may not expose or retain the
# dormant version-gated diagnostic protocol, its key state, or its message
# family. The notification probe privacy checks below remain independent.
for facade in \
    'QuickReply/MFConversationDiagnosticBridge.m' \
    'QuickReply/MFPlatformConversationGetterDiagnosticProbe.m'
do
    reject "$MF_MAKEFILE" "$facade" \
        "compiled legacy diagnostic facade remains in Makefile: $facade"
done
for forbidden in \
    'CFBundleShortVersionString' \
    'CFBundleVersion' \
    'bundleVersion' \
    'bundleBuild' \
    'MFBridgeFetchConversationDiagnosticKeyMessageID' \
    'MFBridgeCompareConversationDiagnosticMessageID' \
    'MFBridgeConversationDiagnostic' \
    'prepareConversationDiagnosticFingerprintForBundleIdentifier' \
    'conversationDiagnosticFingerprintForCandidate' \
    'recordConversationDiagnosticNotificationThread' \
    'compareConversationDiagnosticCandidates' \
    'CCHmac(kCCHmacAlgSHA256' \
    'CommonHMAC.h'
do
    reject "$MF_BRIDGE" "$forbidden" \
        "compiled legacy diagnostic subsystem remains active: $forbidden"
done
for legacy_api in \
    'prepareConversationDiagnosticFingerprintForBundleIdentifier' \
    'conversationDiagnosticFingerprintForCandidate' \
    'recordConversationDiagnosticNotificationThread' \
    'compareConversationDiagnosticCandidates'
do
    reject "$MF_BRIDGE_HEADER" "$legacy_api" \
        "legacy diagnostic API remains public: $legacy_api"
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
