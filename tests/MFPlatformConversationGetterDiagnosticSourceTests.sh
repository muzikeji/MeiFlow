#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_HEADER="$MF_PROJECT_DIR/QuickReply/MFPlatformConversationGetterDiagnosticProbe.h"
MF_SOURCE="$MF_PROJECT_DIR/QuickReply/MFPlatformConversationGetterDiagnosticProbe.m"
MF_BRIDGE_H="$MF_PROJECT_DIR/Runtime/MFInterprocessBridgeCore.h"
MF_BRIDGE_M="$MF_PROJECT_DIR/Runtime/MFInterprocessBridgeCore.m"
MF_NOTIFICATION="$MF_PROJECT_DIR/SmallWindow/Interaction/MFNotificationSmallWindowController.m"
MF_TWEAK="$MF_PROJECT_DIR/Tweak.xm"
MF_MAKEFILE="$MF_PROJECT_DIR/Makefile"

fail() {
    echo "MFPlatform conversation getter diagnostic source test failed: $1" >&2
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

for file in "$MF_HEADER" "$MF_SOURCE"; do
    [ -f "$file" ] || fail "missing getter probe source: $file"
done

for contract in \
    'MFGetterProbeQQBundle = @"com.tencent.mqq"' \
    'MFGetterProbeQQProcess = @"QQ"' \
    'MFGetterProbeQQVersion = @"9.3.35"' \
    'MFGetterProbeQQBuild = @"9.3.35.609"' \
    'MFGetterProbeDouyinBundle =' \
    '@"com.ss.iphone.ugc.Aweme"' \
    'MFGetterProbeDouyinProcess = @"Aweme"' \
    'MFGetterProbeDouyinVersion = @"39.9.0"' \
    'MFGetterProbeDouyinBuild = @"399017"' \
    'if (!exactQQ && !exactDouyin)' \
    'failClosed=1 privateInvocation=0'
do
    contains "$MF_SOURCE" "$contract" \
        "exact-build fail-closed contract is missing: $contract"
done

contains "$MF_MAKEFILE" \
    'QuickReply/MFPlatformConversationGetterDiagnosticProbe.m' \
    "getter probe must be linked in the diagnostic package"
contains "$MF_TWEAK" \
    '#import "QuickReply/MFPlatformConversationGetterDiagnosticProbe.h"' \
    "Tweak must import the getter probe"
contains "$MF_TWEAK" \
    '[[MFPlatformConversationGetterDiagnosticProbe sharedProbe]' \
    "Tweak must start the getter probe"

for contract in \
    'MFGetterProbeDouyinController =' \
    '@"AWEIMMessageListViewController"' \
    'MFGetterProbeDouyinImage = @"AwemeCore"' \
    'MFGetterProbeDouyinConversationIDOffset = 513169468' \
    'MFGetterProbeDouyinConversationShortIDOffset = 513169540' \
    '[self invokeDouyinGetter:@"msg_conversationID"' \
    '[self invokeDouyinGetter:@"msg_conversationShortID"' \
    'strcmp(types, "@16@0:8") == 0' \
    'method_getNumberOfArguments(method) == 2' \
    'offset == expectedOffset' \
    'douyinGetterCount=2' \
    'rawValueLogged=0 identityLogged=0 nicknameLogged=0 contentCaptured=0'
do
    contains "$MF_SOURCE" "$contract" \
        "Douyin two-getter boundary is missing: $contract"
done

for contract in \
    'C2CAIOChatViewController' \
    'GroupAIOChat.GroupAIOChatViewController' \
    'MFGetterProbeQQControllerOwner =' \
    '@"NTAIOChat.NTAIOChatViewController"' \
    'MFGetterProbeQQContextClass =' \
    '@"AIOChatParameter.AIOChatContext"' \
    'MFGetterProbeQQContextGetterOffset = 134031840' \
    '@"getAIOChatContext"' \
    '@"peerUid"' \
    '@"peerUin"' \
    'class_copyMethodList' \
    'MFGetterProbeMaximumQQMetadataRows = 80' \
    'privateGetterInvocationBounded=1' \
    'qqGetterCount=3' \
    'navigationMutated=0 storeMutated=0 dockMutated=0'
do
    contains "$MF_SOURCE" "$contract" \
        "QQ bounded context getter boundary is missing: $contract"
done

for forbidden in \
    objc_msgSend \
    performSelector \
    NSInvocation \
    valueForKey \
    object_getIvar \
    class_getInstanceVariable \
    pushViewController \
    popViewController \
    presentViewController \
    dismissViewController \
    jumpToSpecifyRecentContact \
    MFQuickReplySpringBoardStore \
    MFQuickSessionDockCoordinator \
    writeToFile
do
    excludes "$MF_SOURCE" "$forbidden" \
        "getter diagnostic contains forbidden behavior: $forbidden"
done
excludes "$MF_SOURCE" '%p' \
    "getter diagnostic must not log raw object addresses"

for contract in \
    'MFBridgeFetchConversationDiagnosticKeyMessageID = 5' \
    'MFBridgeCompareConversationDiagnosticMessageID = 6' \
    'MFBridgeConversationDiagnosticFingerprintKey' \
    'arc4random_buf(fingerprintKey.mutableBytes' \
    'key.length != 32' \
    'CCHmac(kCCHmacAlgSHA256' \
    'prepareConversationDiagnosticFingerprintForBundleIdentifier' \
    'conversationDiagnosticFingerprintForCandidate' \
    'recordConversationDiagnosticNotificationThread' \
    'compareConversationDiagnosticCandidates' \
    'keyLogged=0 identityLogged=0 contentCaptured=0'
do
    contains "$MF_BRIDGE_M" "$contract" \
        "shared process-ephemeral fingerprint contract is missing: $contract"
done
contains "$MF_BRIDGE_H" \
    'prepareConversationDiagnosticFingerprintForBundleIdentifier' \
    "bridge header must expose diagnostic key preparation"
contains "$MF_BRIDGE_H" \
    'conversationDiagnosticFingerprintForCandidate' \
    "bridge header must expose value-free fingerprinting"
contains "$MF_BRIDGE_H" \
    'recordConversationDiagnosticNotificationThread' \
    "bridge header must expose bounded thread recording"
contains "$MF_BRIDGE_H" \
    'compareConversationDiagnosticCandidates' \
    "bridge header must expose relationship comparison"

for contract in \
    'MFNotificationQQBundleIdentifier = @"com.tencent.mqq"' \
    'MFNotificationDouyinBundleIdentifier =' \
    'conversationDiagnosticFingerprintForCandidate:candidate' \
    'MFNotificationThreadIdentifierFromRequestPresenter' \
    'recordConversationDiagnosticNotificationThread:'
do
    contains "$MF_NOTIFICATION" "$contract" \
        "QQ/Douyin notification fingerprint wiring is missing: $contract"
done

for forbidden in \
    'fingerprintKey=%@' \
    'candidate=%@' \
    'conversationID=%@' \
    'threadIdentifier=%@'
do
    excludes "$MF_BRIDGE_M" "$forbidden" \
        "bridge must not log diagnostic key or identity value: $forbidden"
    excludes "$MF_SOURCE" "$forbidden" \
        "getter probe must not log raw identity value: $forbidden"
done

echo "MFPlatform conversation getter diagnostic source tests passed"
