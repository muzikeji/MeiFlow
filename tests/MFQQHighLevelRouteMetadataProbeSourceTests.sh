#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_SOURCE="$MF_PROJECT_DIR/QuickReply/MFQQHighLevelRouteMetadataProbe.m"
MF_RUNTIME="$MF_PROJECT_DIR/QuickReply/MFPlatformQuickReplyRuntime.m"
MF_MAKEFILE="$MF_PROJECT_DIR/Makefile"

fail() {
    echo "MFQQHighLevelRouteMetadataProbe source test failed: $1" >&2
    exit 1
}

[ -f "$MF_SOURCE" ] || fail 'probe source is missing'
grep -Fq 'MFQQRouteProbeMaximumClassCount = 200000' "$MF_SOURCE" ||
    fail 'probe class ceiling does not cover the observed 147315-class runtime'
for selector in \
    '_openPeerAIOInternalWithChatType:peerUid:' \
    'openAIOWithChatType:peerUid:viewController:' \
    'jumpToNTAIOViewControllerWithUid:uin:nick:' \
    'jumpToNTAIOViewControllerWithUin:nick:' \
    'jumpToNTC2CAIOViewControllerWithUin:nick:' \
    'openPeerAIOWithUid:peerUid:' \
    'openPeerAIO:peerUin:' \
    'openPeerAIO:' \
    'openChatWithUin:uid:' \
    'navigateToMessageWithUid:peerUid:msgSeq:msgRandom:' \
    'actionJumpNewAIO:navigation:' \
    'enterAIOChatVCWithParamsModel:containerVC:type:'; do
    grep -Fq "$selector" "$MF_SOURCE" ||
        fail "closed candidate is missing: $selector"
done

for required in objc_getClassList class_copyMethodList method_getTypeEncoding \
                method_getNumberOfArguments dladdr metadataOnly=1 \
                selectorInvoked=0 receiverRead=0 navigationMutated=0; do
    grep -Fq "$required" "$MF_SOURCE" ||
        fail "passive metadata evidence is missing: $required"
done

for forbidden in objc_msgSend performSelector NSInvocation MSHookMessageEx \
                 class_replaceMethod method_setImplementation \
                 pushViewController presentViewController; do
    if grep -Fq "$forbidden" "$MF_SOURCE"; then
        fail "probe contains forbidden behavior: $forbidden"
    fi
done

grep -Fq 'MFQQHighLevelRouteMetadataProbe.m' "$MF_MAKEFILE" ||
    fail 'probe is not compiled'
grep -Fq 'MFQQHighLevelRouteMetadataProbe' "$MF_RUNTIME" ||
    fail 'QQ runtime does not start the one-shot probe'

echo 'MFQQHighLevelRouteMetadataProbe source tests passed'
