#!/bin/sh
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
PRODUCER="$ROOT/QuickReply/WeChat/MFWeChatLiveDisplayProducer.m"
ROUTER="$ROOT/QuickReply/WeChat/MFWeChatSourceRelativeRouter.m"
HELPER="$ROOT/QuickReply/WeChat/MFWeChatIdentityReader.h"
fail(){ echo "MFWeChat identity reader source test failed: $1" >&2; exit 1; }

test -f "$HELPER" || fail 'shared WeChat identity reader must exist'
for source in "$PRODUCER" "$ROUTER"; do
    grep -Fq '#import "MFWeChatIdentityReader.h"' "$source" || \
        fail "$(basename "$source") must import the shared identity reader"
done
for forbidden in \
    'static BOOL MFWeChatLiveGetterSignatureMatches' \
    'static id MFWeChatContactForChatController' \
    'static NSString *MFWeChatUsernameForContact'; do
    if grep -Fq -- "$forbidden" "$PRODUCER" "$ROUTER"; then
        fail "duplicated reader implementation remains: $forbidden"
    fi
done
grep -Fq 'MFWeChatIdentityUsernameForChatController' "$PRODUCER" || \
    fail 'producer must use shared username reader'
grep -Fq 'MFWeChatIdentityContactForChatController' "$ROUTER" || \
    fail 'router must use shared contact reader'
grep -Fq 'MFWeChatIdentityUsernameForContact' "$ROUTER" || \
    fail 'router must use shared username reader'
echo 'MFWeChat identity reader source tests passed'
