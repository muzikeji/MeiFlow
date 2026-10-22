#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_COORDINATOR="$MF_PROJECT_DIR/QuickReply/App/MFGlobalDockActivationCoordinator.m"
MF_WECHAT="$MF_PROJECT_DIR/QuickReply/WeChat/MFWeChatSourceRelativeRouter.m"
MF_PLATFORM=$(mktemp /private/tmp/mf-platform-global-dock.XXXXXX)
trap 'rm -f "$MF_PLATFORM"' EXIT HUP INT TERM
sh "$MF_TEST_DIR/materialize_local_includes.sh" \
    "$MF_PROJECT_DIR/QuickReply/App/MFPlatformQuickReplyRuntime.m" \
    > "$MF_PLATFORM"
MF_TRANSPORT="$MF_PROJECT_DIR/QuickReply/Shared/MFPlatformQuickReplyTransport.m"
MF_HEADER="$MF_PROJECT_DIR/QuickReply/Shared/MFPlatformQuickReplyTransport.h"
MF_NOTIFICATION="$MF_PROJECT_DIR/Notification/MFNotificationSmallWindowController.m"
MF_NOTIFICATION_LOOKUP="$MF_PROJECT_DIR/Notification/MFNotificationConversationLookup.m"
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

require "$MF_MAKEFILE" 'QuickReply/App/MFGlobalDockActivationCoordinator.m' \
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
require "$MF_COORDINATOR" 'event=return-origin-captured' \
    'the original App tab is not captured for Dock return'
require "$MF_COORDINATOR" 'returnActivationInFlight' \
    'conversation replacement can restore the origin too early'
require "$MF_COORDINATOR" 'stack.count == 1' \
    'origin restoration is not gated by the exact native list root'
require "$MF_COORDINATOR" '@"return-origin-restored"' \
    'the committed Dock return transaction is never consumed'
require "$MF_COORDINATOR" 'originChild == targetChild' \
    'same-tab activations incorrectly create a return transaction'
if grep -Fq 'objc_msgSend' "$MF_COORDINATOR" ||
   grep -Eq 'jumpToChat|jumpToAIO|transferToMessage' "$MF_COORDINATOR"; then
    echo 'MF global Dock production source test failed: coordinator owns a platform-private route' >&2
    exit 1
fi

require "$MF_WECHAT" \
    '@"PushOtherBaseMsgControllerByContact:navigationController:animated:"' \
    'WeChat source-relative native route is missing'
require "$MF_WECHAT" 'return-context-active' \
    'WeChat does not block nested B-to-C Dock routing'
require "$MF_WECHAT" 'sourceStackCount + 1' \
    'WeChat does not require a single native push layer'
require "$MF_WECHAT" 'nativeBackOwned=1 sourceRestored=1' \
    'WeChat does not close the transaction on native Back to the source'
if grep -Eq 'prepareNavigationSurface|MFWeChatExistingSurfaceConnector|PushLogicControllerByContact|popToRootViewController|selectRow' "$MF_WECHAT"; then
    echo 'MF global Dock production source test failed: WeChat retained a list/root/short fallback' >&2
    exit 1
fi
require "$MF_PLATFORM" 'prepareNativeRouteContextForSurface:' \
    'QQ does not prepare its App-native route without revealing the list'
require "$MF_PLATFORM" 'provider=commonutil-c2c' \
    'QQ C2C no longer uses its validated App-native provider'
require "$MF_PLATFORM" 'provider=groupremote-group' \
    'QQ group no longer uses its validated App-native provider'
require "$MF_PLATFORM" 'restoreOriginIfNavigationWillRevealRoot:' \
    'QQ does not restore a cross-tab origin before list display'
require "$MF_PLATFORM" 'restoreOriginIfNavigationReturnedToRoot:' \
    'QQ list return lost its viewDidAppear fallback'
require "$MF_PLATFORM" 'route=high-level-transfer' \
    'Douyin direct global transfer was removed'
require "$MF_PLATFORM" 'route=unique-high-level' \
    'Douyin Dock still owns more than one production route'
require "$MF_PLATFORM" 'event=douyin-global-route-rejected reason=request-in-flight' \
    'Douyin can invoke a second global route before the first settles'
require "$MF_PLATFORM" 'event=douyin-return-transaction-cleared' \
    'Douyin retains a completed return transaction after the origin reappears'
require "$MF_PLATFORM" 'event=douyin-return-before-transfer' \
    'Douyin repeated-transfer source structure is not diagnosed'
require "$MF_PLATFORM" 'event=douyin-return-after-settled' \
    'Douyin repeated-transfer settled structure is not diagnosed'
require "$MF_PLATFORM" 'returnStructureOnly=1 navigationMutated=0' \
    'Douyin return diagnostics unexpectedly mutate navigation'
require "$MF_PLATFORM" 'event=douyin-return-destination-bound' \
    'Douyin settled identity is not bound to the outer native chat top'
require "$MF_PLATFORM" 'previousDestination == source' \
    'Douyin compaction can remove a non-Dock intermediate controller'
require "$MF_PLATFORM" 'destinationStack.count ==' \
    'Douyin compaction does not require exact one-controller stack growth'
require "$MF_PLATFORM" 'setViewControllers:compacted' \
    'Douyin does not remove the previous Dock-created chat after settle'
require "$MF_PLATFORM" 'compactionAccepted' \
    'Douyin stack compaction has no post-mutation acceptance check'
require "$MF_PLATFORM" 'scheduleDouyinCompactionForAppearedController:' \
    'Douyin compaction is not deferred until the outer chat appears'
require "$MF_PLATFORM" 'animateAlongsideTransition:nil' \
    'Douyin compaction can race the native push transition'
require "$MF_PLATFORM" 'event=douyin-return-compaction' \
    'post-transition Douyin compaction is not auditable'
require "$MF_PLATFORM" 'viewDidAppear=1 nextMainTurn=1' \
    'Douyin compaction is not delayed beyond viewDidAppear'

require "$MF_TRANSPORT" 'MFPlatformQuickReplyUnreadMessageID = 104' \
    'platform unread delta message is missing'
require "$MF_HEADER" 'publishClientUnreadStateChanges:' \
    'platform handle-only client unread API is missing'
require "$MF_HEADER" 'enqueueNotificationUnreadForBundleIdentifier:' \
    'platform background notification unread API is missing'
require "$MF_TRANSPORT" 'MFPlatformNormalizeUnreadChanges' \
    'unread changes are not all-or-none normalized'
require "$MF_TRANSPORT" 'state.liveUnreadOverridesByHandle[change[@"opaqueHandle"]] =' \
    'unread changes do not reach the live snapshot overrides'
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
# Live-v2 items (QQ and Douyin) carry the current unread bit (429: the
# record publication is gone).
require "$MF_PLATFORM" '@"hasUnread": session.unreadStateKnown && session.hasUnread ?' \
    'full platform snapshots discard current unread state'
require "$MF_PLATFORM" 'session.hasUnread ? @YES : @NO' \
    'full platform snapshots do not emit a strict CFBoolean unread value'
if grep -Fq '@"hasUnread": @(session.unreadStateKnown &&' "$MF_PLATFORM"; then
    echo 'MF global Dock production source test failed: logical AND is boxed as an integer instead of CFBoolean' >&2
    exit 1
fi

require "$MF_NOTIFICATION" 'enqueueNotificationUnreadForBundleIdentifier:' \
    'QQ background unread producer is missing'
require "$MF_NOTIFICATION" 'MFQuickReplyPlatformFromBundleIdentifier(sectionIdentifier))' \
    'QQ background unread completion is not platform isolated'
# Douyin's background unread goes through the same challenge queue (425);
# SpringBoard no longer marks a stored record itself.
require "$MF_NOTIFICATION_LOOKUP" '[bundleIdentifier isEqualToString:MFLookupDouyinBundleIdentifier]) {' \
    'Douyin background unread is not routed through the challenge queue'
require "$MF_NOTIFICATION_LOOKUP" 'MFNotificationIdentityChallengeDiagnostic(' \
    'Douyin has no bounded object-graph fallback'
if grep -Fq 'setSpringBoardUnreadState:YES' "$MF_NOTIFICATION"; then
    echo 'MF global Dock production source test failed: notification code still writes the legacy Store' >&2
    exit 1
fi

echo 'MF global Dock production source tests passed.'
