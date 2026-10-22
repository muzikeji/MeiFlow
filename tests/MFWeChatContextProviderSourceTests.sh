#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_SOURCE="$MF_PROJECT_DIR/QuickReply/WeChat/MFWeChatContextProvider.m"
MF_HEADER="$MF_PROJECT_DIR/QuickReply/WeChat/MFWeChatContextProvider.h"
MF_MAKEFILE="$MF_PROJECT_DIR/Makefile"

fail() {
    echo "MFWeChat context-provider source test failed: $1" >&2
    exit 1
}

contains() {
    grep -Fq -- "$2" "$1" || fail "$3"
}

excludes() {
    if grep -Fq -- "$2" "$1"; then
        fail "$3"
    fi
}

[ -f "$MF_SOURCE" ] || fail "context-provider implementation is missing"
[ -f "$MF_HEADER" ] || fail "context-provider header is missing"
contains "$MF_MAKEFILE" 'QuickReply/WeChat/MFWeChatContextProvider.m' \
    "context provider must be linked into the production tweak"
contains "$MF_SOURCE" 'MMContextManager' \
    "provider must inspect the app-owned context manager"
contains "$MF_SOURCE" 'defaultManager' \
    "provider must support MMContextManager defaultManager"
contains "$MF_SOURCE" 'activeUserContext' \
    "provider must support active user context"
contains "$MF_SOURCE" 'currentContext' \
    "provider must support current context"
contains "$MF_SOURCE" 'allContexts' \
    "provider must keep a bounded all-context fallback"
contains "$MF_SOURCE" 'returned-context-class-mismatch' \
    "provider must reject non-MMContext return values"
contains "$MF_SOURCE" 'MFABICapabilityResolve' \
    "provider must use the reviewed runtime capability resolver"
contains "$MF_SOURCE" 'MFWeChatContextIsExact' \
    "provider must require an exact MMContext return class"
contains "$MF_SOURCE" 'metadataOnly=1 privateInvocation=0' \
    "provider discovery logs must remain read-only"
contains "$MF_SOURCE" 'metadataOnly=0 privateInvocation=0' \
    "provider invocation log must identify the bounded getter phase"
for forbidden in CFBundleShortVersionString CFBundleVersion versionRead=1; do
    excludes "$MF_SOURCE" "$forbidden" \
        "provider must not use app version gates: $forbidden"
done
echo "MFWeChat context-provider source tests passed"
