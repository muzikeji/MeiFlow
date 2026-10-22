#!/bin/sh
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
SRC="$ROOT/QuickReply/App/MFDouyinQuickReplyAdapter.inc"
fail() { echo "MFDouyinRefreshCoalescingSourceTests failed: $1" >&2; exit 1; }
grep -Fq 'douyinGlobalRefreshScheduled' "$SRC" || fail "global refresh must have a coalescing gate"
grep -Fq 'coalescedEvents=' "$SRC" || fail "coalesced refresh must be observable"
echo "MFDouyinRefreshCoalescingSourceTests passed"
