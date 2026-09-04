#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_SOURCE="$MF_PROJECT_DIR/QuickReply/MFQQAIOFactoryPassiveProbe.m"
MF_RUNTIME="$MF_PROJECT_DIR/QuickReply/MFPlatformQuickReplyRuntime.m"

fail() {
    echo "MFQQAIOFactoryPassiveProbe source test failed: $1" >&2
    exit 1
}

count_exactly() {
    MF_NEEDLE=$1
    MF_EXPECTED=$2
    MF_MESSAGE=$3
    MF_ACTUAL=$(grep -Fc "$MF_NEEDLE" "$MF_SOURCE" || true)
    [ "$MF_ACTUAL" -eq "$MF_EXPECTED" ] ||
        fail "$MF_MESSAGE (expected=$MF_EXPECTED actual=$MF_ACTUAL)"
}

[ -f "$MF_SOURCE" ] || fail 'factory passive probe source is missing'
for selector in \
    'createChatViewController:' \
    'createChatViewController:title:' \
    'createChatViewController:title:param:' \
    'createChatViewController:ntContact:title:param:' \
    'createChatViewControllerAsyncWithContact:title:param:completion:' \
    'qopenConnectExtendServiceId:extendInfo:' \
    'enterAIOWithServiceId:extendInfo:'; do
    grep -Fq "$selector" "$MF_SOURCE" ||
        fail "factory passive selector is missing: $selector"
done

for required in MFABICapabilityResolve MSHookMessageEx \
                MFQQAIOFactoryOriginal MFQQAIOOpenOriginal \
                manualAppRoute=1 argumentsLogged=0 resultClass \
                selectorInvokedByProbe=0 navigationMutated=0 \
                observeViewControllerDidAppear \
                MFQQAIOFactoryMaximumCallerFrameCount \
                callStackReturnAddresses atomic_exchange_explicit \
                imagePath.lastPathComponent dli_sname \
                callerStackCaptured=1 bounded=1 maxFrames=12 \
                absoluteAddressLogged=0 \
                MFQQAIOFactoryLogAsyncCallerOnce \
                __builtin_extract_return_addr \
                '__builtin_return_address(0)' \
                callerReturnOffset=0x%llx \
                callerCandidateCallOffset=0x%llx \
                callerCandidateOffsetValid=%d \
                asyncCallerCaptured=1; do
    grep -Fq "$required" "$MF_SOURCE" ||
        fail "factory passive evidence is missing: $required"
done

grep -Fq 'MFQQAIOFactoryMaximumCallerFrameCount = 12' "$MF_SOURCE" ||
    fail 'caller stack must be capped at twelve frames'
count_exactly 'MFQQAIOFactoryLogCallerStackOnce(@"factory-title-param");' 1 \
    'only the outer three-argument factory may request caller-stack evidence'
count_exactly 'MFQQAIOFactoryOriginalThree(' 1 \
    'the three-argument QQ factory must still forward exactly once'
count_exactly 'MFQQAIOFactoryLogAsyncCallerOnce(callerReturnAddress);' 1 \
    'only the async factory hook may request immediate-caller evidence'
count_exactly '__builtin_return_address(0)' 1 \
    'async caller evidence must inspect only the immediate caller'
count_exactly 'MFQQAIOFactoryOriginalAsync(' 1 \
    'the async QQ factory must still forward exactly once'

MF_STACK_LINE=$(grep -nF \
    'MFQQAIOFactoryLogCallerStackOnce(@"factory-title-param");' \
    "$MF_SOURCE" | head -n 1 | cut -d: -f1)
MF_ORIGINAL_LINE=$(grep -nF 'MFQQAIOFactoryOriginalThree(' \
    "$MF_SOURCE" | head -n 1 | cut -d: -f1)
[ -n "$MF_STACK_LINE" ] && [ -n "$MF_ORIGINAL_LINE" ] &&
    [ "$MF_STACK_LINE" -lt "$MF_ORIGINAL_LINE" ] ||
    fail 'caller evidence must be captured before the unchanged original call'

MF_ASYNC_STACK_LINE=$(grep -nF \
    'MFQQAIOFactoryLogAsyncCallerOnce(callerReturnAddress);' \
    "$MF_SOURCE" | head -n 1 | cut -d: -f1)
MF_ASYNC_ORIGINAL_LINE=$(grep -nF 'MFQQAIOFactoryOriginalAsync(' \
    "$MF_SOURCE" | head -n 1 | cut -d: -f1)
[ -n "$MF_ASYNC_STACK_LINE" ] && [ -n "$MF_ASYNC_ORIGINAL_LINE" ] &&
    [ "$MF_ASYNC_STACK_LINE" -lt "$MF_ASYNC_ORIGINAL_LINE" ] ||
    fail 'async caller evidence must precede the unchanged original call'

for forbidden in pushViewController presentViewController performSelector \
                 NSInvocation objc_msgSend class_replaceMethod \
                 method_setImplementation callStackSymbols backtrace_symbols \
                 '__builtin_return_address(1)' \
                 'absoluteAddress=%' '%p'; do
    if grep -Fq "$forbidden" "$MF_SOURCE"; then
        fail "factory passive probe contains forbidden behavior: $forbidden"
    fi
done

grep -Fq 'MFQQAIOFactoryPassiveProbe' "$MF_RUNTIME" ||
    fail 'runtime does not install/forward the factory passive probe'

echo 'MFQQAIOFactoryPassiveProbe source tests passed'
