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
echo 'PASS dock demand wiring: reset at SpringBoard start, coordinator attach / detach, WeChat events gated'
