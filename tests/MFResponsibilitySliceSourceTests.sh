#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_PLATFORM_ROOT="$MF_PROJECT_DIR/QuickReply/MFObservedPlatformQuickReplyProbe.m"
MF_SERVICE_ROOT="$MF_PROJECT_DIR/SmallWindow/MFSmallWindowService.m"

fail() {
    echo "MF responsibility-slice source test failed: $1" >&2
    exit 1
}

require_include() {
    root=$1
    include_name=$2
    grep -Fq "#include \"$include_name\"" "$root" ||
        fail "root does not include $include_name"
    [ -s "$(dirname "$root")/$include_name" ] ||
        fail "responsibility slice is missing or empty: $include_name"
}

for include_name in \
    MFObservedPlatformQuickReplyProbe+QQTopology.inc \
    MFObservedPlatformQuickReplyProbe+Unread.inc \
    MFObservedPlatformQuickReplyProbe+QQInventory.inc \
    MFObservedPlatformQuickReplyProbe+DouyinSelection.inc \
    MFObservedPlatformQuickReplyProbe+Avatar.inc \
    MFObservedPlatformQuickReplyProbe+Douyin.inc \
    MFObservedPlatformQuickReplyProbe+Activation.inc; do
    require_include "$MF_PLATFORM_ROOT" "$include_name"
done

for include_name in \
    MFSmallWindowService+LockRecovery.inc \
    MFSmallWindowService+Reporting.inc \
    MFSmallWindowService+Router-01-Lifecycle.inc \
    MFSmallWindowService+OwnerResolution-01-Failure.inc \
    MFSmallWindowService+Router-02-Routing.inc \
    MFSmallWindowService+Handoff-01-ExternalPresenter.inc \
    MFSmallWindowService+Router-03-Contracts.inc \
    MFSmallWindowService+OwnerResolution-02-Open.inc \
    MFSmallWindowService+Router-04-Presentation.inc \
    MFSmallWindowService+Handoff-02-Fullscreen.inc \
    MFSmallWindowService+Close.inc; do
    require_include "$MF_SERVICE_ROOT" "$include_name"
done

[ "$(wc -l < "$MF_PLATFORM_ROOT")" -lt 3000 ] ||
    fail 'platform composition root regrew platform responsibility bodies'
[ "$(wc -l < "$MF_SERVICE_ROOT")" -lt 1000 ] ||
    fail 'SmallWindow composition root regrew service responsibility bodies'

echo "MF responsibility-slice source tests passed"
