#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_HEADER="$MF_PROJECT_DIR/QuickReply/MFQQAvatarAsyncProviderPassiveProbe.h"
MF_SOURCE="$MF_PROJECT_DIR/QuickReply/MFQQAvatarAsyncProviderPassiveProbe.m"
MF_RUNTIME="$MF_PROJECT_DIR/QuickReply/MFPlatformQuickReplyRuntime.m"
MF_MAKEFILE="$MF_PROJECT_DIR/Makefile"
MF_BINARY=$(mktemp /private/tmp/mf-qq-avatar-async-passive.XXXXXX)
trap 'rm -f "$MF_BINARY"' EXIT HUP INT TERM

fail() {
    echo "MFQQ avatar async provider passive test failed: $1" >&2
    exit 1
}

[ -f "$MF_HEADER" ] || fail 'passive probe header is missing'
[ -f "$MF_SOURCE" ] || fail 'passive probe implementation is missing'

xcrun --sdk macosx clang -fobjc-arc -fblocks -Wall -Wextra -Werror \
    -DMF_QQ_AVATAR_ASYNC_PASSIVE_TESTING \
    -framework Foundation \
    "$MF_SOURCE" \
    "$MF_TEST_DIR/MFQQAvatarAsyncProviderPassiveProbeTests.m" \
    -o "$MF_BINARY"
"$MF_BINARY"

for required in \
    '_TtC9ProAvatar16ProAvatarService' \
    'loadAvatarImageWithIdentity:type:size:shape:completeBlock:' \
    '@56@0:8@16q24q32q40@?48' \
    'method_getTypeEncoding' \
    'method_getNumberOfArguments' \
    'MFQQAvatarAsyncDirectMethodOwner' \
    'MFQQAvatarAsyncImplementationImage' \
    'MSHookMessageEx' \
    'MFQQAvatarAsyncProviderMaximumEvidenceEvents = 32' \
    'event=install-deferred' \
    'event=installed' \
    'event=invoked' \
    'event=forwarded' \
    'observerOnly=1' \
    'versionRead=0' \
    'offsetGated=0' \
    'identityLogged=0' \
    'avatarBytesLogged=0' \
    'completionInvokedByProbe=0' \
    'selectorInvokedByProbe=0' \
    'businessBehaviorMutated=0'; do
    grep -Fq "$required" "$MF_SOURCE" ||
        fail "passive evidence is missing: $required"
done

MF_FORWARD_COUNT=$(grep -Fc 'MFQQAvatarAsyncProviderOriginal(' "$MF_SOURCE" || true)
[ "$MF_FORWARD_COUNT" -eq 1 ] ||
    fail "original provider must be forwarded exactly once (actual=$MF_FORWARD_COUNT)"

MF_ORIGINAL_LINE=$(grep -nF 'MFQQAvatarAsyncProviderOriginal(' \
    "$MF_SOURCE" | head -n 1 | cut -d: -f1)
MF_FORWARDED_LINE=$(grep -nF 'event=forwarded' \
    "$MF_SOURCE" | head -n 1 | cut -d: -f1)
[ -n "$MF_ORIGINAL_LINE" ] && [ -n "$MF_FORWARDED_LINE" ] &&
    [ "$MF_ORIGINAL_LINE" -lt "$MF_FORWARDED_LINE" ] ||
    fail 'forwarded evidence must follow the unchanged original call'

for forbidden in \
    'completion(' \
    '_Block_copy' \
    'Block_copy' \
    'objc_msgSend' \
    'performSelector' \
    'NSInvocation' \
    'publishQQLiveDisplaySessions' \
    'enqueueAvatarLoadForSession' \
    'pushViewController' \
    'presentViewController' \
    'setViewControllers' \
    'identity=%@' \
    'avatar=%@'; do
    if grep -Fq "$forbidden" "$MF_SOURCE"; then
        fail "passive probe contains forbidden behavior: $forbidden"
    fi
done

grep -Fq '#import "MFQQAvatarAsyncProviderPassiveProbe.h"' "$MF_RUNTIME" ||
    fail 'QQ runtime does not import the passive probe'
MF_RUNTIME_INSTALL_COUNT=$(grep -Fc \
    'MFQQAvatarAsyncProviderPassiveProbe sharedProbe] installIfPossible' \
    "$MF_RUNTIME" || true)
[ "$MF_RUNTIME_INSTALL_COUNT" -eq 2 ] ||
    fail "runtime must expose retry and list-ready installation (actual=$MF_RUNTIME_INSTALL_COUNT)"
grep -Fq 'MFQQAvatarAsyncProviderPassiveProbe.m' "$MF_MAKEFILE" ||
    fail 'passive probe is not compiled'
echo 'MFQQ avatar async provider passive source tests passed'
