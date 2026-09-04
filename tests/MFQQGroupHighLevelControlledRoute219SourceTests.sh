#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_RUNTIME="$MF_PROJECT_DIR/QuickReply/MFPlatformQuickReplyRuntime.m"
MF_ACTIVATION="$MF_PROJECT_DIR/QuickReply/MFQuickReplyActivationPipeline.inc"
MF_PACKAGE_219="$MF_PROJECT_DIR/packages/com.xcode.meiflow_0.8.8-219_iphoneos-arm64e.deb"
MF_PACKAGE_219_SHA256=aa2f58ee14fbbaba6ba3a2df1f44556f2569f30f531d61b8de83f3bab86c072d
MF_PUBLISH=$(mktemp /private/tmp/mf-qq-group-high-level-publish-219.XXXXXX)
MF_QQ_BRANCH=$(mktemp /private/tmp/mf-qq-group-high-level-production-219.XXXXXX)
trap 'rm -f "$MF_PUBLISH" "$MF_QQ_BRANCH"' EXIT HUP INT TERM

fail() {
    echo "MFQQGroupHighLevelControlledRoute219 baseline test failed: $1" >&2
    exit 1
}

[ -f "$MF_PACKAGE_219" ] ||
    fail 'verified 219 controlled list-to-group package is missing'
MF_ACTUAL_PACKAGE_219_SHA256=$(shasum -a 256 "$MF_PACKAGE_219" |
    awk '{print $1}')
[ "$MF_ACTUAL_PACKAGE_219_SHA256" = "$MF_PACKAGE_219_SHA256" ] ||
    fail 'verified 219 controlled list-to-group package changed'

if grep -Fq 'com.xcode.meiflow.qq.groupremote.highlevel.probe.219' \
    "$MF_RUNTIME"; then
    fail 'consumed 219 list-to-group trigger remains registered'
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

echo 'MFQQGroupHighLevelControlledRoute219 baseline tests passed'
