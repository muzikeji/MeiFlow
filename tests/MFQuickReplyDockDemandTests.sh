#!/bin/sh
# 2026-11-25 audit B39: SpringBoard publishes whether it hosts a session Dock
# for a platform; the platform's App refreshes its list on events only while
# it does. The real unit runs against notifyd; the wiring is pinned by text.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
fail() { echo "MFQuickReplyDockDemandTests failed: $1" >&2; exit 1; }
TMP=$(mktemp -d /private/tmp/mf-dock-demand.XXXXXX)
trap 'rm -rf "$TMP"' EXIT HUP INT TERM
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation \
    "$ROOT/QuickReply/Shared/MFQuickReplyDockDemand.m" "$ROOT/QuickReply/Shared/MFQuickReplyPlatform.m" \
    "$ROOT/tests/MFQuickReplyDockDemandTests.m" -o "$TMP/test"
"$TMP/test"
grep -Fq 'MFQuickReplyDockDemandResetAll();' "$ROOT/Tweak.xm" || fail 'SpringBoard must publish "no Dock hosted" at start'
COORDINATOR="$ROOT/QuickReply/SpringBoard/MFQuickSessionDockCoordinator.m"
[ "$(grep -c 'MFQuickReplyDockDemandPublish(' "$COORDINATOR")" -eq 2 ] || fail 'the coordinator publishes on attach and on detach'
grep -Fq 'requestRefreshForSessionEvent:source' "$ROOT/QuickReply/WeChat/MFWeChatUnreadEvents.m" || fail "WeChat's unread events must go through the demand gate"
if grep -Fq 'requestRefreshForReason:source' "$ROOT/QuickReply/WeChat/MFWeChatUnreadEvents.m"; then
    fail "WeChat's unread events must not refresh unconditionally"
fi
# 2026-11-27: the hold applies only while the user is in the App itself. In the
# background the Apps publish as before 1.0.4-015, and what was held back goes
# out as the App leaves the foreground. The behaviour runs in
# MFWeChatInventoryRoundTests and the QQ / Douyin publication tests; the real
# files' own pieces are pinned here.
INVENTORY="$ROOT/QuickReply/WeChat/MFWeChatSessionInventory.m"
RUNTIME="$ROOT/QuickReply/App/MFPlatformQuickReplyRuntime.m"
grep -Fq 'if (MFInventoryApplicationInForeground() &&' "$INVENTORY" || fail 'WeChat holds its list back only in the foreground'
grep -Fq 'MFObservedApplicationInForeground() &&' "$ROOT/QuickReply/App/MFQuickReplyLivePublication.inc" || fail 'QQ / Douyin hold their inventory back only in the foreground'
for FILE in "$INVENTORY" "$RUNTIME"; do
    grep -Fq 'application.applicationState != UIApplicationStateBackground' "$FILE" || fail "in the foreground means not in the background: $FILE"
    grep -Fq 'name:UIApplicationDidEnterBackgroundNotification' "$FILE" || fail "entering the background must be observed: $FILE"
done
grep -Fq 'selector:@selector(applicationDidEnterBackground:)' "$INVENTORY" || fail 'WeChat makes up the skipped events on entering the background'
grep -Fq 'selector:@selector(publishHeldBackInventoryForBackground:)' "$RUNTIME" || fail 'QQ / Douyin publish the held-back inventory on entering the background'
echo 'PASS dock demand wiring: reset at SpringBoard start, coordinator attach / detach, events held back only in the foreground and made up on entering the background'
