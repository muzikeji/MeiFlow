#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_PLATFORM="$MF_PROJECT_DIR/QuickReply/MFObservedPlatformQuickReplyProbe.m"
MF_WECHAT_ADAPTER="$MF_PROJECT_DIR/QuickReply/MFWeChatConversationAdapter.m"
MF_WECHAT_CONNECTOR="$MF_PROJECT_DIR/QuickReply/MFWeChatExistingSurfaceConnector.m"
MF_NOTIFICATION="$MF_PROJECT_DIR/SmallWindow/MFNotificationSmallWindowController.m"

require() {
    file=$1
    pattern=$2
    message=$3
    if ! grep -Fq "$pattern" "$file"; then
        echo "MF global Dock/unread diagnostic source test failed: $message" >&2
        exit 1
    fi
}

require "$MF_PLATFORM" 'MFObservedQQKernelWrapperClass' \
    'QQ global wrapper class is not version-pinned'
require "$MF_PLATFORM" 'MFObservedQQCurrentWrapperSessionOffset = 0xF1C7AA4' \
    'QQ current wrapper session ABI is missing'
require "$MF_PLATFORM" 'MFObservedQQRecentServiceOffset = 0x622D110' \
    'QQ recent service ABI is missing'
require "$MF_PLATFORM" 'MFObservedQQRecentListSyncOffset = 0x619B64C' \
    'QQ synchronous recent list ABI is missing'
require "$MF_PLATFORM" 'MFObservedQQRecentJumpOffset = 0x619BFF8' \
    'QQ global jump ABI is missing'
require "$MF_PLATFORM" 'MFObservedQQRecentJumpV2Offset = 0x619C0AC' \
    'QQ global jump v2 ABI is missing'
require "$MF_PLATFORM" 'jumpInvoked=0' \
    'diagnostic package must not invoke either QQ jump route'
require "$MF_PLATFORM" 'event=qq-topology' \
    'QQ arbitrary-page topology is not recorded'
require "$MF_PLATFORM" 'event=qq-service' \
    'QQ global service result is not recorded'
require "$MF_PLATFORM" 'onRecentContactListChanged:changedList:extraData:' \
    'QQ recent-contact listener is incomplete'
require "$MF_PLATFORM" 'onMsgUnreadCountUpdate:' \
    'QQ unread listener callback is missing'
require "$MF_PLATFORM" 'argumentRead=0 observerOnly=1 storeMutated=0' \
    'QQ listener diagnostics must not consume callback values or write state'
require "$MF_PLATFORM" 'MFObservedQQUnreadCountOffset = 0x62E6CF0' \
    'QQ unreadCnt ABI is missing'
require "$MF_PLATFORM" 'MFObservedQQUnreadChatCountOffset = 0x62E6D00' \
    'QQ unreadChatCnt ABI is missing'
require "$MF_PLATFORM" 'MFObservedQQUnreadFlagOffset = 0x62E6D10' \
    'QQ unreadFlag ABI is missing'
require "$MF_PLATFORM" 'MFObservedDouyinUnreadCountOffset = 524127776' \
    'Douyin unreadCount ABI is missing'
require "$MF_PLATFORM" 'unreadPositiveSessionCount=' \
    'positive unread sessions are not summarized value-only'
require "$MF_PLATFORM" 'unreadValuesLogged=0 readOnly=1 storeMutated=0' \
    'foreground unread diagnostic leaks values or mutates the Store'
require "$MF_PLATFORM" 'MFObservedUnreadDiagnosticDebounce = 0.18' \
    'foreground event reads are not debounced'

require "$MF_WECHAT_ADAPTER" 'event=wechat-topology' \
    'WeChat arbitrary-page topology is not recorded'
require "$MF_WECHAT_ADAPTER" 'publicTabSwitchCandidate=' \
    'WeChat public tab relationship is not classified'
require "$MF_WECHAT_ADAPTER" 'customContainerCandidate=' \
    'WeChat custom-container fallback evidence is missing'
require "$MF_WECHAT_ADAPTER" 'navigationMutated=0 tabSelectionMutated=0' \
    'WeChat diagnostic must not change navigation or tab selection'
require "$MF_WECHAT_CONNECTOR" \
    'diagnosticContractSnapshotForManager:' \
    'WeChat existing Push/Open contract snapshot is missing'
require "$MF_WECHAT_CONNECTOR" '@"navigationInvoked": @NO' \
    'WeChat contract diagnostic must not invoke navigation'

require "$MF_NOTIFICATION" \
    'event=background-bulletin platform=qq' \
    'QQ background notification handle diagnostic is missing'
require "$MF_NOTIFICATION" \
    'event=background-bulletin platform=douyin' \
    'Douyin background notification handle diagnostic is missing'
require "$MF_NOTIFICATION" 'unreadStateWritten=0 systemActionExecuted=0' \
    'background diagnostic must not write unread state or execute actions'

if grep -Fq 'setSelectedViewController:' "$MF_WECHAT_ADAPTER" ||
   grep -Fq 'setSelectedIndex:' "$MF_WECHAT_ADAPTER"; then
    echo 'MF global Dock/unread diagnostic source test failed: WeChat diagnostic changes tab selection' >&2
    exit 1
fi

echo 'MF global Dock/unread diagnostic source tests passed.'
