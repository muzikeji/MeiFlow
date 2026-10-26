#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_CONTROLLER="$MF_PROJECT_DIR/prefs/MFConversationBlacklistPlatformsController.m"
MF_PREFS_MAKEFILE="$MF_PROJECT_DIR/prefs/Makefile"
MF_MAIN_MAKEFILE="$MF_PROJECT_DIR/Makefile"
MF_PROFILE="$MF_PROJECT_DIR/layout/Library/libSandy/MeiFlowQuickReplyQQ.plist"

fail() {
    echo "MFQQ blacklist individual restore 232 source test failed: $1" >&2
    exit 1
}

require() {
    grep -Fq "$2" "$1" || fail "$3"
}

require "$MF_PROFILE" '<string>com.apple.Preferences</string>' \
    'Preferences is not allowed to connect to the QQ preview port'
require "$MF_MAIN_MAKEFILE" 'QuickReply/Shared/MFQQBlacklistLivePreview.m' \
    'SpringBoard target does not compile the QQ preview filter'
require "$MF_PREFS_MAKEFILE" 'MFQQBlacklistLivePreviewClient.m' \
    'Preferences target does not compile the asynchronous preview client'
require "$MF_PREFS_MAKEFILE" '../QuickReply/Shared/MFQQBlacklistLivePreview.m' \
    'Preferences target does not compile the strict preview contract'
require "$MF_CONTROLLER" 'MFQuickReplyFetchBlacklistLivePreview(' \
    'QQ settings do not fetch the current avatar and nickname asynchronously'
require "$MF_CONTROLLER" 'MFQQBlacklistSettingsRows(' \
    'QQ settings do not create one row per pseudonymous blacklist entry'
require "$MF_CONTROLLER" 'row[@"nickname"]' \
    'QQ settings do not render the current nickname'
require "$MF_CONTROLLER" 'MFLiveCircularAvatarImage(row[@"avatarData"])' \
    'QQ settings does not apply the approved avatar rendering helper'
require "$MF_CONTROLLER" 'MFLiveCircularAvatarImage' \
    'QQ settings do not normalize the live avatar for the native settings row'
require "$MF_CONTROLLER" 'CGSizeMake(36.0, 36.0)' \
    'QQ settings avatar does not reserve vertical row spacing'
# 449: QQ and Douyin publish their avatars as circles on an opaque square
# (the Apps draw circular avatars; the snapshot context is opaque, so the
# corners are black). A rounded-square mask showed those corners next to
# WeChat's square avatar; the Dock already draws every platform as a circle,
# and the settings rows now do the same (replaces the 232 decision).
require "$MF_CONTROLLER" 'bezierPathWithOvalInRect:bounds' \
    'QQ settings avatar does not use the circular mask shared with the Dock'
if grep -Fq 'bezierPathWithRoundedRect:bounds' "$MF_CONTROLLER"; then
    fail 'QQ settings avatar still uses the rounded-square mask that exposes opaque corners'
fi
require "$MF_CONTROLLER" 'removeBlacklistedPseudonym:pseudonym' \
    'QQ settings do not restore only the selected pseudonym'
require "$MF_CONTROLLER" 'MFConversationBlacklistRestoreAllProperty' \
    'QQ settings removed the restore-all fallback'

restore_line=$(grep -n '\[liveSpecifiers addObject:restoreAll\]' \
    "$MF_CONTROLLER" | head -n 1 | cut -d: -f1)
rows_line=$(grep -n '\[liveSpecifiers addObject:rowSpecifier\]' \
    "$MF_CONTROLLER" | head -n 1 | cut -d: -f1)
[ -n "$restore_line" ] && [ -n "$rows_line" ] && \
    [ "$restore_line" -lt "$rows_line" ] || \
    fail 'restore-all must appear before individual QQ session rows'

echo 'MFQQ blacklist individual restore 232 source tests passed'
