#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_HEADER="$MF_PROJECT_DIR/QuickReply/MFPlatformConversationABIDiagnosticProbe.h"
MF_SOURCE="$MF_PROJECT_DIR/QuickReply/MFPlatformConversationABIDiagnosticProbe.m"
MF_TWEAK="$MF_PROJECT_DIR/Tweak.xm"
MF_MAKEFILE="$MF_PROJECT_DIR/Makefile"
MF_NOTIFICATION="$MF_PROJECT_DIR/SmallWindow/MFNotificationSmallWindowController.m"
MF_NOTIFICATION_PROBE="$MF_PROJECT_DIR/SmallWindow/MFWeChatNotificationIdentityProbe.m"

fail() {
    echo "MFPlatform conversation ABI diagnostic source test failed: $1" >&2
    exit 1
}

contains() {
    file=$1
    needle=$2
    label=$3
    grep -Fq "$needle" "$file" || fail "$label"
}

excludes() {
    file=$1
    needle=$2
    label=$3
    if grep -Fq "$needle" "$file"; then
        fail "$label"
    fi
}

count_exactly() {
    file=$1
    needle=$2
    expected=$3
    label=$4
    actual=$(grep -Fc "$needle" "$file" || true)
    [ "$actual" -eq "$expected" ] ||
        fail "$label (expected $expected, found $actual)"
}

[ -f "$MF_HEADER" ] || fail "probe header is missing"
[ -f "$MF_SOURCE" ] || fail "probe source is missing"

# The package is pinned to the two measured App builds. Any mismatch must stop
# the probe instead of guessing at a private ABI.
for contract in \
    'MFPlatformProbeQQBundle = @"com.tencent.mqq"' \
    'MFPlatformProbeQQProcess = @"QQ"' \
    'MFPlatformProbeQQVersion = @"9.3.35"' \
    'MFPlatformProbeQQBuild = @"9.3.35.609"' \
    'MFPlatformProbeDouyinBundle =' \
    '@"com.ss.iphone.ugc.Aweme"' \
    'MFPlatformProbeDouyinProcess = @"Aweme"' \
    'MFPlatformProbeDouyinVersion = @"39.9.0"' \
    'MFPlatformProbeDouyinBuild = @"399017"' \
    'if (!exactQQ && !exactDouyin)' \
    'failClosed=1 metadataOnly=1'
do
    contains "$MF_SOURCE" "$contract" \
        "exact-build fail-closed contract is missing: $contract"
done

count_exactly "$MF_MAKEFILE" \
    'QuickReply/MFPlatformConversationABIDiagnosticProbe.m' 1 \
    "Makefile must link exactly one platform diagnostic probe"
count_exactly "$MF_TWEAK" \
    '#import "QuickReply/MFPlatformConversationABIDiagnosticProbe.h"' 1 \
    "Tweak must import the platform probe exactly once"
count_exactly "$MF_TWEAK" \
    '[[MFPlatformConversationABIDiagnosticProbe sharedProbe] start];' 1 \
    "Tweak must start the platform probe exactly once"

# Runtime observation is limited to public UIKit page/list state and Objective-C
# metadata. Candidate names are inventory inputs, never behavior invocations.
for contract in \
    'UIViewController.class, @selector(viewDidAppear:)' \
    'method_setImplementation(' \
    'UITableView.class' \
    'UICollectionView.class' \
    'tableView.visibleCells' \
    'collectionView.visibleCells' \
    'method_getTypeEncoding' \
    'method_getNumberOfArguments' \
    'method_getImplementation' \
    'dladdr' \
    'MFPlatformProbeMaximumObservedPages = 160' \
    'MFPlatformProbeMaximumViewNodes = 128' \
    'MFPlatformProbeMaximumViewDepth = 6' \
    'MFPlatformProbeMaximumMethodsPerClass = 80' \
    'metadataOnly=1 privateInvocation=0 identityRead=0'
do
    contains "$MF_SOURCE" "$contract" \
        "bounded public metadata contract is missing: $contract"
done

for candidate in \
    'AIOBaseChatViewController' \
    'AIOC2CChatViewController' \
    'NTKernelAdapter.RecentContactService' \
    'AIOChatServiceModule.AIOChatService' \
    'AWEIMMessageTabViewController' \
    'AWEIMChatListViewController' \
    'AWEIMConversationViewController' \
    'AWEIMMessageListEnterChatInterface' \
    'AWEIMAvatarCacheManager'
do
    contains "$MF_SOURCE" "$candidate" \
        "measured static candidate is missing: $candidate"
done

# No App-private getter, identity/content read, transport, Dock mutation, or
# navigation action is legal in this first diagnostic package.
for forbidden in \
    objc_msgSend \
    performSelector \
    NSInvocation \
    valueForKey \
    object_getIvar \
    class_getInstanceVariable \
    internalUsername \
    messageContent \
    contentText \
    MFQuickReplyTransport \
    MFQuickReplySpringBoardStore \
    MFQuickSessionDockCoordinator \
    pushViewController \
    popViewController \
    presentViewController \
    dismissViewController \
    openURL \
    writeToFile
do
    excludes "$MF_SOURCE" "$forbidden" \
        "metadata-only App probe contains forbidden behavior: $forbidden"
done

contains "$MF_SOURCE" \
    'identityLogged=0 nicknameLogged=0 avatarBytesLogged=0 contentCaptured=0 navigationMutated=0' \
    "startup log must publish the full privacy and behavior boundary"
excludes "$MF_SOURCE" '%p' \
    "probe must not log raw object addresses"

# QQ/Douyin notification diagnostics reuse the bounded schema walker with no
# matcher. They may report field paths/types/lengths, but cannot match, persist,
# route, activate, or execute a notification action.
for contract in \
    'MFNotificationQQBundleIdentifier = @"com.tencent.mqq"' \
    'MFNotificationDouyinBundleIdentifier =' \
    'MFWeChatNotificationIdentityDiagnostic(rootObject, nil)' \
    'source ?: @""' \
    'metadataOnly=1 appPrivateInvocation=0 identityLogged=0 nicknameLogged=0 bodyLogged=0 contentCaptured=0 systemActionExecuted=0 storeMutated=0' \
    'bulletin, sectionIdentifier, @"bulletin"' \
    'requestPresenter, sectionIdentifier, @"banner"'
do
    contains "$MF_NOTIFICATION" "$contract" \
        "value-free notification schema contract is missing: $contract"
done

for selector in \
    'threadIdentifier' \
    'targetContentIdentifier' \
    'categoryIdentifier'
do
    contains "$MF_NOTIFICATION_PROBE" "$selector" \
        "notification schema selector is missing: $selector"
done

echo "MFPlatform conversation ABI diagnostic source tests passed"
