#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_MAKEFILE="$MF_PROJECT_DIR/Makefile"

fail() {
    echo "MFWeChat no-stable-identity-wiring source test failed: $1" >&2
    exit 1
}

excludes() {
    file=$1
    needle=$2
    label=$3
    if grep -Fq -- "$needle" "$file"; then
        fail "$label"
    fi
}

# The user-facing Dock is avatar-only and process-local. The retired username
# HMAC diagnostic files may remain in the tree for historical evidence, but no
# production entrypoint may compile, import, call, cache, log, or route them.
assert_no_stable_identity_wiring() {
    file=$1
    [ -f "$file" ] || fail "active production file is missing: $file"
    excludes "$file" 'MFWeChatStableIdentity' \
        "active production must not import or retain stable-identity diagnostics: $file"
    excludes "$file" 'MFWeChatProbeStableIdentity' \
        "active production must not invoke the retired username getter: $file"
    excludes "$file" 'm_nsUsrName' \
        "active production must not name the retired username selector: $file"
    excludes "$file" 'diagnosticHMACToken' \
        "active production must not retain or log a username-derived token: $file"
}

assert_no_stable_identity_wiring "$MF_PROJECT_DIR/Tweak.xm"
assert_no_stable_identity_wiring \
    "$MF_PROJECT_DIR/QuickReply/MFWeChatConversationAdapter.h"
assert_no_stable_identity_wiring \
    "$MF_PROJECT_DIR/QuickReply/MFWeChatConversationAdapter.m"
assert_no_stable_identity_wiring \
    "$MF_PROJECT_DIR/QuickReply/MFWeChatQuickReplyProbe.h"
assert_no_stable_identity_wiring \
    "$MF_PROJECT_DIR/QuickReply/MFWeChatQuickReplyProbe.m"
assert_no_stable_identity_wiring \
    "$MF_PROJECT_DIR/QuickReply/MFWeChatQuickReplyPassiveNavigationProbe.h"
assert_no_stable_identity_wiring \
    "$MF_PROJECT_DIR/QuickReply/MFWeChatQuickReplyPassiveNavigationProbe.m"
assert_no_stable_identity_wiring \
    "$MF_PROJECT_DIR/QuickReply/MFQuickReplyTransport.h"
assert_no_stable_identity_wiring \
    "$MF_PROJECT_DIR/QuickReply/MFQuickReplyTransport.m"
assert_no_stable_identity_wiring \
    "$MF_PROJECT_DIR/QuickReply/MFQuickSessionDockCoordinator.h"
assert_no_stable_identity_wiring \
    "$MF_PROJECT_DIR/QuickReply/MFQuickSessionDockCoordinator.m"
assert_no_stable_identity_wiring \
    "$MF_PROJECT_DIR/QuickReply/MFWeChatAvatarProvider.h"
assert_no_stable_identity_wiring \
    "$MF_PROJECT_DIR/QuickReply/MFWeChatAvatarProvider.m"
assert_no_stable_identity_wiring \
    "$MF_PROJECT_DIR/QuickReply/MFWeChatExistingSurfaceConnector.h"
assert_no_stable_identity_wiring \
    "$MF_PROJECT_DIR/QuickReply/MFWeChatExistingSurfaceConnector.m"
assert_no_stable_identity_wiring \
    "$MF_PROJECT_DIR/SmallWindow/MFFlymeWindowShellPresenter.h"
assert_no_stable_identity_wiring \
    "$MF_PROJECT_DIR/SmallWindow/MFFlymeWindowShellPresenter.m"
assert_no_stable_identity_wiring \
    "$MF_PROJECT_DIR/SmallWindow/MFSmallWindowService.m"

excludes "$MF_MAKEFILE" 'QuickReply/MFWeChatStableIdentityProbe.m' \
    "the retired username diagnostic must not be linked into the tweak"

echo "MFWeChat no-stable-identity-wiring source tests passed"
