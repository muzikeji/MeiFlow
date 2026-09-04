#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_POLICY_HEADER="$MF_PROJECT_DIR/QuickReply/MFQQAvatarViewSpikePolicy.h"
MF_POLICY_SOURCE="$MF_PROJECT_DIR/QuickReply/MFQQAvatarViewSpikePolicy.c"
MF_SPIKE_SOURCE="$MF_PROJECT_DIR/QuickReply/MFQQAvatarViewControlledSpike.inc"
MF_RUNTIME="$MF_PROJECT_DIR/QuickReply/MFPlatformQuickReplyRuntime.m"
MF_INVENTORY="$MF_PROJECT_DIR/QuickReply/MFQQQuickReplyAdapter+Inventory.inc"
MF_MAKEFILE="$MF_PROJECT_DIR/Makefile"
MF_BINARY=$(mktemp /private/tmp/mf-qq-avatar-view-spike.XXXXXX)
trap 'rm -f "$MF_BINARY"' EXIT HUP INT TERM

fail() {
    echo "MFQQ avatar view controlled spike test failed: $1" >&2
    exit 1
}

[ -f "$MF_POLICY_HEADER" ] || fail 'spike policy header is missing'
[ -f "$MF_POLICY_SOURCE" ] || fail 'spike policy implementation is missing'
[ -f "$MF_SPIKE_SOURCE" ] || fail 'controlled spike implementation is missing'

cc -std=c11 -Wall -Wextra -Werror \
    "$MF_POLICY_SOURCE" \
    "$MF_TEST_DIR/MFQQAvatarViewSpikePolicyTests.c" \
    -o "$MF_BINARY"
"$MF_BINARY"

for required in \
    'scheduleQQAvatarViewControlledSpikeIfPossible' \
    'observeQQAvatarViewNaturalBindForView:' \
    'observeQQAvatarViewNaturalLoadForView:' \
    'MFQQAvatarViewSpikeShouldAttempt' \
    'MFQQAvatarViewSpikeSampleSucceeded' \
    'MFObservedOriginalQQAvatarListBind(' \
    'MFObservedOriginalQQAvatarLoad(' \
    'initWithFrame:' \
    'MFObservedQQAvatarControlledSpikeKey' \
    'identityMatchesBoundPeer' \
    'parameterTemplateReady' \
    'parameterTemplate' \
    'dictionaryEqual' \
    'identityDistinctFromFirst' \
    'safeScalarTree' \
    'contractReady' \
    'source=controlled-offscreen-explicit-load' \
    '@"immediate"' \
    '@"next-turn"' \
    '@"250ms"' \
    '@"1000ms"' \
    '@"2000ms"' \
    'oneSession=1' \
    'offscreen=1' \
    'publishedBySpike=0' \
    'identityLogged=0' \
    'pathLogged=0' \
    'avatarBytesLogged=0'; do
    grep -Fq "$required" "$MF_SPIKE_SOURCE" "$MF_RUNTIME" ||
        fail "controlled spike evidence is missing: $required"
done

grep -Fq '[self scheduleQQAvatarViewControlledSpikeIfPossible];' \
    "$MF_INVENTORY" ||
    fail 'live inventory does not schedule the one-session spike'
grep -Fq '#include "MFQQAvatarViewControlledSpike.inc"' "$MF_RUNTIME" ||
    fail 'runtime does not include the controlled spike'
grep -Fq 'QuickReply/MFQQAvatarViewSpikePolicy.c' "$MF_MAKEFILE" ||
    fail 'spike policy is not compiled'
MF_CONTROLLED_BIND_CALLS=$(grep -Fc \
    'MFObservedOriginalQQAvatarListBind(' "$MF_SPIKE_SOURCE" || true)
[ "$MF_CONTROLLED_BIND_CALLS" -eq 1 ] ||
    fail "controlled spike must invoke native bind exactly once (actual=$MF_CONTROLLED_BIND_CALLS)"
MF_CONTROLLED_LOAD_CALLS=$(grep -Fc \
    'MFObservedOriginalQQAvatarLoad(' "$MF_SPIKE_SOURCE" || true)
[ "$MF_CONTROLLED_LOAD_CALLS" -eq 1 ] ||
    fail "controlled spike must invoke native load exactly once (actual=$MF_CONTROLLED_LOAD_CALLS)"

for forbidden in \
    'publishQQLiveDisplaySessions' \
    'session.avatarData =' \
    'addSubview' \
    'scrollToItemAtIndexPath' \
    'scrollToRowAtIndexPath' \
    'setContentOffset' \
    'loadAvatarImageWithIdentity:type:size:shape:completeBlock:' \
    'identity=%@' \
    'path=%@' \
    'avatar=%@' \
    'parameter=%@' \
    'parameterTemplate=%@' \
    'parameterKeys=%@' \
    'parameterValues=%@'; do
    if grep -Fq "$forbidden" "$MF_SPIKE_SOURCE"; then
        fail "controlled spike contains forbidden behavior: $forbidden"
    fi
done

if grep -Fq 'MFQQAvatarAsyncProviderPassiveProbe.m' "$MF_MAKEFILE" ||
   grep -Fq '#import "MFQQAvatarAsyncProviderPassiveProbe.h"' "$MF_RUNTIME"; then
    fail 'retired 226 async-provider hook remains active in 227'
fi

echo 'MFQQ avatar view controlled spike source tests passed'
