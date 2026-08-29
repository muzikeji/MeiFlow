#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_SOURCE="$MF_PROJECT_DIR/QuickReply/MFWeChatUnreadEventProbe.m"
MF_HEADER="$MF_PROJECT_DIR/QuickReply/MFWeChatUnreadEventProbe.h"
MF_ADAPTER="$MF_PROJECT_DIR/QuickReply/MFWeChatConversationAdapter.m"
MF_ADAPTER_HEADER="$MF_PROJECT_DIR/QuickReply/MFWeChatConversationAdapter.h"
MF_PROBE="$MF_PROJECT_DIR/QuickReply/MFWeChatQuickReplyProbe.m"
MF_MAKEFILE="$MF_PROJECT_DIR/Makefile"

fail() {
    echo "MFWeChat unread-event probe source test failed: $1" >&2
    exit 1
}

contains() {
    grep -Fq -- "$2" "$1" || fail "$3"
}

excludes() {
    if grep -Fq -- "$2" "$1"; then
        fail "$3"
    fi
}

assert_sequence() {
    file=$1
    first=$2
    second=$3
    third=$4
    label=$5
    awk -v first="$first" -v second="$second" -v third="$third" '
        stage == 0 && index($0, first) > 0 { stage = 1; next }
        stage == 1 && index($0, second) > 0 { stage = 2; next }
        stage == 2 && index($0, third) > 0 { stage = 3 }
        END { if (stage != 3) exit 1 }
    ' "$file" || fail "$label"
}

for file in "$MF_SOURCE" "$MF_HEADER" "$MF_ADAPTER" \
            "$MF_ADAPTER_HEADER" "$MF_PROBE" "$MF_MAKEFILE"
do
    [ -f "$file" ] || fail "required file is missing: $file"
done

contains "$MF_MAKEFILE" 'QuickReply/MFWeChatUnreadEventProbe.m' \
    "production Makefile must link the unread-event probe"
contains "$MF_PROBE" '[[MFWeChatUnreadEventProbe sharedProbe] start];' \
    "the exact WeChat root probe must start the unread-event probe"
contains "$MF_SOURCE" '#import "MFQuickReplyPlatform.h"' \
    "event hooks must import centralized platform identity"
contains "$MF_SOURCE" 'MFQuickReplyCurrentProcessMatchesPlatform(' \
    "event hooks must use centralized platform process identity"
contains "$MF_SOURCE" 'MFQuickReplyPlatformWeChat' \
    "event hooks must request exact WeChat process identity"
for obsolete in MFUnreadEventBundleIdentifier MFUnreadEventVersion \
                MFUnreadEventBuild CFBundleShortVersionString \
                CFBundleVersion 8.0.75; do
    excludes "$MF_SOURCE" "$obsolete" \
        "event hooks must not retain version admission token $obsolete"
done
contains "$MF_SOURCE" 'MFUnreadNotifyNewMsgTypes =' \
    "new-message hook must own a fixed ABI"
contains "$MF_SOURCE" '"v32@0:8@16q24"' \
    "new-message hook must match the device-observed type encoding"
contains "$MF_SOURCE" 'MFUnreadNotifyNewMsgOffset = 64870864' \
    "new-message hook must match the device-observed implementation"
contains "$MF_SOURCE" 'MFUnreadCountChangeTypes =' \
    "unread-count hook must own a fixed ABI"
contains "$MF_SOURCE" '"v24@0:8@16"' \
    "unread-count hook must match the device-observed type encoding"
contains "$MF_SOURCE" 'MFUnreadCountChangeOffset = 64941972' \
    "unread-count hook must match the device-observed implementation"
contains "$MF_SOURCE" 'owner == cls' \
    "event hooks must require the direct MMNewSessionMgr owner"
contains "$MF_SOURCE" '[image isEqualToString:@"WeChat"]' \
    "event hooks must require the exact implementation image"
contains "$MF_SOURCE" 'MSHookMessageEx' \
    "event probe must install only contract-gated Objective-C hooks"
contains "$MF_SOURCE" 'MFUnreadNotifyAdmission' \
    "new-message event delivery must have a post-install admission gate"
contains "$MF_SOURCE" 'MFUnreadCountAdmission' \
    "unread-count event delivery must have a post-install admission gate"
contains "$MF_SOURCE" 'original == implementation' \
    "hook admission must require the returned predecessor to match"
assert_sequence "$MF_SOURCE" \
    'original(receiver, selector, messageObject, notifyFlag);' \
    'MFUnreadEmitEvent(@"notify-new-msg"' \
    'static void MFUnreadHookCountChange' \
    "new-message hook must call original before requesting a debounce"
assert_sequence "$MF_SOURCE" \
    'original(receiver, selector, changeObject);' \
    'MFUnreadEmitEvent(@"unread-count-change"' \
    '@implementation MFWeChatUnreadEventProbe' \
    "unread-count hook must call original before requesting a debounce"
assert_sequence "$MF_SOURCE" \
    'static void MFUnreadEmitEvent' \
    'quick-reply-unread-event event=observed' \
    'noteForegroundUnreadStateMayHaveChanged' \
    "the event edge must log only aggregate evidence before debouncing"
contains "$MF_SOURCE" \
    'argumentRead=0 identityLogged=0 unreadCountsLogged=0 contentCaptured=0' \
    "hook diagnostics must not inspect arguments, identities, counts or content"
excludes "$MF_SOURCE" 'valueForKey:' \
    "event hooks must not inspect private fields through KVC"
excludes "$MF_SOURCE" 'object_getIvar' \
    "event hooks must not inspect private ivars"
contains "$MF_ADAPTER" 'MFWeChatUnreadEventDebounceInterval = 0.18' \
    "event bursts must use the confirmed short debounce"
contains "$MF_ADAPTER_HEADER" \
    '- (void)noteForegroundUnreadStateMayHaveChanged;' \
    "the event probe must have a narrow trigger-only adapter entry"
excludes "$MF_ADAPTER" 'MFWeChatUnreadRefreshInterval' \
    "the final event-driven implementation must remove periodic unread polling"
excludes "$MF_ADAPTER" 'scheduleForegroundUnreadRefreshForGeneration' \
    "the final event-driven implementation must not retain a periodic loop"

echo "MFWeChat unread-event probe source tests passed"
