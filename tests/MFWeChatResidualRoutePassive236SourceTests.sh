#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_SOURCE="$MF_PROJECT_DIR/QuickReply/MFWeChatHighLevelRoutePassiveProbe.m"

fail() {
    echo "MFWeChat 236 residual passive route source test failed: $1" >&2
    exit 1
}

contains() {
    grep -Fq "$2" "$1" || fail "$3"
}

excludes() {
    if grep -Fq "$2" "$1"; then fail "$3"; fi
}

count_exactly() {
    actual=$(grep -Fc "$2" "$1" || true)
    [ "$actual" -eq "$3" ] ||
        fail "$4 (expected $3, found $actual)"
}

[ -f "$MF_SOURCE" ] || fail "shared 235/236 observer source is missing"

contains "$MF_SOURCE" \
    '@"PushLogicControllerByContact:navigationController:animated:jumpToLocationNode:"' \
    "push-short selector is missing"
contains "$MF_SOURCE" '"v44@0:8@16@24B32@36"' \
    "push-short ABI is not exact"
contains "$MF_SOURCE" 'MFWHPushShortArgumentCount = 6' \
    "push-short argument count is not exact"
contains "$MF_SOURCE" '@"push-short"' \
    "push-short observations are not independently labeled"

contains "$MF_SOURCE" \
    '@"PushLogicControllerByContact:navigationController:animated:jumpToLocationNode:reuse:extraInfo:"' \
    "push-six selector is missing"
contains "$MF_SOURCE" '"v56@0:8@16@24B32@36B44@48"' \
    "push-six ABI is not exact"
contains "$MF_SOURCE" 'MFWHPushSixArgumentCount = 8' \
    "push-six argument count is not exact"
contains "$MF_SOURCE" '@"push-six"' \
    "push-six observations are not independently labeled"

contains "$MF_SOURCE" \
    '@"PushSpecLogicControllerByContact:navigationController:"' \
    "push-spec selector is missing"
contains "$MF_SOURCE" '"v32@0:8@16@24"' \
    "push-spec ABI is not exact"
contains "$MF_SOURCE" 'MFWHPushSpecArgumentCount = 4' \
    "push-spec argument count is not exact"
contains "$MF_SOURCE" '@"push-spec"' \
    "push-spec observations are not independently labeled"

count_exactly "$MF_SOURCE" 'MSHookMessageEx(' 6 \
    "observer source must contain one declaration and exactly five hook calls"
contains "$MF_SOURCE" \
    '(IMP)MFWHPushShortHook, &pushShortReturnedOriginal);' \
    "push-short hook is not bound to its verified original"
contains "$MF_SOURCE" \
    '(IMP)MFWHPushSixHook, &pushSixReturnedOriginal);' \
    "push-six hook is not bound to its verified original"
contains "$MF_SOURCE" \
    '(IMP)MFWHPushSpecHook, &pushSpecReturnedOriginal);' \
    "push-spec hook is not bound to its verified original"
count_exactly "$MF_SOURCE" 'MFWHOriginalPushShort(' 1 \
    "push-short original must be forwarded exactly once"
count_exactly "$MF_SOURCE" 'MFWHOriginalPushSix(' 1 \
    "push-six original must be forwarded exactly once"
count_exactly "$MF_SOURCE" 'MFWHOriginalPushSpec(' 1 \
    "push-spec original must be forwarded exactly once"
contains "$MF_SOURCE" \
    'MFWHOriginalPushShort(manager, selector, contact,' \
    "push-short does not begin exact argument forwarding"
contains "$MF_SOURCE" \
    'MFWHOriginalPushSix(manager, selector, contact,' \
    "push-six does not begin exact argument forwarding"
contains "$MF_SOURCE" \
    'MFWHOriginalPushSpec(manager, selector, contact,' \
    "push-spec does not begin exact argument forwarding"

for key in animatedKnown jumpKnown reuseKnown \
           extraInfoKnown completionKnown; do
    contains "$MF_SOURCE" "$key=%d" \
        "observer does not distinguish absent parameters: $key"
done
contains "$MF_SOURCE" 'nestingDepth=%lu' \
    "residual candidates cannot be correlated with nested full-Push"
contains "$MF_SOURCE" 'routeReady=0' \
    "236 must keep production activation on HOLD"
contains "$MF_SOURCE" 'selectorInvokedByProbe=0' \
    "236 must not invoke a private selector"
contains "$MF_SOURCE" 'navigationMutated=0' \
    "236 must not mutate navigation"

for forbidden in \
    CFBundleShortVersionString CFBundleVersion 8.0.75 \
    'implementationOffset ==' 'implementationOffset !=' \
    popToRootViewController pushViewController objc_msgSend NSInvocation \
    performSelector method_invoke 'completion(' Block_copy; do
    excludes "$MF_SOURCE" "$forbidden" \
        "236 crossed a forbidden gate/invocation boundary: $forbidden"
done

echo "MFWeChat 236 residual passive route source tests passed"
