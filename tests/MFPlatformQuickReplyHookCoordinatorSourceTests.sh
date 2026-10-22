#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_COORDINATOR_HEADER="$MF_PROJECT_DIR/QuickReply/App/MFPlatformQuickReplyHookCoordinator.h"
MF_COORDINATOR_SOURCE="$MF_PROJECT_DIR/QuickReply/App/MFPlatformQuickReplyHookCoordinator.m"
MF_RUNTIME="$MF_PROJECT_DIR/QuickReply/App/MFPlatformQuickReplyRuntime.m"
MF_MAKEFILE="$MF_PROJECT_DIR/Makefile"

fail() {
    echo "MFPlatform QuickReply hook coordinator source test failed: $1" >&2
    exit 1
}

[ -s "$MF_COORDINATOR_HEADER" ] || fail 'coordinator header is missing'
[ -s "$MF_COORDINATOR_SOURCE" ] || fail 'coordinator implementation is missing'

for required in \
    'MFPlatformQuickReplyHookCoordinatorSink' \
    'startForPlatform:' \
    'bundleIdentifier:' \
    'processGeneration:' \
    'sink:' \
    'stop' \
    'MFPlatformQuickReplyHookKind'; do
    grep -Fq "$required" "$MF_COORDINATOR_HEADER" ||
        fail "coordinator API is missing: $required"
done

for required in \
    'MFPrivateABIInstallHook(' \
    'MFObservedOriginalViewWillAppear' \
    'MFObservedOriginalViewDidAppear' \
    'MFObservedOriginalQQCollectionSelect' \
    'MFObservedOriginalQQAvatarListBind' \
    'MFObservedOriginalQQAvatarLoad' \
    'MFObservedOriginalDouyinSelect' \
    'MFObservedOriginalDouyinListSetChatList' \
    'MFObservedOriginalDouyinChatsUpdatedLegacy' \
    'MFObservedOriginalDouyinChatsUpdated' \
    'MFObservedOriginalDouyinDidLoadAll' \
    'MFObservedOriginalQQGroupRemoteNotificationOpen' \
    'installHooksAttempt:' \
    'generation' \
    'dispatch_after'; do
    grep -Fq "$required" "$MF_COORDINATOR_SOURCE" ||
        fail "coordinator implementation is missing: $required"
done

for required in \
    'MFObservedAvatarCaptureHandlerKey' \
    'MFObservedQQAvatarBindingContextKey' \
    'MFObservedQQAvatarProductionLoadKey' \
    'MFObservedQQAvatarNaturalBindingKey'; do
    grep -Fq "$required" "$MF_COORDINATOR_SOURCE" ||
        fail "associated key is not coordinator-owned: $required"
    if grep -Eq "static[[:space:]]+const[[:space:]]+void[[:space:]]+\\*$required[[:space:]]*=" "$MF_RUNTIME"; then
        fail "runtime still owns associated key: $required"
    fi
done

grep -Fq 'QuickReply/App/MFPlatformQuickReplyHookCoordinator.m' "$MF_MAKEFILE" ||
    fail 'coordinator implementation is not compiled'
if grep -Fq '#if 0' "$MF_RUNTIME"; then
    fail 'Runtime still contains unreachable legacy hook ownership'
fi
if grep -Eq 'MFObservedOriginal|MFObserved[A-Za-z]+Admission|MFObserved[A-Za-z]+Key' \
    "$MF_RUNTIME" "$MF_PROJECT_DIR/QuickReply"/*.inc; then
    fail 'Runtime or QuickReply slices still contain raw hook ownership state'
fi

echo 'MFPlatform QuickReply hook coordinator source tests passed'
