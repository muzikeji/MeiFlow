#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_STAGE_A_SOURCE="$MF_PROJECT_DIR/QuickReply/MFWeChatQuickReplyProbe.m"
MF_PROBE_HEADER="$MF_PROJECT_DIR/QuickReply/MFWeChatQuickReplyPassiveNavigationProbe.h"
MF_PROBE_SOURCE="$MF_PROJECT_DIR/QuickReply/MFWeChatQuickReplyPassiveNavigationProbe.m"
MF_MAKEFILE="$MF_PROJECT_DIR/Makefile"

fail() {
    echo "MFWeChat passive-navigation probe source test failed: $1" >&2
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

assert_original_call_forwards_exact_arguments() {
    file=$1
    awk '
        index($0, "original(manager,") > 0 {
            if (found) exit 1
            found = 1
            inside = 1
        }
        inside { invocation = invocation $0 }
        inside && index($0, ");") > 0 {
            inside = 0
            gsub(/[[:space:]]/, "", invocation)
        }
        END {
            expected = "original(manager,selector,contact,navigationController,animated,jumpNode,reuse,extraInfo,completion);"
            if (!found || inside || invocation != expected) exit 1
        }
    ' "$file" || fail \
        "hook must call the verified original once with every argument unchanged"
}

assert_tls_reset_is_first_finally_statement() {
    file=$1
    awk '
        index($0, "original(manager,") > 0 {
            original_found = 1
        }
        original_found && index($0, "} @finally {") > 0 {
            finally_found = 1
            awaiting_statement = 1
            next
        }
        awaiting_statement && $0 ~ /^[[:space:]]*$/ { next }
        awaiting_statement {
            if (index($0, "MFQRNavigationDepth -= 1;") == 0) exit 1
            reset_first = 1
            awaiting_statement = 0
        }
        END {
            if (!original_found || !finally_found || !reset_first) exit 1
        }
    ' "$file" || fail \
        "TLS depth reset must be the first, non-throwing outer-finally statement"
}

assert_original_exception_is_not_caught() {
    file=$1
    awk '
        index($0, "original(manager,") > 0 {
            inside = 1
            found = 1
        }
        inside && index($0, "@catch") > 0 { exit 1 }
        inside && index($0, "} @finally {") > 0 {
            finally_found = 1
            inside = 0
        }
        END { if (!found || !finally_found) exit 1 }
    ' "$file" || fail \
        "the original exception must propagate into a catch-free outer finally"
}

assert_hook_has_no_control_transfer() {
    file=$1
    awk '
        index($0, "void MFQRHookPushLogicController(") > 0 {
            inside = 1
            found = 1
        }
        inside && $0 ~ /^[[:space:]]*(return|break|continue)([[:space:]]|;)/ {
            exit 1
        }
        inside && /^}/ {
            completed = 1
            inside = 0
        }
        END { if (!found || !completed) exit 1 }
    ' "$file" || fail \
        "hook must not return/break/continue from the original-finally path"
}

assert_native_navigation_log_keys_are_allowlisted() {
    file=$1
    awk '
        BEGIN {
            split("event phase sequence main managerClass managerToken contactClass contactToken navigationClass navigationToken animated jumpPresent jumpClass reuse extraInfoPresent extraInfoClass completionPresent completionClass stackCount topClass topToken windowClass windowToken sceneClass sceneToken originalReturned diagnosticActivation callerEvidenceIncluded callerResolved callerImage callerImageMatchesHost callerReturnOffset callerCandidateCallOffset callerCandidateOffsetValid observerOnly fieldRead contentCaptured", keys, " ")
            for (i in keys) allowed[keys[i]] = 1
        }
        index($0, "event=native-navigation") > 0 {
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
        "native-navigation logs must contain only approved metadata fields"
}

[ -f "$MF_PROBE_HEADER" ] || fail "passive-navigation header is missing"
[ -f "$MF_PROBE_SOURCE" ] || fail "passive-navigation source is missing"

# The historical D1 observer remains linked because frozen legacy connectors
# still reference its fail-closed admission API. 235 must not start it: the
# independent versionless observer owns passive high-level route evidence.
count_exactly "$MF_MAKEFILE" \
    "QuickReply/MFWeChatQuickReplyPassiveNavigationProbe.m" 1 \
    "Makefile must link one passive-navigation implementation"
count_exactly "$MF_STAGE_A_SOURCE" \
    '#import "MFWeChatQuickReplyPassiveNavigationProbe.h"' 0 \
    "Stage A must not import the historical D1 observer"
count_exactly "$MF_STAGE_A_SOURCE" \
    '[[MFWeChatQuickReplyPassiveNavigationProbe sharedProbe] start];' 0 \
    "Stage A must not start the historical D1 observer"

# Host admission is exact and independently rechecked before any hook work.
contains "$MF_PROBE_SOURCE" '#import "MFQuickReplyPlatform.h"' \
    "passive probe must import centralized platform identity"
contains "$MF_PROBE_SOURCE" 'MFQuickReplyCurrentProcessMatchesPlatform(' \
    "passive probe must use centralized platform process identity"
contains "$MF_PROBE_SOURCE" 'MFQuickReplyPlatformWeChat' \
    "passive probe must request exact WeChat process identity"
for obsolete in MFQRWeChatBundleIdentifier MFQRWeChatVersion \
                MFQRWeChatBuild CFBundleShortVersionString CFBundleVersion \
                8.0.75; do
    excludes "$MF_PROBE_SOURCE" "$obsolete" \
        "passive probe must not retain version admission token $obsolete"
done
assert_sequence "$MF_PROBE_SOURCE" \
    '- (void)start {' \
    'MFQuickReplyCurrentProcessMatchesPlatform(' \
    'MFQuickReplyPlatformWeChat)) {' \
    'event=install-rejected reason=host-process-mismatch' \
    "centralized process identity must gate Stage-B startup"
assert_sequence "$MF_PROBE_SOURCE" \
    'MFQuickReplyPlatformWeChat)) {' \
    'event=install-rejected reason=host-process-mismatch' \
    'return;' \
    '[weakSelf installHookIfContractMatchesAttempt:0];' \
    "a host mismatch must return before hook installation is scheduled"
contains "$MF_PROBE_SOURCE" \
    'MFQRHookInstallationMaximumAttempts = 12' \
    "cold-start hook readiness must use a bounded retry budget"
contains "$MF_PROBE_SOURCE" \
    'MFQRHookInstallationRetryDelay = 0.2' \
    "cold-start hook readiness must use the audited short retry interval"
excludes "$MF_PROBE_SOURCE" 'MFQRHookInstallationDelay = 5.0' \
    "the obsolete fixed five-second hook delay must not return"

# The sole private target is pinned by class, selector, complete ABI, direct
# method owner, and implementation image.  Every check precedes MSHook.
contains "$MF_PROBE_SOURCE" \
    'MFQRLogicManagerClassName = @"MMMsgLogicManager"' \
    "target class must be exact"
contains "$MF_PROBE_SOURCE" \
    '@"PushLogicControllerByContact:navigationController:animated:jumpToLocationNode:reuse:extraInfo:completion:"' \
    "target selector must be exact"
contains "$MF_PROBE_SOURCE" \
    '"v64@0:8@16@24B32@36B44@48@?56"' \
    "target ABI encoding must be exact"
contains "$MF_PROBE_SOURCE" \
    'MFQRPushExpectedArgumentCount = 9' \
    "target ABI argument count must be exact"
count_exactly "$MF_PROBE_SOURCE" "NSClassFromString(" 2 \
    "the exact private class may be resolved only for install and D1 revalidation"
count_exactly "$MF_PROBE_SOURCE" "NSSelectorFromString(" 2 \
    "the exact private selector may be resolved only for install and D1 revalidation"
contains "$MF_PROBE_SOURCE" \
    'strcmp(types, MFQRPushExpectedTypes) == 0' \
    "full ABI types must gate the hook"
contains "$MF_PROBE_SOURCE" \
    'method_getNumberOfArguments(method) ==' \
    "ABI argument count must gate the hook"
contains "$MF_PROBE_SOURCE" 'owner == targetClass' \
    "inherited or category-owned implementations must be rejected"
contains "$MF_PROBE_SOURCE" \
    '[implementationImage isEqualToString:@"WeChat"]' \
    "implementation must belong to the WeChat image"
assert_sequence "$MF_PROBE_SOURCE" \
    'BOOL contractMatches =' \
    'if (!contractMatches) {' \
    'return;' \
    'atomic_store_explicit(' \
    "the complete runtime contract must reject before original preseed"
assert_sequence "$MF_PROBE_SOURCE" \
    'atomic_store_explicit(' \
    '&MFQROriginalPushLogicController,' \
    '(MFQRPushLogicControllerIMP)(void *)implementation,' \
    'memory_order_release);' \
    "verified original preseed must publish with release ordering"
assert_sequence "$MF_PROBE_SOURCE" \
    'memory_order_release);' \
    'IMP originalImplementation = NULL;' \
    'MSHookMessageEx(targetClass,' \
    '&originalImplementation);' \
    "verified original must be preseeded before the one hook is published"
assert_sequence "$MF_PROBE_SOURCE" \
    '&originalImplementation);' \
    'if (originalImplementation != NULL) {' \
    '&MFQROriginalPushLogicController,' \
    'Method installedMethod = class_getInstanceMethod(targetClass, selector);' \
    "a missing hook out-parameter must not erase the verified preseed"
count_exactly "$MF_PROBE_SOURCE" "MSHookMessageEx(targetClass," 1 \
    "the exact selector may be hooked only once"
count_exactly "$MF_PROBE_SOURCE" \
    "(IMP)MFQRHookPushLogicController" 3 \
    "the hook IMP may appear only in installation, post-install verification, and current D1 revalidation"

# The hook is a transparent observer: original is called exactly once with the
# untouched selector/arguments, and completion is neither wrapped nor invoked.
contains "$MF_PROBE_SOURCE" \
    'static _Atomic(MFQRPushLogicControllerIMP)' \
    "original forwarding pointer must be atomic"
assert_sequence "$MF_PROBE_SOURCE" \
    'MFQRPushLogicControllerIMP original = atomic_load_explicit(' \
    '&MFQROriginalPushLogicController,' \
    'memory_order_acquire);' \
    'original(manager,' \
    "hook must acquire the published original before forwarding"
count_exactly "$MF_PROBE_SOURCE" "original(manager," 1 \
    "verified original must be called exactly once"
assert_original_call_forwards_exact_arguments "$MF_PROBE_SOURCE"
excludes "$MF_PROBE_SOURCE" "completion =" \
    "completion must not be replaced"
excludes "$MF_PROBE_SOURCE" "completion(" \
    "completion must not be invoked by the observer"
excludes "$MF_PROBE_SOURCE" "Block_copy" \
    "completion must not be copied/wrapped"
excludes "$MF_PROBE_SOURCE" "imp_implementationWithBlock" \
    "block-backed private method replacement is forbidden"

# No active navigation, message mutation, second WeChat selector, dynamic
# invocation, swizzle, getter, KVC/ivar, database, or content path is legal.
for forbidden in \
    pushViewController \
    popViewController \
    presentViewController \
    dismissViewController \
    openURL \
    openBundleIdentifier \
    SetActiveSession \
    sendMessage \
    SendMessage \
    SendMsg \
    AddMsg \
    addMsg \
    objc_msgSend \
    method_invoke \
    performSelector \
    NSInvocation \
    sel_registerName \
    method_setImplementation \
    method_exchangeImplementations \
    class_replaceMethod \
    class_addMethod \
    MSHookFunction \
    valueForKey: \
    valueForKeyPath: \
    object_getIvar \
    class_getInstanceVariable \
    ivar_getOffset \
    sqlite3_ \
    WCDB \
    FMDatabase \
    MMDB \
    NSPersistentStore \
    NSManagedObjectContext \
    GetSession \
    getContact \
    GetMsg \
    m_nsContent \
    messageContent \
    msgContent \
    contentText \
    conversationIdentifier \
    description \
    debugDescription
do
    excludes "$MF_PROBE_SOURCE" "$forbidden" \
        "passive observer crossed a forbidden behavior/data boundary: $forbidden"
done

# Hook-event diagnostics contain only class names, randomized bounded opaque
# tokens, booleans/presence, phase/sequence, and UIKit stack metadata.
assert_native_navigation_log_keys_are_allowlisted "$MF_PROBE_SOURCE"
excludes "$MF_PROBE_SOURCE" "%p" \
    "logs/tokens must never expose a raw pointer"
for raw_field in \
    'manager=%@' \
    'contact=%@' \
    'navigation=%@' \
    'jump=%@' \
    'extraInfo=%@' \
    'completion=%@' \
    'message=%@' \
    'content=%@'
do
    excludes "$MF_PROBE_SOURCE" "$raw_field" \
        "native-navigation logs contain a raw object/content field: $raw_field"
done
contains "$MF_PROBE_SOURCE" "NSPointerFunctionsWeakMemory" \
    "opaque-token map must not retain observed host objects"
contains "$MF_PROBE_SOURCE" \
    "NSPointerFunctionsObjectPointerPersonality" \
    "opaque-token identity must not invoke host equality/hash behavior"
contains "$MF_PROBE_SOURCE" 'arc4random()' \
    "opaque tokens need a per-process random prefix"
contains "$MF_PROBE_SOURCE" 'MFQRMaximumObjectTokenCount = 256' \
    "opaque-token allocation must be bounded"
assert_sequence "$MF_PROBE_SOURCE" \
    'os_unfair_lock_lock(&MFQRObjectTokenLock);' \
    '@try {' \
    '} @finally {' \
    'os_unfair_lock_unlock(&MFQRObjectTokenLock);' \
    "token-map exceptions must never leak the lock into the host call path"
contains "$MF_PROBE_SOURCE" "observerOnly=1 fieldRead=0 contentCaptured=0" \
    "navigation observations must declare their privacy contract"

# Stage-C records only the immediate native call site.  It strips the return
# address, converts it to ASLR-independent image-relative offsets, and never
# emits a raw PC or a full stack.
contains "$MF_PROBE_SOURCE" '__builtin_extract_return_addr(' \
    "arm64e caller evidence must strip/authenticate the return address"
contains "$MF_PROBE_SOURCE" '__builtin_return_address(0)' \
    "caller evidence must be limited to the immediate call site"
contains "$MF_PROBE_SOURCE" 'static __attribute__((noinline)) void MFQRHookPushLogicController(' \
    "the exact hook needs a stable immediate-caller frame"
contains "$MF_PROBE_SOURCE" 'dladdr(callerReturnAddress, &callerInfo)' \
    "caller evidence must resolve only its containing image"
contains "$MF_PROBE_SOURCE" 'imagePath.lastPathComponent' \
    "caller diagnostics must reduce image identity to its basename"
contains "$MF_PROBE_SOURCE" \
    'returnAddress - (uintptr_t)callerInfo.dli_fbase' \
    "caller address must be normalized against the image base"
contains "$MF_PROBE_SOURCE" \
    '@"candidateCallOffset": @(candidateOffsetValid ?' \
    "arm64 call-site offset must be derived from the return offset"
contains "$MF_PROBE_SOURCE" \
    '@"imageMatchesHost": @([imageName isEqualToString:@"WeChat"])' \
    "caller evidence must distinguish the exact host image from foreign chains"
contains "$MF_PROBE_SOURCE" 'callerImageMatchesHost=%d' \
    "caller logs must expose the exact-host-image admission fact"
contains "$MF_PROBE_SOURCE" 'callerReturnOffset=0x%llx' \
    "relative caller-return offset must be diagnostic-visible"
contains "$MF_PROBE_SOURCE" 'callerCandidateCallOffset=0x%llx' \
    "unverified caller-instruction candidate must be labeled accurately"
contains "$MF_PROBE_SOURCE" 'callerCandidateOffsetValid=%d' \
    "caller logs must expose whether subtracting one arm64 instruction was valid"
contains "$MF_PROBE_SOURCE" 'MFQRMaximumCallerEvidenceCount = 3' \
    "immediate-caller capture must stop after three outer events"
for forbidden in \
    backtrace \
    callStackSymbols \
    callStackReturnAddresses \
    thread_get_state \
    dli_sname \
    '__builtin_return_address(1)'
do
    excludes "$MF_PROBE_SOURCE" "$forbidden" \
        "Stage-C must not expand the single caller into a stack trace: $forbidden"
done
count_exactly "$MF_PROBE_SOURCE" 'ptrauth_strip((const void *)implementation,' 2 \
    "PAC stripping may be used only by the two exact IMP image/offset helpers"
contains "$MF_PROBE_SOURCE" 'ptrauth_key_function_pointer' \
    "IMP admission must strip PAC with the function-pointer key"
count_exactly "$MF_PROBE_SOURCE" '__builtin_return_address(0)' 1 \
    "only one level-zero caller capture is allowed"
assert_sequence "$MF_PROBE_SOURCE" \
    'BOOL outermost = (MFQRNavigationDepth == 0);' \
    'outermost && sequence <= MFQRMaximumCallerEvidenceCount;' \
    '__builtin_extract_return_addr(' \
    'MFQRLogNavigationObservation(sequence,' \
    "caller capture and fail-open logging must precede the unchanged original"
assert_sequence "$MF_PROBE_SOURCE" \
    '@"before-original"' \
    'shouldCaptureCaller,' \
    '@"after-original"' \
    'NO,' \
    "caller evidence must be resolved only by the pre-original observation"

# Runtime observation is bounded and reentrancy-safe.  Only outermost calls log;
# nested calls still forward through the one original invocation.
contains "$MF_PROBE_SOURCE" \
    'MFQRMaximumNavigationEventCount = 32' \
    "outer navigation observations must have a hard maximum"
contains "$MF_PROBE_SOURCE" \
    'static _Thread_local NSUInteger MFQRNavigationDepth = 0' \
    "reentrancy depth must be thread local"
assert_sequence "$MF_PROBE_SOURCE" \
    'BOOL outermost = (MFQRNavigationDepth == 0);' \
    'MFQRNavigationDepth += 1;' \
    'outermost && sequence <= MFQRMaximumNavigationEventCount' \
    'if (shouldObserve) {' \
    "only bounded outermost calls may emit observations"
contains "$MF_PROBE_SOURCE" \
    'atomic_exchange_explicit(&MFQRNavigationSuppressionLogged' \
    "event-limit suppression may be logged only once"
assert_sequence "$MF_PROBE_SOURCE" \
    'event=observation-suppressed' \
    '} @catch (__unused NSException *exception) {' \
    'MFQRLogNavigationObservation(sequence,' \
    '@"before-original"' \
    "every pre-original diagnostic path must fail open"

# The original exception is not caught.  TLS reset is the first outer-finally
# action; after/settled diagnostics then run in their own fail-open regions.
contains "$MF_PROBE_SOURCE" "} @finally {" \
    "original invocation must use finally rather than catch"
assert_original_exception_is_not_caught "$MF_PROBE_SOURCE"
assert_tls_reset_is_first_finally_statement "$MF_PROBE_SOURCE"
assert_hook_has_no_control_transfer "$MF_PROBE_SOURCE"
excludes "$MF_PROBE_SOURCE" "@throw" \
    "observer code must not replace the original exception"
assert_sequence "$MF_PROBE_SOURCE" \
    'MFQRNavigationDepth -= 1;' \
    '@try {' \
    '@"after-original"' \
    '} @catch (__unused NSException *exception) {' \
    "post-original diagnostics must not mask the original result/exception"
assert_sequence "$MF_PROBE_SOURCE" \
    'if (originalReturned && mainThread) {' \
    'dispatch_get_main_queue(), ^{' \
    'MFQRLogSettledNavigationObservation(' \
    '} @catch (__unused NSException *exception) {' \
    "settled diagnostics must be main-thread-only and fail open"

# UIKit reads are main-thread-only and never force a view load.
count_exactly "$MF_PROBE_SOURCE" "if (!NSThread.isMainThread ||" 4 \
    "three UIKit snapshot helpers and current D1 admission must reject off-main access first"
contains "$MF_PROBE_SOURCE" 'navigation.isViewLoaded ?' \
    "settled observation must check existing view state"
contains "$MF_PROBE_SOURCE" 'navigation.viewIfLoaded.window : nil' \
    "settled observation must not load a view"

# No observed object or navigation metadata leaves the WeChat process.
for forbidden in \
    MFInterprocessBridgeCore \
    publishEventDictionary \
    CFMessagePort \
    CPDistributedMessagingCenter \
    NSDistributedNotificationCenter \
    xpc_connection \
    NSURLSession \
    NSURLConnection
do
    excludes "$MF_PROBE_SOURCE" "$forbidden" \
        "passive navigation diagnostics must remain in-process: $forbidden"
done

# Installation is accepted only if Substrate returned the exact verified
# original and the live method now resolves to this hook.
assert_sequence "$MF_PROBE_SOURCE" \
    'Method installedMethod = class_getInstanceMethod(targetClass, selector);' \
    'IMP installedImplementation =' \
    'installedImplementation == (IMP)MFQRHookPushLogicController;' \
    'BOOL returnedOriginalMatchesPre =' \
    "hook installation must be verified against both original and live IMPs"
assert_sequence "$MF_PROBE_SOURCE" \
    'BOOL returnedOriginalMatchesPre =' \
    'BOOL forwardingTargetAvailable =' \
    'BOOL verifiedInstalled = hookPublished &&' \
    'setFullNavigationHookAdmission:verifiedInstalled' \
    "D1 admission must require the live hook, forwarding target, and exact returned original"
contains "$MF_PROBE_SOURCE" 'self.hookInstalled = verifiedInstalled;' \
    "post-install verification must own installed state"
contains "$MF_PROBE_SOURCE" 'postInstallVerified=%d' \
    "post-install verification result must be diagnostic-visible"
contains "$MF_PROBE_SOURCE" 'returnedOriginalMatchesPre=%d' \
    "Substrate's returned original must be compared with the verified preseed"

echo "MFWeChat passive-navigation probe source tests passed"
