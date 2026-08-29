#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_HEADER="$MF_PROJECT_DIR/QuickReply/MFWeChatDockEligibilityProbe.h"
MF_SOURCE="$MF_PROJECT_DIR/QuickReply/MFWeChatDockEligibilityProbe.m"
MF_ADAPTER="$MF_PROJECT_DIR/QuickReply/MFWeChatConversationAdapter.m"
MF_NAVIGATION_SOURCE="$MF_PROJECT_DIR/QuickReply/MFWeChatQuickReplyPassiveNavigationProbe.m"
MF_MAKEFILE="$MF_PROJECT_DIR/Makefile"

fail() {
    echo "MFWeChat Dock-eligibility probe source test failed: $1" >&2
    exit 1
}

contains() {
    grep -Fq "$2" "$1" || fail "$3"
}

excludes() {
    if grep -Fq "$2" "$1"; then
        fail "$3"
    fi
}

count_exactly() {
    actual=$(grep -Fc "$2" "$1" || true)
    [ "$actual" -eq "$3" ] ||
        fail "$4 (expected $3, found $actual)"
}

assert_sequence() {
    file=$1
    first=$2
    second=$3
    third=$4
    fourth=$5
    label=$6
    awk -v first="$first" -v second="$second" \
        -v third="$third" -v fourth="$fourth" '
        stage == 0 && index($0, first) > 0 { stage = 1; next }
        stage == 1 && index($0, second) > 0 { stage = 2; next }
        stage == 2 && index($0, third) > 0 { stage = 3; next }
        stage == 3 && index($0, fourth) > 0 { stage = 4 }
        END { if (stage != 4) exit 1 }
    ' "$file" || fail "$label"
}

[ -f "$MF_HEADER" ] || fail "probe header missing"
[ -f "$MF_SOURCE" ] || fail "probe implementation missing"
[ -f "$MF_NAVIGATION_SOURCE" ] || fail "native-navigation observer missing"
count_exactly "$MF_MAKEFILE" \
    "QuickReply/MFWeChatDockEligibilityProbe.m" 1 \
    "Makefile must link one Dock-eligibility probe"

contains "$MF_SOURCE" '#import "MFQuickReplyPlatform.h"' \
    "probe must import centralized platform identity"
contains "$MF_SOURCE" 'MFQuickReplyCurrentProcessMatchesPlatform(' \
    "probe must use centralized platform process identity"
contains "$MF_SOURCE" 'MFQuickReplyPlatformWeChat' \
    "probe must request exact WeChat process identity"
for obsolete in MFWeChatEligibilityProbeBundleIdentifier \
                MFWeChatEligibilityProbeVersion \
                MFWeChatEligibilityProbeBuild \
                CFBundleShortVersionString CFBundleVersion 8.0.75; do
    excludes "$MF_SOURCE" "$obsolete" \
        "probe must not retain version admission token $obsolete"
done
excludes "$MF_HEADER" 'Version-pinned' \
    "probe header must describe capability admission"
excludes "$MF_HEADER" 'versioned platform' \
    "probe header must not direct future App-version admission"
contains "$MF_SOURCE" \
    'MFWeChatEligibilityProbeContactClassName =' \
    "probe must pin the receiver class"
contains "$MF_SOURCE" '@"CContact"' \
    "the exact receiver class must be CContact"
contains "$MF_SOURCE" \
    'MFWeChatEligibilityProbeSelectorName =' \
    "probe must pin the one private selector"
contains "$MF_SOURCE" '@"isBrandContact"' \
    "the single private variable must be isBrandContact"
contains "$MF_SOURCE" '"B16@0:8"' \
    "brand getter encoding must be exact"
contains "$MF_SOURCE" \
    'MFWeChatEligibilityProbeExpectedArgumentCount = 2' \
    "brand getter argument count must be exact"
contains "$MF_SOURCE" \
    'MFWeChatEligibilityProbeExpectedImageOffset =' \
    "the inspected main-image implementation offset must be pinned"
contains "$MF_SOURCE" '0x00cb5284' \
    "the inspected isBrandContact offset must be exact"

count_exactly "$MF_SOURCE" 'NSClassFromString(' 1 \
    "only CContact may be dynamically resolved"
count_exactly "$MF_SOURCE" 'NSSelectorFromString(' 1 \
    "only isBrandContact may be dynamically resolved"
contains "$MF_SOURCE" 'class_copyMethodList(candidateClass' \
    "the direct CContact method list must own the getter"
contains "$MF_SOURCE" 'if (found != NULL)' \
    "duplicate direct methods must fail the contract"
excludes "$MF_SOURCE" 'class_getSuperclass' \
    "the brand getter must not be accepted from an inherited fallback"

assert_sequence "$MF_SOURCE" \
    'MFQuickReplyCurrentProcessMatchesPlatform(' \
    'object_getClass(conversationObject) != contactClass' \
    'MFWeChatEligibilityProbeDirectMethod(' \
    'strcmp(types, MFWeChatEligibilityProbeExpectedTypes)' \
    "host, exact receiver, direct owner, and ABI must gate the probe"
assert_sequence "$MF_SOURCE" \
    'method_getNumberOfArguments(directMethod)' \
    'dispatchImplementation != directImplementation' \
    'MFWeChatEligibilityProbeImplementationContract(' \
    'result.contractMatched = YES;' \
    "argc, dispatch identity, and image contract must precede admission"
contains "$MF_SOURCE" 'path.lastPathComponent isEqualToString:@"WeChat"' \
    "the implementation must resolve to the WeChat main image"
contains "$MF_SOURCE" \
    'address - imageBase !=' \
    "the normalized dispatch address must match the pinned image offset"
count_exactly "$MF_SOURCE" \
    '((MFWeChatIsBrandContactIMP)(void *)dispatchImplementation)' 1 \
    "isBrandContact must be invoked exactly once per admitted probe"
assert_sequence "$MF_SOURCE" \
    'MFWeChatEligibilityProbeImplementationContract(' \
    'result.contractMatched = YES;' \
    'result.privateInvocationPerformed = YES;' \
    '((MFWeChatIsBrandContactIMP)(void *)dispatchImplementation)' \
    "private invocation must occur only after the complete contract"

contains "$MF_SOURCE" \
    'result.brandEvidenceState = MFQuickReplyEvidenceStateVerified;' \
    "an admitted getter must produce typed brand evidence"
contains "$MF_SOURCE" \
    'MFQuickReplyDockEligibilityIneligible :' \
    "verified brand contacts must be excluded from the Dock"
contains "$MF_SOURCE" \
    'MFQuickReplyDockEligibilityUnknown;' \
    "the narrow probe must not globally admit a verified non-brand result"
contains "$MF_SOURCE" \
    'MFQuickReplyEvidenceStateUnsupported;' \
    "contract failures must produce Unsupported evidence"

for forbidden in \
    MSHookMessageEx method_setImplementation class_replaceMethod \
    objc_msgSend performSelector NSInvocation valueForKey object_getIvar \
    class_getInstanceVariable CContactMgr getContactByName \
    getContactDisplayName isNormalBrand isSubscriptionBrand isServiceBrand \
    getBrandContactType avatar message content sqlite WCDB FMDatabase \
    MFInterprocessBridgeCore NSUserDefaults CFPreferences NSLog; do
    excludes "$MF_SOURCE" "$forbidden" \
        "brand probe must not use forbidden surface $forbidden"
done

contains "$MF_ADAPTER" '#import "MFWeChatDockEligibilityProbe.h"' \
    "WeChat adapter must consume the isolated brand probe"
assert_sequence "$MF_NAVIGATION_SOURCE" \
    'originalReturned = YES;' \
    'if (outermost && originalReturned) {' \
    'observeNativeConversationObject:contact' \
    'navigationContextObject:navigationController' \
    "only a returned native chat navigation may reach the adapter"
assert_sequence "$MF_ADAPTER" \
    'BOOL hostMatches =' \
    'if (!hostMatches || !objectMatches || navigationContextObject == nil ||' \
    'dispatch_async(dispatch_get_main_queue()' \
    '[self ingestNativeConversationObject:strongConversationObject' \
    "only an exact verified native navigation observation may be ingested"
contains "$MF_ADAPTER" 'brandProbeResultByKey' \
    "adapter must cache per-session brand evidence"
contains "$MF_ADAPTER" \
    '[self.brandProbeResultByKey removeObjectForKey:key]' \
    "adapter must discard cached evidence with its native anchor"
contains "$MF_ADAPTER" 'if (cachedBrandValue == nil)' \
    "a cached brand result must suppress repeat private invocation"
count_exactly "$MF_ADAPTER" \
    'MFWeChatProbeDockEligibility(conversationObject)' 1 \
    "adapter must have one brand-probe call site"
# The two admission branches below are asserted semantically. A later
# read-only probe may compare the already-committed Eligible value without
# creating a third admission path, so a whole-file literal count is invalid.
assert_sequence "$MF_ADAPTER" \
    'MFQuickReplyConversationKindGroup' \
    'MFQuickReplyDockEligibilityEligible' \
    'MFQuickReplyConversationKindNonGroup' \
    'MFWeChatProbeDockEligibility(conversationObject)' \
    "groups must admit directly while non-groups require brand evidence"
assert_sequence "$MF_ADAPTER" \
    'MFQuickReplyConversationKindNonGroup' \
    'MFWeChatProbeDockEligibility(conversationObject)' \
    'brandProbeResult.brandEvidenceState ==' \
    'MFQuickReplyEvidenceStateVerified' \
    "personal-chat admission must compose verified non-group and verified brand evidence"
assert_sequence "$MF_ADAPTER" \
    'brandProbeResult.brandEvidenceState ==' \
    'eligibilityEvidenceState = MFQuickReplyEvidenceStateVerified' \
    'brandProbeResult.brandContact ?' \
    'commitDockEligibility:dockEligibility' \
    "only verified brand evidence may commit a personal-chat eligibility result"
assert_sequence "$MF_ADAPTER" \
    'brandProbeResult.brandContact ?' \
    'MFQuickReplyDockEligibilityIneligible :' \
    'MFQuickReplyDockEligibilityEligible;' \
    'commitDockEligibility:dockEligibility' \
    "verified brand contacts must be excluded and verified non-brand contacts admitted"
assert_sequence "$MF_ADAPTER" \
    'brandProbeResult.brandEvidenceState ==' \
    'MFQuickReplyEvidenceStateUnsupported' \
    'eligibilityEvidenceState =' \
    'MFQuickReplyEvidenceStateUnsupported;' \
    "unsupported brand evidence must remain fail-closed"
assert_sequence "$MF_ADAPTER" \
    'MFQuickReplyDockEligibility dockEligibility =' \
    'MFQuickReplyDockEligibilityUnknown;' \
    'if (eligibilityEvidenceState != MFQuickReplyEvidenceStateUnknown)' \
    'commitDockEligibility:dockEligibility' \
    "unknown evidence must not commit while unsupported evidence commits only Unknown eligibility"
contains "$MF_ADAPTER" \
    'expectedRevision:postKindSnapshot.revision' \
    "eligibility CAS must use the snapshot after the kind commit"
contains "$MF_ADAPTER" 'brandEvidenceState=%lu' \
    "diagnostics must report only bounded brand evidence"
contains "$MF_ADAPTER" 'brandContact=%d' \
    "diagnostics must report only the boolean brand result"
contains "$MF_ADAPTER" 'dockEligibilityEvidenceState=%lu' \
    "diagnostics must disclose the generic eligibility state"
for forbidden in \
    MFQuickReplySessionCapabilityDisplayName \
    MFQuickReplySessionCapabilityAvatar \
    MFQuickReplySessionCapabilityLatestMessageSignal; do
    excludes "$MF_ADAPTER" "$forbidden" \
        "brand package must not enable $forbidden"
done

echo "MFWeChatDockEligibilityProbeSourceTests passed"
