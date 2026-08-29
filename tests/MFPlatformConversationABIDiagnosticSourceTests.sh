#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_HEADER="$MF_PROJECT_DIR/QuickReply/MFPlatformConversationABIDiagnosticProbe.h"
MF_SOURCE="$MF_PROJECT_DIR/QuickReply/MFPlatformConversationABIDiagnosticProbe.m"
MF_TWEAK="$MF_PROJECT_DIR/Tweak.xm"
MF_MAKEFILE="$MF_PROJECT_DIR/Makefile"

fail() {
    echo "MFPlatform conversation ABI diagnostic source test failed: $1" >&2
    exit 1
}

contains() {
    file=$1
    needle=$2
    label=$3
    grep -Fq -- "$needle" "$file" || fail "$label"
}

reject() {
    file=$1
    needle=$2
    label=$3
    if grep -Fq -- "$needle" "$file"; then
        fail "$label"
    fi
}

[ -f "$MF_HEADER" ] || fail "probe header is missing"
[ -f "$MF_SOURCE" ] || fail "probe source is missing"

# This observer is compiled as a passive child of the centralized runtime;
# the historical getter diagnostic is deliberately absent from production.
contains "$MF_MAKEFILE" \
    'QuickReply/MFPlatformConversationABIDiagnosticProbe.m' \
    'passive ABI observer is not compiled'
[ "$(grep -Fc 'QuickReply/MFPlatformConversationABIDiagnosticProbe.m' "$MF_MAKEFILE")" -eq 1 ] ||
    fail 'passive ABI observer must be compiled exactly once'
reject "$MF_MAKEFILE" \
    'QuickReply/MFPlatformConversationGetterDiagnosticProbe.m' \
    'getter diagnostic remains compiled'
reject "$MF_TWEAK" \
    'MFPlatformConversationABIDiagnosticProbe' \
    'passive ABI observer must not start from Tweak'
contains "$MF_HEADER" '- (void)startPassiveForPlatform:(MFQuickReplyPlatform)platform;' \
    'passive start API is missing from the public header'
contains "$MF_HEADER" '- (void)observeViewControllerDidAppear:(UIViewController *)controller;' \
    'passive observation API is missing from the public header'

for contract in \
    'MFQuickReplyCurrentProcessMatchesPlatform(platform)' \
    'platform != MFQuickReplyPlatformQQ &&' \
    'platform != MFQuickReplyPlatformDouyin' \
    'MFPlatformProbeMaximumObservedPages = 24' \
    'MFPlatformProbeMaximumListSnapshots = 8' \
    'MFPlatformProbeMaximumViewNodes = 128' \
    'MFPlatformProbeMaximumViewDepth = 6' \
    'MFPlatformProbeMaximumNavigationDepth = 12' \
    'MFPlatformProbeMaximumTopologyClasses = 4' \
    'MFPlatformProbeMaximumMethodsPerClass = 24' \
    'MFPlatformProbeMaximumPropertiesPerClass = 24' \
    'startup-600ms' \
    'startup-4000ms' \
    'if (self.candidateScanSequence >= 2)' \
    'if (!exactCandidate &&' \
    'unavailableExactCandidateClassNames'
do
    contains "$MF_SOURCE" "$contract" \
        "passive observer contract is missing: $contract"
done

# Runtime observation is limited to public UIKit page/list state and Objective-C
# metadata. It owns no hook and reads no App version/build metadata.
for contract in \
    'UITableView.class' \
    'UICollectionView.class' \
    'tableView.visibleCells' \
    'collectionView.visibleCells' \
    'method_getTypeEncoding' \
    'method_getNumberOfArguments' \
    'method_getImplementation' \
    'dladdr' \
    'class_copyPropertyList' \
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
    reject "$MF_SOURCE" "$forbidden" \
        "metadata-only App probe contains forbidden behavior: $forbidden"
done

for forbidden in \
    'MFPlatformProbeOriginalViewDidAppear' \
    'MFPlatformProbeViewDidAppearHook' \
    'MFPlatformProbeViewDidAppearContract' \
    'method_setImplementation' \
    'MSHookMessageEx' \
    '@selector(viewDidAppear:)' \
    'CFBundleShortVersionString' \
    'CFBundleVersion' \
    'infoDictionary' \
    'version=' \
    'build='
do
    reject "$MF_SOURCE" "$forbidden" \
        "passive observer retains forbidden hook or version/build path: $forbidden"
done

contains "$MF_SOURCE" \
    'identityLogged=0 nicknameLogged=0 avatarBytesLogged=0 contentCaptured=0 navigationMutated=0' \
    "startup log must publish the full privacy and behavior boundary"
reject "$MF_SOURCE" '%p' \
    "probe must not log raw object addresses"

echo "MFPlatform conversation ABI diagnostic source tests passed"
