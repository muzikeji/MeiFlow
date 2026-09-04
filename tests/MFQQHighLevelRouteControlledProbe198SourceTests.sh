#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_RUNTIME="$MF_PROJECT_DIR/QuickReply/MFPlatformQuickReplyRuntime.m"
MF_SLICE=$(mktemp /private/tmp/mf-qq-controlled-route-198.XXXXXX)
trap 'rm -f "$MF_SLICE"' EXIT HUP INT TERM

fail() {
    echo "MFQQHighLevelRouteControlledProbe198 source test failed: $1" >&2
    exit 1
}

sed -n '/^- (void)runQQHighLevelC2CControlledProbe {/,/^- (void)observeQQHighLevelC2CControlledProbeControllerDidAppear:/p' \
    "$MF_RUNTIME" > "$MF_SLICE"

for required in \
    'jumpToNTAIOViewControllerWithUid:uin:nick:' \
    'peerUid' \
    'peerName' \
    'MFObservedQQCurrentPeerUIDOffset' \
    'MFObservedQQCurrentPeerNameOffset' \
    'MFQQDisplayInvokeObjectGetter' \
    'identityInputsReady=1' \
    'systemActionExecuted=1'; do
    grep -Fq "$required" "$MF_SLICE" ||
        fail "complete identity route contract is missing: $required"
done

if grep -Fq 'jumpToNTC2CAIOViewControllerWithUin:nick:' "$MF_SLICE"; then
    fail 'failed 197 two-parameter route remains callable'
fi
for forbidden in qqListContextFromController qqIndexPathForContact \
                 collectionView:didSelectItemAtIndexPath: \
                 popToRootViewController MFObservedOriginalQQCollectionSelect \
                 retry; do
    if grep -Fq "$forbidden" "$MF_SLICE"; then
        fail "198 contains forbidden fallback: $forbidden"
    fi
done

grep -Fq 'com.xcode.meiflow.qq.highlevel.c2c.probe.198' "$MF_RUNTIME" ||
    fail '198 uses the wrong one-shot notification'

echo 'MFQQHighLevelRouteControlledProbe198 source tests passed'
