#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_SOURCE="$MF_PROJECT_DIR/QuickReply/MFQQHighLevelRoutePassiveProbe.m"
MF_RUNTIME="$MF_PROJECT_DIR/QuickReply/MFPlatformQuickReplyRuntime.m"

fail() {
    echo "MFQQHighLevelRoutePassiveProbe source test failed: $1" >&2
    exit 1
}

[ -f "$MF_SOURCE" ] || fail 'passive probe source is missing'
for selector in \
    'jumpToNTC2CAIOViewControllerWithUin:nick:' \
    'jumpToNTAIOViewControllerWithUin:nick:' \
    'jumpToNTAIOViewControllerWithUid:uin:nick:' \
    '_openPeerAIOInternalWithChatType:peerUid:' \
    'openPeerAIO:peerUin:' \
    'openPeerAIOWithUid:peerUid:' \
    'navigateToMessageWithUid:peerUid:msgSeq:msgRandom:'; do
    grep -Fq "$selector" "$MF_SOURCE" ||
        fail "passive candidate is missing: $selector"
done

for required in MFABICapabilityResolve MSHookMessageEx \
                'MFQQRouteOriginalWE' 'MFQQRouteOriginalGroup' \
                'manualAppRoute=1' 'argumentsLogged=0' \
                'navigationMutated=0' 'observeViewControllerDidAppear'; do
    grep -Fq "$required" "$MF_SOURCE" ||
        fail "passive evidence boundary is missing: $required"
done

for forbidden in pushViewController presentViewController \
                 performSelector NSInvocation objc_msgSend; do
    if grep -Fq "$forbidden" "$MF_SOURCE"; then
        fail "passive probe contains forbidden behavior: $forbidden"
    fi
done

grep -Fq 'MFQQHighLevelRoutePassiveProbe' "$MF_RUNTIME" ||
    fail 'runtime does not install/forward the passive probe'

echo 'MFQQHighLevelRoutePassiveProbe source tests passed'
