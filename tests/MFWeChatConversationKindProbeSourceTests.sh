#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_HEADER="$MF_PROJECT_DIR/QuickReply/MFWeChatConversationKindProbe.h"
MF_SOURCE="$MF_PROJECT_DIR/QuickReply/MFWeChatConversationKindProbe.m"
MF_ADAPTER="$MF_PROJECT_DIR/QuickReply/MFWeChatConversationAdapter.m"
MF_MAKEFILE="$MF_PROJECT_DIR/Makefile"

fail() {
    echo "MFWeChat conversation-kind probe source test failed: $1" >&2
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

[ -f "$MF_HEADER" ] || fail "kind-probe header missing"
[ -f "$MF_SOURCE" ] || fail "kind-probe implementation missing"
count_exactly "$MF_MAKEFILE" \
    "QuickReply/MFWeChatConversationKindProbe.m" 1 \
    "Makefile must link one kind probe"

contains "$MF_SOURCE" '#import "MFQuickReplyPlatform.h"' \
    "kind probe must import centralized platform identity"
contains "$MF_SOURCE" 'MFQuickReplyCurrentProcessMatchesPlatform(' \
    "kind probe must use centralized platform process identity"
contains "$MF_SOURCE" 'MFQuickReplyPlatformWeChat' \
    "kind probe must request exact WeChat process identity"
for obsolete in MFWeChatKindProbeBundleIdentifier \
                MFWeChatKindProbeVersion MFWeChatKindProbeBuild \
                CFBundleShortVersionString CFBundleVersion 8.0.75; do
    excludes "$MF_SOURCE" "$obsolete" \
        "kind probe must not retain version admission token $obsolete"
done
excludes "$MF_HEADER" 'Version-pinned' \
    "kind-probe header must describe capability admission"
contains "$MF_SOURCE" \
    'MFWeChatKindProbeContactClassName = @"CContact"' \
    "receiver class must be exact"
contains "$MF_SOURCE" \
    'MFWeChatKindProbeBaseClassName = @"CBaseContact"' \
    "direct method owner must be exact"
contains "$MF_SOURCE" \
    'MFWeChatKindProbeSelectorName = @"isChatroom"' \
    "the single private variable must be isChatroom"
contains "$MF_SOURCE" \
    'MFWeChatKindProbeOpenIMSelectorName =' \
    "the verified isChatroom fallback must be gated"
contains "$MF_SOURCE" '@"isOpenIMChatroom"' \
    "the exact OpenIM fallback selector must be pinned"
contains "$MF_SOURCE" 'MFWeChatKindProbeKernelClassName = @"MMKernelUtil"' \
    "the final OpenIM helper owner must be pinned"
contains "$MF_SOURCE" '@"IsOpenIMChatRoom:"' \
    "the final OpenIM helper selector must be pinned"
contains "$MF_SOURCE" '"B24@0:8@16"' \
    "the class helper encoding must be exact"
contains "$MF_SOURCE" \
    'MFWeChatKindProbeKernelExpectedArgumentCount = 3' \
    "the class helper argument count must be exact"
contains "$MF_SOURCE" '"B16@0:8"' \
    "BOOL getter encoding must be exact"
contains "$MF_SOURCE" \
    'MFWeChatKindProbeExpectedArgumentCount = 2' \
    "getter argument count must be exact"
count_exactly "$MF_SOURCE" 'NSClassFromString(' 3 \
    "only CContact, CBaseContact, and MMKernelUtil may be resolved"
count_exactly "$MF_SOURCE" 'NSSelectorFromString(' 3 \
    "only the verified kind dispatch chain may be resolved"

assert_sequence "$MF_SOURCE" \
    'MFQuickReplyCurrentProcessMatchesPlatform(' \
    'object_getClass(conversationObject) != contactClass' \
    'MFWeChatKindProbeDirectMethod(baseClass, selector)' \
    'strcmp(types, MFWeChatKindProbeExpectedTypes)' \
    "host, receiver, owner, and ABI must precede dispatch admission"
assert_sequence "$MF_SOURCE" \
    'MFWeChatKindProbeDirectMethod(contactClass, selector)' \
    'method_getNumberOfArguments(baseMethod)' \
    'dispatchImplementation != baseImplementation' \
    'isEqualToString:@"WeChat"' \
    "override, argument count, IMP identity, and image must all gate invocation"
assert_sequence "$MF_SOURCE" \
    'isEqualToString:@"WeChat"' \
    'Method openIMMethod = MFWeChatKindProbeDirectMethod(' \
    'openIMDispatchImplementation != openIMBaseImplementation' \
    'openIMDispatchImage isEqualToString:@"WeChat"' \
    "the OpenIM fallback owner, dispatch IMP, and image must also be gated"
assert_sequence "$MF_SOURCE" \
    'openIMDispatchImage isEqualToString:@"WeChat"' \
    'Method kernelMethod = MFWeChatKindProbeDirectMethod(' \
    'kernelDispatchImplementation != kernelMethodImplementation' \
    'kernelDispatchImage isEqualToString:@"WeChat"' \
    "the final class helper ABI, dispatch IMP, and image must be gated"
assert_sequence "$MF_SOURCE" \
    'kernelDispatchImage isEqualToString:@"WeChat"' \
    'result.contractMatched = YES;' \
    'result.privateInvocationPerformed = YES;' \
    '((MFWeChatIsChatroomIMP)(void *)dispatchImplementation)' \
    "the private getter may run only after the complete runtime contract"
count_exactly "$MF_SOURCE" \
    '((MFWeChatIsChatroomIMP)(void *)dispatchImplementation)' 1 \
    "isChatroom must be invoked at most once per probe call"
excludes "$MF_SOURCE" \
    '((MFWeChatIsChatroomIMP)(void *)openIMDispatchImplementation)' \
    "the fallback is verified but must not be invoked independently"
excludes "$MF_SOURCE" \
    '((MFWeChatIsChatroomIMP)(void *)kernelDispatchImplementation)' \
    "the final helper is verified but must not be invoked independently"

for forbidden in \
    MSHookMessageEx method_setImplementation class_replaceMethod \
    objc_msgSend performSelector NSInvocation valueForKey object_getIvar \
    class_getInstanceVariable getContactByName getContactDisplayName \
    avatar message content sqlite WCDB FMDatabase MFInterprocessBridgeCore \
    NSUserDefaults CFPreferences NSLog; do
    excludes "$MF_SOURCE" "$forbidden" \
        "kind probe must not use forbidden surface $forbidden"
done

assert_sequence "$MF_ADAPTER" \
    'applyObservation:observation' \
    'result.record.conversationKindEvidenceState' \
    'MFWeChatProbeConversationKind(conversationObject)' \
    'commitConversationKind:kindResult.conversationKind' \
    "kind probe must consume only an admitted observed contact"
contains "$MF_ADAPTER" 'kindPrivateInvocation=%d' \
    "diagnostics must disclose whether the private getter ran"
contains "$MF_ADAPTER" 'kindEvidenceState=%lu' \
    "diagnostics must report only the bounded evidence state"
contains "$MF_ADAPTER" 'conversationKind=%lu' \
    "diagnostics must report only the numeric group/non-group result"
for forbidden in \
    MFQuickReplySessionCapabilityDisplayName \
    MFQuickReplySessionCapabilityAvatar \
    MFQuickReplySessionCapabilityLatestMessageSignal; do
    excludes "$MF_ADAPTER" "$forbidden" \
        "the kind package must not enable $forbidden"
done

echo "MFWeChatConversationKindProbeSourceTests passed"
