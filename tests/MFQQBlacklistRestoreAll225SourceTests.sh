#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_CONTROLLER="$MF_PROJECT_DIR/prefs/MFConversationBlacklistPlatformsController.m"

fail() {
    echo "MFQQBlacklistRestoreAll225 source test failed: $1" >&2
    exit 1
}

require() {
    grep -Fq "$2" "$1" || fail "$3"
}

require "$MF_CONTROLLER" '#import "../QuickReply/Shared/MFQuickReplyPseudonymPreferences.h"' \
    'QQ settings do not import pseudonymous preferences'
require "$MF_CONTROLLER" 'MFQuickReplyPseudonymPreferencesForBundleIdentifier(bundleIdentifier)' \
    'QQ settings lack a platform-isolated branch'
require "$MF_CONTROLLER" 'blacklistedPseudonymsForKeyID:' \
    'QQ settings do not read the stable blacklist count'
require "$MF_CONTROLLER" 'MFConversationBlacklistRestoreAllProperty' \
    'QQ settings do not expose restore-all'
require "$MF_CONTROLLER" 'clearBlacklistedPseudonymsForKeyID:' \
    'restore-all does not clear the QQ v2 blacklist'
# Persistent data shape is covered by MFQQPseudonymousDockPreferencesTests.
# Douyin restores by pseudonym like QQ / WeChat; the per-handle Store path is
# gone (429).
if grep -Fq 'storeForPlatformBundleIdentifier' "$MF_CONTROLLER" ||
   grep -Fq 'MFQuickReplyDock' "$MF_CONTROLLER"; then
    fail 'the retired per-handle Douyin restore path is back'
fi

echo 'MFQQBlacklistRestoreAll225 source tests passed'
