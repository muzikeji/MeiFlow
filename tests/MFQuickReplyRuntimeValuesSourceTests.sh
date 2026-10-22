#!/bin/sh
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
PROBE_H="$ROOT/QuickReply/App/MFQuickReplyRuntimeValues.h"
PROBE_M="$ROOT/QuickReply/App/MFQuickReplyRuntimeValues.m"
RUNTIME="$ROOT/QuickReply/App/MFPlatformQuickReplyRuntime.m"
MAKEFILE="$ROOT/Makefile"

fail() {
    echo "MFQuickReplyRuntimeValues source test failed: $1" >&2
    exit 1
}

[ -f "$PROBE_H" ] || fail 'value probe header must exist'
[ -f "$PROBE_M" ] || fail 'value probe implementation must exist'
grep -Fq 'QuickReply/App/MFQuickReplyRuntimeValues.m' "$MAKEFILE" ||
    fail 'value probe must be compiled independently'
grep -Fq '#import "MFQuickReplyRuntimeValues.h"' "$RUNTIME" ||
    fail 'runtime must consume the value probe contract'
for symbol in \
    MFQuickReplyIdentityComponentIsValid \
    MFQuickReplyStringFromValue \
    MFQuickReplyNormalizedNickname \
    MFQuickReplyHTTPSURLString \
    MFQuickReplyAvatarImageHasVisualDetail \
    MFQuickReplyNormalizedAvatarData \
    MFQuickReplyAvatarDataFromLocalPath \
    MFQuickReplyPlaceholderAvatarData; do
    grep -Fq "$symbol" "$PROBE_H" || fail "value probe API missing: $symbol"
done
for forbidden in \
    'MSHookMessageEx' \
    'sharedRuntime' \
    'objc_setAssociatedObject' \
    'dispatch_' \
    'NSURLSession' \
    'NSNotificationCenter' \
    'self.'; do
    if grep -Fq "$forbidden" "$PROBE_M"; then
        fail "value probe contains runtime ownership: $forbidden"
    fi
done
for old in \
    'static BOOL MFObservedIdentityComponent' \
    'static NSString *MFObservedStringFromValue' \
    'static NSString *MFObservedNormalizedNickname' \
    'static NSString *MFObservedHTTPSURLString'; do
    if grep -Fq "$old" "$RUNTIME"; then
        fail "runtime still owns moved value policy: $old"
    fi
done
for moved in \
    'static BOOL MFQuickReplyAvatarImageHasVisualDetail' \
    'static NSData *MFQuickReplyNormalizedAvatarData' \
    'static NSData *MFQuickReplyAvatarDataFromLocalPath' \
    'static NSData *MFQuickReplyPlaceholderAvatarData'; do
    if grep -Fq "$moved" "$RUNTIME"; then
        fail "runtime still contains a static copy of the value probe: $moved"
    fi
done
echo 'PASS QuickReply value probe ownership source wiring'
