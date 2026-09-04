#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_RUNTIME="$MF_PROJECT_DIR/QuickReply/MFPlatformQuickReplyRuntime.m"
MF_ACTIVATION="$MF_PROJECT_DIR/QuickReply/MFQuickReplyActivationPipeline.inc"
MF_PACKAGE_214="$MF_PROJECT_DIR/packages/com.xcode.meiflow_0.8.8-214_iphoneos-arm64e.deb"
MF_PACKAGE_214_SHA256=fb372bd03ebf1204468750c40fff989a7849067f7a7bfb8f1ba004194ad04883
MF_PUBLISH=$(mktemp /private/tmp/mf-qq-group-214-publish.XXXXXX)
MF_QQ_BRANCH=$(mktemp /private/tmp/mf-qq-group-214-production.XXXXXX)
trap 'rm -f "$MF_PUBLISH" "$MF_QQ_BRANCH"' EXIT HUP INT TERM

fail() {
    echo "MFQQCommonUtilGroupControlledRoute214 baseline test failed: $1" >&2
    exit 1
}

[ -f "$MF_PACKAGE_214" ] ||
    fail 'verified 214 evidence package is missing'
MF_ACTUAL_PACKAGE_214_SHA256=$(shasum -a 256 "$MF_PACKAGE_214" |
    awk '{print $1}')
[ "$MF_ACTUAL_PACKAGE_214_SHA256" = "$MF_PACKAGE_214_SHA256" ] ||
    fail 'verified 214 evidence package changed'

for forbidden in \
    MFObservedQQCommonUtilGroupControlledRouteProbeNotification \
    MFObservedQQCommonUtilGroupControlledRouteDarwinCallback \
    registerQQCommonUtilGroupControlledRouteProbeListener \
    runQQHighLevelGroupControlledProbe \
    observeQQHighLevelGroupControlledProbeControllerDidAppear \
    'com.xcode.meiflow.qq.commonutil.group.probe.214'; do
    if grep -Fq "$forbidden" "$MF_RUNTIME"; then
        fail "consumed 214 active surface remains reachable: $forbidden"
    fi
done

sed -n \
    '/^- (void)publishQQLiveDisplaySessions {/,/^- (void)publishSessions {/p' \
    "$MF_RUNTIME" > "$MF_PUBLISH"
sed -n \
    '/if (\[self.platformIdentifier isEqualToString:@"qq"\]) {/,/^    } else {/p' \
    "$MF_ACTIVATION" > "$MF_QQ_BRANCH"

grep -Fq 'session.qqAvatarChatType == 1' "$MF_PUBLISH" ||
    fail 'current production publication no longer keeps QQ C2C enabled'
grep -Fq 'session.qqAvatarChatType == 1' "$MF_QQ_BRANCH" ||
    fail 'current production QQ activation no longer preserves C2C'

echo 'MFQQCommonUtilGroupControlledRoute214 baseline tests passed'
