#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_STAGE_A_SOURCE="$MF_PROJECT_DIR/QuickReply/MFWeChatQuickReplyProbe.m"
MF_PROBE_HEADER="$MF_PROJECT_DIR/QuickReply/MFWeChatHighLevelRoutePassiveProbe.h"
MF_PROBE_SOURCE="$MF_PROJECT_DIR/QuickReply/MFWeChatHighLevelRoutePassiveProbe.m"
MF_MAKEFILE="$MF_PROJECT_DIR/Makefile"

fail() {
    echo "MFWeChat 235 high-level passive route source test failed: $1" >&2
    exit 1
}

contains() {
    file=$1
    needle=$2
    label=$3
    grep -Fq "$needle" "$file" || fail "$label"
}

excludes() {
    file=$1
    needle=$2
    label=$3
    if grep -Fq "$needle" "$file"; then
        fail "$label"
    fi
}

count_exactly() {
    file=$1
    needle=$2
    expected=$3
    label=$4
    actual=$(grep -Fc "$needle" "$file" || true)
    [ "$actual" -eq "$expected" ] ||
        fail "$label (expected $expected, found $actual)"
}

[ -f "$MF_PROBE_HEADER" ] || fail "235 passive route header is missing"
[ -f "$MF_PROBE_SOURCE" ] || fail "235 passive route source is missing"

count_exactly "$MF_MAKEFILE" \
    "QuickReply/MFWeChatHighLevelRoutePassiveProbe.m" 1 \
    "Makefile must link the 235 observer exactly once"
count_exactly "$MF_STAGE_A_SOURCE" \
    '#import "MFWeChatHighLevelRoutePassiveProbe.h"' 1 \
    "WeChat Stage A must import the 235 observer exactly once"
count_exactly "$MF_STAGE_A_SOURCE" \
    '[[MFWeChatHighLevelRoutePassiveProbe sharedProbe] start];' 1 \
    "WeChat Stage A must start the 235 observer exactly once"
excludes "$MF_STAGE_A_SOURCE" \
    '[[MFWeChatQuickReplyPassiveNavigationProbe sharedProbe] start];' \
    "the historical D1 observer must remain inactive while route is HOLD"

contains "$MF_PROBE_SOURCE" '#import "MFABICapabilityResolver.h"' \
    "235 must reuse the audited versionless ABI resolver"
contains "$MF_PROBE_SOURCE" '#import "MFQuickReplyPlatform.h"' \
    "235 must use centralized process admission"
contains "$MF_PROBE_SOURCE" 'MFQuickReplyCurrentProcessMatchesPlatform(' \
    "235 must recheck exact process identity"
contains "$MF_PROBE_SOURCE" 'MFQuickReplyPlatformWeChat' \
    "235 must admit only WeChat"

contains "$MF_PROBE_SOURCE" \
    '@"PushLogicControllerByContact:navigationController:animated:jumpToLocationNode:reuse:extraInfo:completion:"' \
    "235 must observe the exact full-Push candidate"
contains "$MF_PROBE_SOURCE" '"v64@0:8@16@24B32@36B44@48@?56"' \
    "full-Push ABI must be exact"
contains "$MF_PROBE_SOURCE" \
    '@"OpenMsgWindowByContact:jumpToLocationNode:reuse:extraInfo:completion:"' \
    "235 must observe the exact OpenMsgWindow candidate"
contains "$MF_PROBE_SOURCE" '"v52@0:8@16@24B32@36@?44"' \
    "OpenMsgWindow ABI must be exact"
contains "$MF_PROBE_SOURCE" '@"MMMsgLogicManager"' \
    "both route candidates must retain the exact direct owner"
contains "$MF_PROBE_SOURCE" '@"WeChat"' \
    "both route candidates must retain the exact implementation image"
contains "$MF_PROBE_SOURCE" 'MFABICapabilityResolve(' \
    "candidate admission must use the versionless resolver"
contains "$MF_PROBE_SOURCE" 'offsetDiagnosticOnly' \
    "install diagnostics must state that offsets are diagnostic only"
for forbidden in \
    CFBundleShortVersionString CFBundleVersion 8.0.75 \
    'offset == diagnosticOffset' 'offset != diagnosticOffset' \
    'implementationOffset ==' 'implementationOffset !='; do
    excludes "$MF_PROBE_SOURCE" "$forbidden" \
        "235 retained a forbidden version/offset gate: $forbidden"
done

count_exactly "$MF_PROBE_SOURCE" 'MSHookMessageEx(' 6 \
    "observer source must contain one declaration and exactly five hook calls"
contains "$MF_PROBE_SOURCE" \
    '(IMP)MFWHPushHook, &pushReturnedOriginal);' \
    "full-Push hook is not bound to its verified original"
contains "$MF_PROBE_SOURCE" \
    '(IMP)MFWHOpenHook, &openReturnedOriginal);' \
    "OpenMsgWindow hook is not bound to its verified original"
count_exactly "$MF_PROBE_SOURCE" 'MFWHOriginalPush(' 1 \
    "full-Push original must be forwarded exactly once"
count_exactly "$MF_PROBE_SOURCE" 'MFWHOriginalOpen(' 1 \
    "OpenMsgWindow original must be forwarded exactly once"
contains "$MF_PROBE_SOURCE" \
    'MFWHOriginalPush(manager, selector, contact, navigationController,' \
    "full-Push forwarding must begin with the untouched arguments"
contains "$MF_PROBE_SOURCE" \
    'MFWHOriginalOpen(manager, selector, contact, jumpNode, reuse,' \
    "OpenMsgWindow forwarding must begin with the untouched arguments"
for forbidden in \
    'completion(' Block_copy imp_implementationWithBlock \
    objc_msgSend NSInvocation performSelector method_invoke \
    pushViewController popViewController popToRootViewController \
    presentViewController dismissViewController SetActiveSession \
    MFWeChatConversationAdapter MFWeChatExistingSurfaceConnector \
    MFWeChatOneShotActivationProbe; do
    excludes "$MF_PROBE_SOURCE" "$forbidden" \
        "235 observer crossed an invocation/navigation boundary: $forbidden"
done

contains "$MF_PROBE_SOURCE" 'routeReady=0' \
    "235 logs must keep route activation on HOLD"
contains "$MF_PROBE_SOURCE" 'selectorInvokedByProbe=0' \
    "235 must state that only WeChat invokes the observed selectors"
contains "$MF_PROBE_SOURCE" 'navigationMutated=0' \
    "235 must state that no navigation mutation is performed"
contains "$MF_PROBE_SOURCE" 'identityLogged=0' \
    "235 must not log conversation identity"
contains "$MF_PROBE_SOURCE" 'contentCaptured=0' \
    "235 must not capture message content"
contains "$MF_PROBE_SOURCE" 'MFWHMaximumInvocationCount = 64' \
    "235 observations must be bounded"
contains "$MF_PROBE_SOURCE" 'MFWHSettledDelay = 0.45' \
    "235 must take one bounded settled UI sample"
contains "$MF_PROBE_SOURCE" 'navigation.isViewLoaded ?' \
    "235 must not force a navigation view load"
excludes "$MF_PROBE_SOURCE" '%p' \
    "235 must not log raw object addresses"
for raw in \
    'contact=%@' 'manager=%@' 'navigation=%@' 'jump=%@' \
    'extraInfo=%@' 'completion=%@' 'username=%@' 'nickname=%@' \
    'message=%@' 'content=%@'; do
    excludes "$MF_PROBE_SOURCE" "$raw" \
        "235 log contains a raw private value: $raw"
done

echo "MFWeChat 235 high-level passive route source tests passed"
