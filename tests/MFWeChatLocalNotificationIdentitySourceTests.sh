#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_PRODUCER="$MF_PROJECT_DIR/QuickReply/WeChat/MFWeChatLocalNotificationIdentityProducer.m"

fail() {
    echo "FAIL wechat local notification identity: $1" >&2
    exit 1
}

# Installed by the WeChat main-app probe after its process gate, and nowhere else.
MF_PROBE="$MF_PROJECT_DIR/QuickReply/WeChat/MFWeChatQuickReplyEntry.m"
awk '/^- \(void\)start \{/,/^}/' "$MF_PROBE" | tr -d ' \n' |
    grep -q 'MFQuickReplyCurrentProcessMatchesPlatform(MFQuickReplyPlatformWeChat)){return;}//[^@]*\[MFWeChatLocalNotificationIdentityProducerinstallIfPossible\];@synchronized' ||
    fail "the WeChat probe must install the producer right after its process gate"
[ "$(grep -rl 'MFWeChatLocalNotificationIdentityProducer installIfPossible' "$MF_PROJECT_DIR/QuickReply" "$MF_PROJECT_DIR/Tweak.xm" "$MF_PROJECT_DIR/SmallWindow" "$MF_PROJECT_DIR/Runtime" | wc -l | tr -d ' ')" = 1 ] ||
    fail "the producer must be installed in exactly one place"
grep -q 'QuickReply/WeChat/MFWeChatLocalNotificationIdentityProducer.m' "$MF_PROJECT_DIR/Makefile" ||
    fail "Makefile must build the producer"
grep -q 'MFQuickReplyCurrentProcessMatchesPlatform(MFQuickReplyPlatformWeChat)' "$MF_PRODUCER" ||
    fail "the producer must check the exact WeChat main process"
grep -q 'MFWeChatNotificationServiceContentByAttachingIdentityEnvelope(' "$MF_PRODUCER" ||
    fail "the producer must reuse the extension's envelope builder"
# The log carries shapes only: no username, key or pseudonym value.
if grep 'NSLog' "$MF_PRODUCER" | grep -q -E 'username\]|, username,|pseudonym\]|key\]'; then
    fail "the producer must not log identity values"
fi

echo "PASS wechat local notification identity: installed once by the WeChat main-app probe, envelope builder shared, shape-only log"
