#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_OBSERVER="$MF_PROJECT_DIR/QuickReply/MFNativeGlobalTransferObserver.m"
MF_PLATFORM="$MF_PROJECT_DIR/QuickReply/MFObservedPlatformQuickReplyProbe.m"
MF_TWEAK="$MF_PROJECT_DIR/Tweak.xm"
MF_MAKEFILE="$MF_PROJECT_DIR/Makefile"
MF_WECHAT_PROBE="$MF_PROJECT_DIR/QuickReply/MFWeChatQuickReplyProbe.m"

require() {
    file=$1
    pattern=$2
    message=$3
    if ! grep -Fq "$pattern" "$file"; then
        echo "MF native global-transfer observer source test failed: $message" >&2
        exit 1
    fi
}

require "$MF_MAKEFILE" 'QuickReply/MFNativeGlobalTransferObserver.m' \
    'candidate 106 observer is not compiled'
require "$MF_WECHAT_PROBE" \
    '[[MFNativeGlobalTransferObserver sharedObserver] start]' \
    'candidate 106 observer is not started by the exact WeChat probe'
require "$MF_PLATFORM" \
    '[[MFNativeGlobalTransferObserver sharedObserver] start]' \
    'candidate 106 observer is not started by the exact QQ adapter'
if grep -Fq 'MFNativeGlobalTransferObserver' "$MF_TWEAK"; then
    echo 'MF native global-transfer observer source test failed: Tweak exact process gate was expanded' >&2
    exit 1
fi

require "$MF_OBSERVER" 'MFNativeWeChatVersion = @"8.0.75"' \
    'WeChat observer version is not exact'
require "$MF_OBSERVER" 'MFNativeWeChatBuild = @"8.0.75.33"' \
    'WeChat observer build is not exact'
require "$MF_OBSERVER" '@"jumpToChat:msgToLocate:"' \
    'WeChat App-level jump observer is missing'
require "$MF_OBSERVER" '"v32@0:8@16@24", @"WeChat", 0x139bc4' \
    'WeChat jump ABI is not pinned'
require "$MF_OBSERVER" '0x135a30' \
    'WeChat new-message completion route is not pinned'
require "$MF_OBSERVER" '0x135a64' \
    'WeChat reuse completion route is not pinned'
require "$MF_OBSERVER" '0x135870' \
    'WeChat move-tab route is not pinned'
require "$MF_OBSERVER" '0x132370' \
    'WeChat dismiss route is not pinned'
require "$MF_OBSERVER" '0x4bc5314' \
    'WeChat native QuickReply show route is not pinned'
require "$MF_OBSERVER" 'event=wechat-route-settled' \
    'WeChat observer has no settled result'

require "$MF_OBSERVER" 'MFNativeQQVersion = @"9.3.35"' \
    'QQ observer version is not exact'
require "$MF_OBSERVER" 'MFNativeQQBuild = @"9.3.35.609"' \
    'QQ observer build is not exact'
require "$MF_OBSERVER" '0xd842870' \
    'QQ CommonUtil C2C route is not pinned'
require "$MF_OBSERVER" '0xd843b90' \
    'QQ Manager C2C route is not pinned'
require "$MF_OBSERVER" '0xd84460c' \
    'QQ group route is not pinned'
require "$MF_OBSERVER" '0xd8465ec' \
    'QQ push-transaction marker is not pinned'
require "$MF_PLATFORM" 'event=qq-route-settled' \
    'QQ observer has no settled result'
require "$MF_PLATFORM" 'originType=%llu' \
    'QQ observer does not preserve value-free originType evidence'

require "$MF_PLATFORM" 'MFObservedQQUnreadDiagnosticEnabled = NO' \
    'closed 105 QQ sync-list diagnostic remains active in 106'
require "$MF_OBSERVER" \
    'nativeBehaviorMutated=0 dockBehaviorMutated=0 identityLogged=0 contentCaptured=0' \
    'observer boundary is not explicit'

if grep -Fq 'objc_msgSend' "$MF_OBSERVER" ||
   grep -Fq 'MFQuickReplySpringBoardStore' "$MF_OBSERVER" ||
   grep -Fq 'publishSessions' "$MF_OBSERVER"; then
    echo 'MF native global-transfer observer source test failed: observer contains a production invocation or Store/publish mutation' >&2
    exit 1
fi

echo 'MF native global-transfer observer source tests passed.'
