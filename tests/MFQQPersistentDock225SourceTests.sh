#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_CONTROL="$MF_PROJECT_DIR/control"
MF_MAKEFILE="$MF_PROJECT_DIR/Makefile"
MF_PREFS_MAKEFILE="$MF_PROJECT_DIR/prefs/Makefile"
MF_RUNTIME="$MF_PROJECT_DIR/QuickReply/App/MFPlatformQuickReplyRuntime.m"
MF_TRANSPORT="$MF_PROJECT_DIR/QuickReply/Shared/MFPlatformQuickReplyTransport.m"
MF_LIVE="$MF_PROJECT_DIR/QuickReply/Shared/MFQuickReplyLiveDisplayState.m"
MF_PREFERENCES="$MF_PROJECT_DIR/QuickReply/Shared/MFQuickReplyPseudonymPreferences.m"
MF_ACTIVATION="$MF_PROJECT_DIR/QuickReply/App/MFQuickReplyActivationPipeline.inc"

fail() {
    echo "MFQQPersistentDock225 source test failed: $1" >&2
    exit 1
}

require() {
    grep -Fq "$2" "$1" || fail "$3"
}

require_regex() {
    grep -Eq "$2" "$1" || fail "$3"
}

reject() {
    if grep -Fq "$2" "$1"; then fail "$3"; fi
}

require_regex "$MF_CONTROL" '^Version: [0-9]+\.[0-9]+\.[0-9]+-[0-9]+$' \
    'candidate version is outside the numbered package series'
for file in App/MFQQStableSessionPseudonym.m Shared/MFQuickReplyPseudonymPreferences.m; do
    require "$MF_MAKEFILE" "QuickReply/$file" \
        "main target does not compile $file"
done
require "$MF_PREFS_MAKEFILE" \
    '../QuickReply/Shared/MFQuickReplyPseudonymPreferences.m' \
    'Preferences bundle cannot clear QQ v2 blacklist'
require "$MF_TRANSPORT" '@"publish-live-display-v2"' \
    'QQ live protocol is not v2'
require "$MF_LIVE" '@"stableSessionPseudonym"' \
    'live snapshot omits the preference join key'
require "$MF_RUNTIME" '@"stableSessionPseudonym": session.stableSessionPseudonym' \
    'QQ runtime omits stable/current identity separation'
reject "$MF_PREFERENCES" 'peerUIN' \
    'persistent preferences contain raw QQ UIN logic'
reject "$MF_PREFERENCES" 'peerUID' \
    'persistent preferences contain raw QQ UID logic'
reject "$MF_PREFERENCES" 'avatarData' \
    'persistent preferences contain avatar state'
reject "$MF_PREFERENCES" 'nickname' \
    'persistent preferences contain nickname state'
reject "$MF_LIVE" 'MFQuickReplySpringBoardStore' \
    'QQ live v2 reads the legacy snapshot Store'
require "$MF_ACTIVATION" 'provider=commonutil-c2c' \
    '225 removed the validated QQ C2C provider'
require "$MF_ACTIVATION" 'provider=groupremote-group' \
    '225 removed the validated QQ group provider'
reject "$MF_ACTIVATION" 'popToRootViewController' \
    '225 reintroduced QQ list/root fallback'
for source in "$MF_PROJECT_DIR"/SmallWindow/*/*.m; do
    reject "$source" 'MFQuickReplyPseudonymPreferences' \
        '225 leaked preference identity into SmallWindow'
done

echo 'MFQQPersistentDock225 source tests passed'
