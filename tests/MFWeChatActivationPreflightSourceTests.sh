#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_STAGE_A_SOURCE="$MF_PROJECT_DIR/QuickReply/MFWeChatQuickReplyProbe.m"
MF_PASSIVE_SOURCE="$MF_PROJECT_DIR/QuickReply/MFWeChatQuickReplyPassiveNavigationProbe.m"
MF_ARCHITECTURE="$MF_PROJECT_DIR/docs/PROJECT.md"

fail() {
    echo "MFWeChat activation-preflight source test failed: $1" >&2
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

assert_preflight_log_keys_are_allowlisted() {
    file=$1
    awk '
        BEGIN {
            split("event phase sequence delayMilliseconds managerPresent managerAlive contactPresent contactAlive navigationPresent navigationAlive jumpPresent jumpAlive extraInfoPresent extraInfoAlive completionPresent completionClass completionLifetimeObserved completionCopied completionInvoked maximum bounded observerOnly privateInvocation fieldRead parameterContentsRead contentCaptured parameterReuseAuthorized navigationMutated", keys, " ")
            for (i in keys) allowed[keys[i]] = 1
        }
        /quick-reply-activation-preflight event=/ {
            found += 1
            count = split($0, fields, " ")
            for (i = 1; i <= count; i += 1) {
                equals = index(fields[i], "=")
                if (equals == 0) continue
                key = substr(fields[i], 1, equals - 1)
                gsub(/^[^A-Za-z]+/, "", key)
                if (!allowed[key]) exit 1
            }
        }
        END { if (found != 2) exit 1 }
    ' "$file" || fail \
        "activation-preflight logs must contain only approved metadata fields"
}

[ -f "$MF_STAGE_A_SOURCE" ] || fail "Stage-A source is missing"
[ -f "$MF_PASSIVE_SOURCE" ] || fail "passive-navigation source is missing"
[ -f "$MF_ARCHITECTURE" ] || fail "project architecture document is missing"

# The architecture contract is the source of truth: exact internal identity
# may remain in the protected data layer, but UI and message-content paths stay
# stopped. Real Dock activation uses bounded command/ACK + connector behavior.
contains "$MF_ARCHITECTURE" \
    'nickname/internalUsername 只通过 authenticated rebind 进入 SpringBoard 受保护数据层，当前 UI snapshot 不包含也不展示这些字段；正文路径不接入' \
    "architecture must keep protected identity out of UI and message paths"
contains "$MF_ARCHITECTURE" \
    'Dock 点击只发送 opaque handle，激活走独立 command/ACK 与 ExistingSurfaceConnector' \
    "architecture must route real Dock activation through the bounded connector"
contains "$MF_ARCHITECTURE" \
    'completion 当前实证为' \
    "architecture must forbid treating the observed stack block as reusable"
contains "$MF_ARCHITECTURE" \
    'parameterReuseAuthorized=0' \
    "architecture must keep D0 parameter reuse unauthorized"

# Candidate routes are inventory-only. Runtime scanning records exact ABI,
# owner and implementation image; it never invokes any candidate selector.
for selector in \
    'PushLogicControllerByContact:navigationController:animated:jumpToLocationNode:' \
    'PushLogicControllerByContact:navigationController:animated:jumpToLocationNode:reuse:extraInfo:' \
    'PushLogicControllerByContact:navigationController:animated:jumpToLocationNode:reuse:extraInfo:completion:' \
    'PushSpecLogicControllerByContact:navigationController:' \
    'OpenMsgWindowByContact:jumpToLocationNode:reuse:extraInfo:completion:'
do
    count_exactly "$MF_STAGE_A_SOURCE" "@\"$selector\"" 1 \
        "each native activation candidate must be inventoried exactly once: $selector"
done
contains "$MF_STAGE_A_SOURCE" 'class_getInstanceMethod' \
    "candidate inventory must inspect instance methods"
contains "$MF_STAGE_A_SOURCE" 'class_getClassMethod' \
    "candidate inventory must detect an unexpected class-method surface"
contains "$MF_STAGE_A_SOURCE" 'method_getTypeEncoding' \
    "candidate inventory must record complete ABI types"
contains "$MF_STAGE_A_SOURCE" 'method_getNumberOfArguments' \
    "candidate inventory must record ABI argument count"
contains "$MF_STAGE_A_SOURCE" 'ownerRuntimeClass' \
    "candidate inventory must record the direct runtime owner"
contains "$MF_STAGE_A_SOURCE" 'implementationImage' \
    "candidate inventory must record the current IMP image"
for forbidden in \
    objc_msgSend \
    method_invoke \
    performSelector \
    NSInvocation \
    MSHookMessageEx
do
    excludes "$MF_STAGE_A_SOURCE" "$forbidden" \
        "candidate inventory must never invoke or hook private behavior: $forbidden"
done

# Parameter lifetime is sampled only after the unchanged native call returned,
# on main, for eight outer events. It is not an activation attempt.
contains "$MF_PASSIVE_SOURCE" \
    'MFQRMaximumActivationPreflightEventCount = 8' \
    "parameter-lifetime observations need a hard maximum"
contains "$MF_PASSIVE_SOURCE" \
    'static _Atomic(BOOL) MFQRActivationPreflightSuppressionLogged = NO' \
    "preflight suppression must be process-wide and atomic"
assert_sequence "$MF_PASSIVE_SOURCE" \
    'MFQRNavigationDepth -= 1;' \
    'if (outermost && originalReturned && mainThread) {' \
    'MFQRScheduleActivationPreflightObservation(' \
    'if (shouldObserve) {' \
    "preflight scheduling must follow successful native return and precede only diagnostics"
assert_sequence "$MF_PASSIVE_SOURCE" \
    'if (!NSThread.isMainThread) {' \
    'sequence > MFQRMaximumActivationPreflightEventCount' \
    'MFQRActivationPreflightSuppressionLogged' \
    'return;' \
    "off-main and over-budget preflight must fail closed"
contains "$MF_PASSIVE_SOURCE" \
    'atomic_exchange_explicit(' \
    "the over-budget diagnostic may be emitted only once"
contains "$MF_PASSIVE_SOURCE" \
    'MFQRSettledObservationDelay * NSEC_PER_SEC' \
    "weak lifetime must be sampled at the settled boundary"
contains "$MF_PASSIVE_SOURCE" 'dispatch_get_main_queue(), ^{' \
    "settled weak lifetime must run on main"

# Only ordinary Objective-C parameters are observed weakly. The actual
# completion is a stack block in device evidence, so it is neither retained,
# copied, weak-referenced nor invoked.
for weak_parameter in \
    '__weak id weakManager = manager;' \
    '__weak id weakContact = contact;' \
    '__weak id weakNavigationController = navigationController;' \
    '__weak id weakJumpNode = jumpNode;' \
    '__weak id weakExtraInfo = extraInfo;'
do
    contains "$MF_PASSIVE_SOURCE" "$weak_parameter" \
        "preflight must weak-observe without extending host lifetime: $weak_parameter"
done
excludes "$MF_PASSIVE_SOURCE" '__weak id weakCompletion' \
    "the observed stack completion must not be weak-referenced"
excludes "$MF_PASSIVE_SOURCE" 'Block_copy' \
    "the observed completion must not be copied"
excludes "$MF_PASSIVE_SOURCE" 'completion(' \
    "the observed completion must never be invoked"
contains "$MF_PASSIVE_SOURCE" 'completionLifetimeObserved=0' \
    "the log must state that completion lifetime was not sampled"
contains "$MF_PASSIVE_SOURCE" 'completionCopied=0 completionInvoked=0' \
    "the log must state the completion boundary explicitly"

# Logs are presence/liveness/class only. D0 never authorizes parameter reuse,
# reads contents, mutates navigation, or exports data across process boundaries.
assert_preflight_log_keys_are_allowlisted "$MF_PASSIVE_SOURCE"
contains "$MF_PASSIVE_SOURCE" 'parameterReuseAuthorized=0' \
    "object survival must never be presented as parameter reuse authority"
excludes "$MF_PASSIVE_SOURCE" 'parameterReuseAuthorized=1' \
    "D0 must never authorize active invocation"
contains "$MF_PASSIVE_SOURCE" 'parameterContentsRead=0' \
    "preflight must declare that parameter contents were not read"
contains "$MF_PASSIVE_SOURCE" 'privateInvocation=0' \
    "preflight must declare that no private method was called"
contains "$MF_PASSIVE_SOURCE" 'navigationMutated=0' \
    "preflight must declare that navigation was unchanged"
excludes "$MF_PASSIVE_SOURCE" '%p' \
    "preflight must not expose raw pointers"
for forbidden in \
    valueForKey: \
    object_getIvar \
    dictionaryWithContentsOfFile \
    sqlite3_ \
    WCDB \
    MFBridgeTransport \
    CFMessagePort \
    xpc_connection \
    NSURLSession
do
    excludes "$MF_PASSIVE_SOURCE" "$forbidden" \
        "preflight crossed a data or process boundary: $forbidden"
done

echo "MFWeChat activation-preflight source tests passed"
