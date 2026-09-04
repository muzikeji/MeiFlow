#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_RUNTIME="$MF_PROJECT_DIR/QuickReply/MFPlatformQuickReplyRuntime.m"
MF_APPEAR="$MF_PROJECT_DIR/QuickReply/MFDouyinQuickReplyAdapter.inc"
MF_PACKAGE_221="$MF_PROJECT_DIR/packages/com.xcode.meiflow_0.8.8-221_iphoneos-arm64e.deb"
MF_PACKAGE_221_SHA256=31798c8f41cefd5bd6b0d236a0fce9bd44c4cba90ab1d6945840677654e69c88

fail() {
    echo "MFQQGroupViewDidAppearSourceResolver221 baseline test failed: $1" >&2
    exit 1
}

[ -f "$MF_PACKAGE_221" ] ||
    fail 'verified 221 exact-source group-to-group package is missing'
MF_ACTUAL_PACKAGE_221_SHA256=$(shasum -a 256 "$MF_PACKAGE_221" |
    awk '{print $1}')
[ "$MF_ACTUAL_PACKAGE_221_SHA256" = "$MF_PACKAGE_221_SHA256" ] ||
    fail 'verified 221 exact-source group-to-group package changed'

for forbidden in \
    MFObservedQQGroupHighLevelControlledProbeNotification \
    registerQQGroupHighLevelControlledProbeListener \
    runQQGroupHighLevelControlledProbe \
    observeQQGroupHighLevelControlledProbeControllerDidAppear \
    latestQQVisibleGroupController \
    source-anchor-updated \
    'group-to-group-exact-source.probe.221'; do
    if grep -Fq "$forbidden" "$MF_RUNTIME" "$MF_APPEAR"; then
        fail "consumed 221 development surface remains reachable: $forbidden"
    fi
done

echo 'MFQQGroupViewDidAppearSourceResolver221 baseline tests passed'
