#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_ROOT=$(dirname "$MF_TEST_DIR")
# 2026-11-25 audit D24: the transport is a wire header, a server and a client unit.
MF_TRANSPORT=$(mktemp /private/tmp/mf-transport-text.XXXXXX)
trap 'rm -f "$MF_TRANSPORT"' EXIT HUP INT TERM
sh "$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)/materialize_transport_text.sh" > "$MF_TRANSPORT"
MF_PIPELINE="$MF_ROOT/QuickReply/App/MFQuickReplyActivationPipeline.inc"
MF_RUNTIME="$MF_ROOT/QuickReply/App/MFPlatformQuickReplyRuntime.m"
MF_ROUTER="$MF_ROOT/QuickReply/WeChat/MFWeChatSourceRelativeRouter.m"
MF_PRODUCER="$MF_ROOT/QuickReply/WeChat/MFWeChatLiveDisplayProducer.m"
MF_OUTCOME="$MF_ROOT/SmallWindow/Service/MFSmallWindowService+NotificationOutcome.inc"
# Audit D14: the shared deadline constant lives in the internal header the
# service and its admission controller share.
MF_SERVICE_INTERNAL="$MF_ROOT/SmallWindow/Service/MFSmallWindowServiceInternal.h"

fail() {
    echo "FAIL notification conversation rule: $1" >&2
    exit 1
}

# 1. Identification stays exact; answers that can change with the next
#    inventory revision wait for it instead of failing.
# A not-ready answer waiting like not-found, and a match on a record SpringBoard
# has not received yet waiting instead of failing, are behavior-tested in
# MFQuickReplyTransportBoundaryTests (MFAssertQQServerContractBoundary, 2026-10-27).
if grep -q 'state, YES, NO, @"unknown-session");' "$MF_TRANSPORT"; then
    fail "SpringBoard must not fail an identified conversation as unknown-session"
fi

# 2. An activation racing a publication still finds its session (QQ / Douyin)
#    and WeChat keeps its last accepted maps while a publication is in flight.
grep -q '\[self sessionForServerHandle:opaqueHandle\]' "$MF_PIPELINE" ||
    fail "QQ / Douyin activation must resolve the handle through SpringBoard's mappings"
# QQ (runtime) and Douyin (+Live.inc) live replies; the record reply is gone (429).
# QQ and Douyin share one publication reply (434).
[ "$(grep -c 'rememberServerHandleMappings:mappings' "$MF_ROOT/QuickReply/App/MFQuickReplyLivePublication.inc")" = 1 ] &&
    [ "$(grep -c 'rememberServerHandleMappings:mappings' "$MF_RUNTIME")" = 0 ] &&
    [ "$(grep -c 'rememberServerHandleMappings:mappings' "$MF_ROOT/QuickReply/App/MFDouyinQuickReplyAdapter+Live.inc")" = 0 ] ||
    fail "the shared publication reply must remember SpringBoard's handle mappings"
awk '/self.publishInFlight = YES;/{exit} {print}' "$MF_PRODUCER" | tail -6 |
    grep -q 'self.contactsByHandle = @{};' &&
    fail "WeChat must not clear its handle map when a publication starts"
grep -q '} else if (accepted && nextContactsByHandle != nil &&' "$MF_PRODUCER" ||
    fail "WeChat must adopt a publication SpringBoard accepted even when a newer one is queued"

# 3. Arrival is the target chat on screen, checked continuously within 3 s;
#    a Scene still becoming ready is waited for (<= 1.5 s), not refused.
grep -q 'MFObservedActivationDeadlineSeconds =' "$MF_RUNTIME" && grep -q 'MFQuickReplyActivationSettleSeconds;' "$MF_RUNTIME" ||
    fail "QQ / Douyin settle deadline must be 3 s"
grep -q 'MFObservedActivationSweepInterval = 0.1;' "$MF_PIPELINE" ||
    fail "QQ / Douyin settle must be rechecked every 0.1 s"
grep -q 'MFObservedActivationReadyMaximumRetries = 15;' "$MF_PIPELINE" ||
    fail "QQ / Douyin not-ready must be waited for up to 15 x 0.1 s"
grep -q 'currentVisible || settledOnScreen' "$MF_PIPELINE" ||
    fail "QQ settle must accept a chat that is settled on screen"
grep -q 'MFWeChatSourceRouteTimeout =' "$MF_ROUTER" && grep -q 'MFQuickReplyActivationSettleSeconds;' "$MF_ROUTER" ||
    fail "WeChat settle timeout must be 3 s"
grep -q 'MFWeChatSourceRouteReadyMaximumRetries = 15;' "$MF_ROUTER" ||
    fail "WeChat not-ready must be waited for up to 15 x 0.1 s"
grep -q 'BOOL accepted = exactSettle || onScreenSettle;' "$MF_ROUTER" ||
    fail "WeChat settle must accept the target chat on screen"
grep -q 'event=already-current pushOtherInvoked=0' "$MF_ROUTER" ||
    fail "WeChat must confirm a target chat that is already on screen without pushing it again"
grep -q 'event=return-context-dropped' "$MF_ROUTER" ||
    fail "a stale WeChat return context must be dropped instead of refusing the route"
grep -q 'MFQuickReplyNotificationActivationTimeToLive;' "$MF_SERVICE_INTERNAL" ||
    fail "SpringBoard activation TTL must come from the shared deadline contract"
MF_LIMITS="$MF_ROOT/QuickReply/Shared/MFQuickReplyLimits.h"
grep -q '#define MFQuickReplyActivationSettleSeconds 3.0' "$MF_LIMITS" &&
    grep -q '#define MFQuickReplyNotificationActivationTimeToLive 6.0' "$MF_LIMITS" ||
    fail "SpringBoard activation TTL must cover the ready wait plus the settle deadline"

# 4. The notice is for a conversation that could not be identified or routed,
#    not for a route that ran but was not confirmed.
grep -q '\[snapshot\[@"reason"\] isEqualToString:@"settle-failed"\] ||' "$MF_OUTCOME" &&
    grep -q '\[snapshot\[@"reason"\] isEqualToString:@"settle-timeout"\];' "$MF_OUTCOME" ||
    fail "routed-but-unconfirmed outcomes must not show the not-located notice"

echo "PASS notification conversation rule: exact identification, revision waits, racing publications, on-screen settle within 3 s, ready wait, notice only when not identified or not routed"
