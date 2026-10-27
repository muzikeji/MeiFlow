#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_HEADER="$MF_PROJECT_DIR/QuickReply/Shared/MFWeChatNotificationServiceIdentity.h"
MF_SOURCE="$MF_PROJECT_DIR/QuickReply/Shared/MFWeChatNotificationServiceIdentity.m"
MF_TWEAK="$MF_PROJECT_DIR/Tweak.xm"
MF_FILTER="$MF_PROJECT_DIR/MeiFlow.plist"
MF_MAKEFILE="$MF_PROJECT_DIR/Makefile"

fail() {
    echo "MFWeChatNotificationServiceIdentity source test failed: $1" >&2
    exit 1
}

for file in "$MF_HEADER" "$MF_SOURCE" "$MF_TWEAK" "$MF_FILTER" \
            "$MF_MAKEFILE"; do
    [ -s "$file" ] || fail "required WeChat identity producer input is missing: $file"
done

for required in \
    'NotificationService' \
    'didReceiveNotificationRequest:withContentHandler:' \
    'v32@0:8@16@?24' \
    'ChatMessageIntentHandler' \
    'handleNotificationContent:userInfo:contentHandler:' \
    'v40@0:8@16@24@?32' \
    'MFABIContractMetadataSnapshot' \
    'MFPrivateABIInstallHook(' \
    'originalForwarded=1' \
    'rawValueLogged=0' \
    'contentLogged=0' \
    'identityProducer=1' \
    'notificationCopyOnly=1' \
    'originalNotificationMutated=0' \
    'sharedStateWritten=0'; do
    grep -Fq -- "$required" "$MF_SOURCE" ||
        fail "exact inner identity producer contract is missing: $required"
done

# The process identity match and the observe-and-forward seam (observer and
# original once each, every argument unchanged) are behavior-tested by
# MFWeChatNotificationServiceIdentityTests (2026-10-27).
[ "$(grep -Fc 'original(receiver, selector, content, userInfo, handler);' \
        "$MF_SOURCE")" -eq 1 ] ||
    fail 'the WeChat extension original inner method must dispatch exactly once'

for forbidden in \
    'setUserInfo:' 'mutableCopy' 'addEntriesFromDictionary:' \
    'setObject:' 'setValue:' 'writeTo' 'containerURLForSecurityApplicationGroupIdentifier:' \
    'MFQuickReplyTransport' 'MFPlatformQuickReplyRuntime' \
    'MFBarrageEventBridge' 'MFKeyboardClientRuntime' \
    'MFSmallWindowService' 'MFWeChatStableSessionPseudonym'; do
    if grep -Fq -- "$forbidden" "$MF_SOURCE"; then
        fail "WeChat extension producer contains forbidden original/shared mutation or runtime behavior: $forbidden"
    fi
done

grep -Fq 'com.tencent.xin.WeChatNotificationServiceExtension' "$MF_FILTER" ||
    fail 'the exact WeChat Notification Service bundle is absent from the filter'
grep -Fq 'QuickReply/Shared/MFWeChatNotificationServiceIdentity.m' \
    "$MF_MAKEFILE" || fail 'the WeChat identity producer is absent from the compile set'
grep -Fq '#import "QuickReply/Shared/MFWeChatNotificationServiceIdentity.h"' \
    "$MF_TWEAK" || fail 'the composition root does not import the WeChat identity producer'

MF_EXTENSION_REGION=$(sed -n \
    '/MFWeChatNotificationServiceProcessIdentityMatches/,/MFShouldStartApplicationSceneClient/p' \
    "$MF_TWEAK")
printf '%s\n' "$MF_EXTENSION_REGION" | grep -Fq \
    'MFWeChatNotificationServiceIdentity sharedProbe' ||
    fail 'the exact WeChat extension branch does not install the identity producer'
printf '%s\n' "$MF_EXTENSION_REGION" | grep -Fq 'installIfPossible' ||
    fail 'the exact WeChat extension branch does not invoke the identity producer installer'
printf '%s\n' "$MF_EXTENSION_REGION" | grep -Fq 'return;' ||
    fail 'the exact WeChat extension branch must return before App startup'

for forbidden in MFForegroundBarrageClient MFKeyboardClientRuntime \
                 MFWeChatQuickReplyEntry MFPlatformQuickReplyRuntime; do
    if printf '%s\n' "$MF_EXTENSION_REGION" | grep -Fq "$forbidden"; then
        fail "the WeChat extension branch starts a host runtime: $forbidden"
    fi
done

echo 'MFWeChatNotificationServiceIdentity source tests passed'
