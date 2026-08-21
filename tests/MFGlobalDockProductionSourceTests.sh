#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_COORDINATOR="$MF_PROJECT_DIR/QuickReply/MFGlobalDockActivationCoordinator.m"
MF_WECHAT="$MF_PROJECT_DIR/QuickReply/MFWeChatConversationAdapter.m"
MF_PLATFORM="$MF_PROJECT_DIR/QuickReply/MFObservedPlatformQuickReplyProbe.m"
MF_TRANSPORT="$MF_PROJECT_DIR/QuickReply/MFPlatformQuickReplyTransport.m"
MF_HEADER="$MF_PROJECT_DIR/QuickReply/MFPlatformQuickReplyTransport.h"
MF_NOTIFICATION="$MF_PROJECT_DIR/SmallWindow/MFNotificationSmallWindowController.m"
MF_MAKEFILE="$MF_PROJECT_DIR/Makefile"

require() {
    file=$1
    pattern=$2
    message=$3
    if ! grep -Fq "$pattern" "$file"; then
        echo "MF global Dock production source test failed: $message" >&2
        exit 1
    fi
}

require "$MF_MAKEFILE" 'QuickReply/MFGlobalDockActivationCoordinator.m' \
    'the one production surface coordinator is not compiled'
if grep -Fq 'MFNativeGlobalTransferObserver' "$MF_MAKEFILE"; then
    echo 'MF global Dock production source test failed: 106 observer remains compiled' >&2
    exit 1
fi
require "$MF_COORDINATOR" 'tab.selectedViewController = targetChild' \
    'the public UIKit message-tab reveal is missing'
require "$MF_COORDINATOR" 'dismissViewControllerAnimated:NO' \
    'safe App-owned modal dismissal is missing'
require "$MF_COORDINATOR" 'MFGlobalDockIsAppOwnedController' \
    'modal ownership is not fail-closed'
require "$MF_COORDINATOR" '@"unsafe-modal"' \
    'unsafe/system modal rejection is missing'
require "$MF_COORDINATOR" 'event=surface-settled' \
    'surface preparation is not revalidated after the main-queue turn'
if grep -Fq 'objc_msgSend' "$MF_COORDINATOR" ||
   grep -Eq 'jumpToChat|jumpToAIO|transferToMessage' "$MF_COORDINATOR"; then
    echo 'MF global Dock production source test failed: coordinator owns a platform-private route' >&2
    exit 1
fi

require "$MF_WECHAT" 'prepareNavigationSurface:navigationController' \
    'WeChat does not reveal the hidden message surface'
require "$MF_WECHAT" 'activateOpaqueSessionHandle:handleCopy' \
    'WeChat does not re-read anchors after reveal'
require "$MF_WECHAT" 'MFWeChatExistingSurfaceConnector sharedConnector' \
    'WeChat no longer uses the established connector'
require "$MF_PLATFORM" 'prepareNavigationSurface:navigation' \
    'QQ does not reveal the hidden message surface'
require "$MF_PLATFORM" 'activateOpaqueHandle:handleCopy' \
    'QQ does not re-read the current list after reveal'
require "$MF_PLATFORM" 'MFObservedOriginalQQCollectionSelect(delegate' \
    'QQ no longer uses the one established NTMsgList selection route'
require "$MF_PLATFORM" 'route=high-level-transfer' \
    'Douyin direct global transfer was removed'

require "$MF_TRANSPORT" 'MFPlatformQuickReplyUnreadMessageID = 104' \
    'platform unread delta message is missing'
require "$MF_HEADER" 'publishClientUnreadStateChanges:' \
    'platform handle-only client unread API is missing'
require "$MF_HEADER" 'setSpringBoardUnreadState:' \
    'platform background notification unread API is missing'
require "$MF_TRANSPORT" 'MFPlatformNormalizeUnreadChanges' \
    'unread changes are not all-or-none normalized'
require "$MF_TRANSPORT" 'setUnreadStatesByOpaqueHandle:states' \
    'unread Store update is not atomic'
require "$MF_TRANSPORT" 'event=no-change' \
    'same unread state still republishes snapshots'
require "$MF_TRANSPORT" 'selectedUnreadCleared=' \
    'successful activation does not clear the target green ring'

require "$MF_PLATFORM" 'event=qq-listener-registration' \
    'QQ event-driven listener is not registered'
require "$MF_PLATFORM" 'syncListInvoked=0' \
    'QQ still uses the rejected OCI synchronous list'
require "$MF_PLATFORM" 'contacts:&contacts' \
    'QQ unread does not read the authoritative NTMsgList array'
require "$MF_PLATFORM" '@"unreadCnt", "q16@0:8"' \
    'QQ unreadCnt getter is missing'
require "$MF_PLATFORM" '![model isKindOfClass:modelClass]' \
    'Douyin compatible replacement models are still rejected'
require "$MF_PLATFORM" '@"unreadCount", "q16@0:8"' \
    'Douyin unreadCount getter is missing'
require "$MF_PLATFORM" 'publishClientUnreadStateChanges:changes' \
    'foreground model changes do not reach the handle-only transport'
require "$MF_PLATFORM" '@"hasUnread": (session.unreadStateKnown &&' \
    'full platform snapshots discard current unread state'
require "$MF_PLATFORM" 'session.hasUnread) ? @YES : @NO' \
    'full platform snapshots do not emit a strict CFBoolean unread value'
if grep -Fq '@"hasUnread": @(session.unreadStateKnown &&' "$MF_PLATFORM"; then
    echo 'MF global Dock production source test failed: logical AND is boxed as an integer instead of CFBoolean' >&2
    exit 1
fi

require "$MF_NOTIFICATION" 'event=background-bulletin platform=qq' \
    'QQ background unread producer is missing'
require "$MF_NOTIFICATION" 'event=background-bulletin platform=douyin' \
    'Douyin background unread producer is missing'
require "$MF_NOTIFICATION" 'opaqueHandleForNotificationIdentityCandidate' \
    'Douyin has no bounded object-graph fallback'
require "$MF_NOTIFICATION" 'setSpringBoardUnreadState:YES' \
    'background producers do not write the platform Store'

echo 'MF global Dock production source tests passed.'
