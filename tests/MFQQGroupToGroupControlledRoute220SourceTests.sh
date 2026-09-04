#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_RUNTIME="$MF_PROJECT_DIR/QuickReply/MFPlatformQuickReplyRuntime.m"
MF_ACTIVATION="$MF_PROJECT_DIR/QuickReply/MFQuickReplyActivationPipeline.inc"
MF_PACKAGE_220="$MF_PROJECT_DIR/packages/com.xcode.meiflow_0.8.8-220_iphoneos-arm64e.deb"
MF_PACKAGE_220_SHA256=3627ad66ec5c6e26675254481c031a676400aff2a2c1f2d158b3d97bbe12759b
MF_PUBLISH=$(mktemp /private/tmp/mf-qq-group-to-group-publish-220.XXXXXX)
MF_QQ_BRANCH=$(mktemp /private/tmp/mf-qq-group-to-group-production-220.XXXXXX)
trap 'rm -f "$MF_PUBLISH" "$MF_QQ_BRANCH"' EXIT HUP INT TERM

fail() {
    echo "MFQQGroupToGroupControlledRoute220 baseline test failed: $1" >&2
    exit 1
}

[ -f "$MF_PACKAGE_220" ] ||
    fail 'verified 220 generic-source group-to-group package is missing'
MF_ACTUAL_PACKAGE_220_SHA256=$(shasum -a 256 "$MF_PACKAGE_220" |
    awk '{print $1}')
[ "$MF_ACTUAL_PACKAGE_220_SHA256" = "$MF_PACKAGE_220_SHA256" ] ||
    fail 'verified 220 generic-source group-to-group package changed'

if grep -Fq 'com.xcode.meiflow.qq.groupremote.highlevel.group-to-group.probe.220' \
    "$MF_RUNTIME"; then
    fail 'consumed 220 generic-visible trigger remains registered'
fi

sed -n \
    '/^- (void)publishQQLiveDisplaySessions {/,/^- (void)publishSessions {/p' \
    "$MF_RUNTIME" > "$MF_PUBLISH"
sed -n \
    '/if (\[self.platformIdentifier isEqualToString:@"qq"\]) {/,/^    } else {/p' \
    "$MF_ACTIVATION" > "$MF_QQ_BRANCH"

grep -Fq 'session.qqAvatarChatType == 1' "$MF_PUBLISH" ||
    fail 'current production publication no longer keeps C2C enabled'
grep -Fq 'session.qqAvatarChatType == 1' "$MF_QQ_BRANCH" ||
    fail 'current production QQ activation no longer preserves C2C'

echo 'MFQQGroupToGroupControlledRoute220 baseline tests passed'
