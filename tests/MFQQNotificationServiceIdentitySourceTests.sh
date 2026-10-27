#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_HEADER="$MF_PROJECT_DIR/QuickReply/Extension/MFQQNotificationServiceIdentity.h"
MF_SOURCE="$MF_PROJECT_DIR/QuickReply/Extension/MFQQNotificationServiceIdentity.m"
MF_TWEAK="$MF_PROJECT_DIR/Tweak.xm"
MF_FILTER="$MF_PROJECT_DIR/MeiFlow.plist"
MF_MAKEFILE="$MF_PROJECT_DIR/Makefile"

fail() {
    echo "MFQQNotificationServiceIdentity source test failed: $1" >&2
    exit 1
}

for file in "$MF_HEADER" "$MF_SOURCE" "$MF_TWEAK" "$MF_FILTER" \
            "$MF_MAKEFILE"; do
    [ -s "$file" ] || fail "required E0 input is missing: $file"
done

for required in \
    'NotificationService' \
    'didReceiveNotificationRequest:withContentHandler:' \
    'v32@0:8@16@?24' \
    'MFABIContractMetadataSnapshot' \
    'MFPrivateABIInstallHook(' \
    'MFQQNotificationServiceOriginal(' \
    'rawValueLogged=0' \
    'contentLogged=0' \
    'notificationMutated=0'; do
    grep -Fq -- "$required" "$MF_SOURCE" ||
        fail "exact read-only probe contract is missing: $required"
done

# The process identity match and the content-handler wrapper (observe both
# attempts, forward once) are behavior-tested by MFQQNotificationServiceIdentityTests
# (2026-10-27).
[ "$(grep -Fc 'MFQQNotificationServiceOriginal(' "$MF_SOURCE")" -eq 1 ] ||
    fail 'the QQ extension original method must be dispatched exactly once'

for forbidden in \
    'setUserInfo:' 'mutableCopy' 'addEntriesFromDictionary:' \
    'setObject:' 'setValue:' 'MFQuickReplyTransport' \
    'MFPlatformQuickReplyRuntime' 'MFBarrageEventBridge' \
    'MFKeyboardClientRuntime' 'MFSmallWindowService' \
    'MFQQStableSessionPseudonym' 'group.com.tencent.QQExtension'; do
    if grep -Fq -- "$forbidden" "$MF_SOURCE"; then
        fail "E0 probe contains forbidden mutation/runtime behavior: $forbidden"
    fi
done

grep -Fq 'com.tencent.mqq.notificationService' "$MF_FILTER" ||
    fail 'the exact QQ Notification Service bundle is absent from the injection filter'
grep -Fq 'QuickReply/Extension/MFQQNotificationServiceIdentity.m' "$MF_MAKEFILE" ||
    fail 'the E0 probe is absent from the production compile set'
grep -Fq '#import "QuickReply/Extension/MFQQNotificationServiceIdentity.h"' \
    "$MF_TWEAK" || fail 'the composition root does not import the E0 probe'

MF_EXTENSION_REGION=$(sed -n \
    '/MFQQNotificationServiceProcessIdentityMatches/,/MFShouldStartApplicationSceneClient/p' \
    "$MF_TWEAK")
printf '%s\n' "$MF_EXTENSION_REGION" | grep -Fq \
    'MFQQNotificationServiceIdentity sharedProbe' ||
    fail 'the exact extension branch does not install only the E0 probe'
printf '%s\n' "$MF_EXTENSION_REGION" | grep -Fq 'installIfPossible' ||
    fail 'the exact extension branch does not invoke the E0 installer'
printf '%s\n' "$MF_EXTENSION_REGION" | grep -Fq 'return;' ||
    fail 'the exact extension branch must return before ordinary app startup'

for forbidden in MFForegroundBarrageClient MFKeyboardClientRuntime \
                 MFWeChatQuickReplyEntry MFPlatformQuickReplyRuntime; do
    if printf '%s\n' "$MF_EXTENSION_REGION" | grep -Fq "$forbidden"; then
        fail "the extension branch starts a host runtime: $forbidden"
    fi
done

echo 'MFQQNotificationServiceIdentity source tests passed'
