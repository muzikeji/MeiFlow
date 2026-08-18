#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_TRANSPORT="$MF_PROJECT_DIR/QuickReply/MFPlatformQuickReplyTransport.m"
MF_ADAPTER="$MF_PROJECT_DIR/QuickReply/MFObservedPlatformQuickReplyProbe.m"
MF_NOTIFICATION="$MF_PROJECT_DIR/SmallWindow/MFNotificationSmallWindowController.m"
MF_SERVICE="$MF_PROJECT_DIR/SmallWindow/MFSmallWindowService.m"
MF_SESSION="$MF_PROJECT_DIR/SmallWindow/MFSmallWindowSessionContext.m"
MF_STORE="$MF_PROJECT_DIR/QuickReply/MFQuickReplySpringBoardStore.m"
MF_MAKEFILE="$MF_PROJECT_DIR/Makefile"
MF_PROFILE="$MF_PROJECT_DIR/layout/Library/libSandy/MeiFlowQuickReply.plist"

require() {
    file=$1
    pattern=$2
    message=$3
    if ! grep -Fq "$pattern" "$file"; then
        echo "MFPlatform QuickReply production source test failed: $message" >&2
        exit 1
    fi
}

for value in \
    'sessions-v2.plist' \
    'sessions-qq-v1.plist' \
    'sessions-douyin-v1.plist'; do
    require "$MF_STORE" "$value" "platform Store file is missing: $value"
done

for value in com.tencent.xin com.tencent.mqq com.ss.iphone.ugc.Aweme; do
    require "$MF_PROFILE" "$value" "QuickReply profile omits $value"
    require "$MF_SESSION" "$value" "Dock ownership omits $value"
    require "$MF_SERVICE" "$value" "notification activation omits $value"
done

require "$MF_MAKEFILE" 'QuickReply/MFObservedPlatformQuickReplyProbe.m' \
    'production adapter is not compiled'
if grep -Fq 'QuickReply/MFPlatformConversationGetterDiagnosticProbe.m' \
        "$MF_MAKEFILE"; then
    echo 'MFPlatform QuickReply production source test failed: getter diagnostic remains compiled' >&2
    exit 1
fi

require "$MF_TRANSPORT" 'MFPlatformQuickReplyHelloMessageID = 100' \
    'isolated protocol range is missing'
require "$MF_TRANSPORT" 'opaqueHandleForNotificationThreadIdentifier' \
    'unique notification identity resolver is missing'
require "$MF_TRANSPORT" 'if (matches.count > 1)' \
    'ambiguous notification identity is not fail-closed'
require "$MF_TRANSPORT" 'state.pendingRequestIdentifier.length > 0' \
    'single-flight activation gate is missing'
require "$MF_TRANSPORT" '@"timed-out"' \
    'activation timeout terminal state is missing'

require "$MF_ADAPTER" 'MFObservedQQJumpOffset = 146393052' \
    'QQ connector is not pinned to the observed ABI'
require "$MF_ADAPTER" 'MFObservedDouyinSelectOffset = 524069020' \
    'Douyin connector is not pinned to the observed ABI'
require "$MF_ADAPTER" 'MFObservedQQContextOffset = 134031840' \
    'QQ completion getter is not pinned'
require "$MF_ADAPTER" 'MFObservedDouyinConversationIDOffset = 513169468' \
    'Douyin completion getter is not pinned'
require "$MF_ADAPTER" 'matched=%d identityLogged=0' \
    'completion ACK does not log its value-free match result'

require "$MF_NOTIFICATION" 'platform-notification-identity event=resolved' \
    'QQ/Douyin notification resolver is not connected'
require "$MF_NOTIFICATION" 'systemActionExecuted=0' \
    'notification path no longer declares the no-system-action contract'
if grep -Fq 'recordConversationDiagnosticNotificationThread' \
        "$MF_NOTIFICATION"; then
    echo 'MFPlatform QuickReply production source test failed: notification diagnostic path remains active' >&2
    exit 1
fi

echo 'MFPlatform QuickReply production source tests passed'
