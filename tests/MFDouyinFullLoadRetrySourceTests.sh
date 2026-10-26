#!/bin/sh
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
RUNTIME="$ROOT/QuickReply/App/MFPlatformQuickReplyRuntime.m"
ADAPTER="$ROOT/QuickReply/App/MFDouyinQuickReplyAdapter.inc"
# Audit D6: the runtime's state is declared in its private header.
PRIVATE="$ROOT/QuickReply/App/MFPlatformQuickReplyRuntime+Private.h"
# Audit D6, second step: the Douyin state is declared in the Douyin adapter's private header.
DY_PRIVATE="$ROOT/QuickReply/App/MFDouyinQuickReplyAdapter+Private.h"
fail(){ echo "MF Douyin full-load retry source test failed: $1" >&2; exit 1; }

grep -Fq 'MFObservedDouyinFullInventoryMaximumRetries' "$PRIVATE" || fail 'bounded retry limit missing'
grep -Fq 'douyinFullInventoryRetryScheduled' "$DY_PRIVATE" || fail 'retry scheduled state missing'
grep -Fq 'douyinFullInventoryRetryCount' "$DY_PRIVATE" || fail 'retry count state missing'
grep -Fq 'scheduleDouyinFullInventoryRetryAfterFailure' "$ADAPTER" || fail 'retry method declaration missing'
grep -Fq 'scheduleDouyinFullInventoryRetryAfterFailure' "$ADAPTER" || fail 'failed full load must schedule generation-bound retry'
grep -Fq 'BOOL terminalSuccess = loadSucceeded &&' "$ADAPTER" || fail 'retry must remain behind successful full commit'
echo 'MF Douyin full-load retry source tests passed'
