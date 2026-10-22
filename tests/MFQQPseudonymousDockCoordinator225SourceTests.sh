#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_COORDINATOR="$MF_PROJECT_DIR/QuickReply/SpringBoard/MFQuickSessionDockCoordinator.m"
MF_VIEW="$MF_PROJECT_DIR/QuickReply/SpringBoard/MFQuickSessionDockView.m"

fail() {
    echo "MFQQPseudonymousDockCoordinator225 source test failed: $1" >&2
    exit 1
}

require() {
    grep -Fq "$2" "$1" || fail "$3"
}

require "$MF_COORDINATOR" '#import "../Shared/MFQuickReplyPseudonymPreferences.h"' \
    'coordinator does not import the pseudonymous preference boundary'
require "$MF_COORDINATOR" 'NSString *pseudonymKeyID' \
    'coordinator does not retain the current key ID'
require "$MF_COORDINATOR" 'NSData *pinnedStableSessionPseudonym' \
    'coordinator does not retain the stable pin'
require "$MF_COORDINATOR" 'blacklistedStableSessionPseudonyms;' \
    'coordinator does not retain the stable blacklist'
require "$MF_COORDINATOR" 'bindPseudonymKeyID:' \
    'snapshot consumption does not bind/rotate the preference namespace'
require "$MF_COORDINATOR" 'MFQuickReplyProjectPseudonymousLiveDockItems' \
    'live projection bypasses stable preferences'
require "$MF_COORDINATOR" 'togglePinnedPseudonym:' \
    'three-second pin does not toggle stable state'
require "$MF_COORDINATOR" 'addBlacklistedPseudonym:' \
    'downward blacklist does not save stable state'
require "$MF_COORDINATOR" 'preferenceActionsAvailable:preferenceActionsAvailable' \
    'View preference gate is not derived from an authoritative v2 snapshot'
require "$MF_VIEW" 'if (!currentItem.isPinned) {' \
    'unpin still locally moves the item back to slot zero'

echo 'MFQQPseudonymousDockCoordinator225 source tests passed'
