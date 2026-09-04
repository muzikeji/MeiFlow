#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_SOURCE="$MF_PROJECT_DIR/QuickReply/MFQQAIOFactoryPassiveProbe.m"
MF_ACTIVATION="$MF_PROJECT_DIR/QuickReply/MFQuickReplyActivationPipeline.inc"
MF_MAKEFILE="$MF_PROJECT_DIR/Makefile"
MF_PACKAGE_215="$MF_PROJECT_DIR/packages/com.xcode.meiflow_0.8.8-215_iphoneos-arm64e.deb"
MF_PACKAGE_215_SHA256=ef5915e0381b0770dd623092cb8fbeb807d9d266e5dc12b90efed0cf8f52ea57
MF_QQ_BRANCH=$(mktemp /private/tmp/mf-qq-owner-215-current-production.XXXXXX)
trap 'rm -f "$MF_QQ_BRANCH"' EXIT HUP INT TERM

fail() {
    echo "MFQQGroupNotificationOwner215 baseline test failed: $1" >&2
    exit 1
}

[ -f "$MF_PACKAGE_215" ] ||
    fail 'verified 215 owner-map package is missing'
MF_ACTUAL_PACKAGE_215_SHA256=$(shasum -a 256 "$MF_PACKAGE_215" |
    awk '{print $1}')
[ "$MF_ACTUAL_PACKAGE_215_SHA256" = "$MF_PACKAGE_215_SHA256" ] ||
    fail 'verified 215 owner-map package changed'

for obsolete in \
    callerOwnershipEntries \
    prepareCallerOwnershipMapForImplementation \
    MFQQAIOBuildCallerOwnershipEntries \
    MFQQCallerOwnershipRange \
    caller-owner-map-ready; do
    if grep -Fq "$obsolete" "$MF_SOURCE"; then
        fail "failed 215 startup-table surface remains current: $obsolete"
    fi
done
if grep -Fq 'QuickReply/MFQQCallerOwnershipRange.c' "$MF_MAKEFILE"; then
    fail 'failed 215 range helper remains compiled'
fi

sed -n \
    '/if (\[self.platformIdentifier isEqualToString:@"qq"\]) {/,/^    } else {/p' \
    "$MF_ACTIVATION" > "$MF_QQ_BRANCH"
grep -Fq 'session.qqAvatarChatType == 1' "$MF_QQ_BRANCH" ||
    fail 'current QQ production activation no longer preserves C2C'

echo 'MFQQGroupNotificationOwner215 baseline tests passed'
