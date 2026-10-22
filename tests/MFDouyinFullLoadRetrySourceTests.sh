#!/bin/sh
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
RUNTIME="$ROOT/QuickReply/App/MFPlatformQuickReplyRuntime.m"
ADAPTER="$ROOT/QuickReply/App/MFDouyinQuickReplyAdapter.inc"
fail(){ echo "MF Douyin full-load retry source test failed: $1" >&2; exit 1; }

grep -Fq 'MFObservedDouyinFullInventoryMaximumRetries' "$RUNTIME" || fail 'bounded retry limit missing'
grep -Fq 'douyinFullInventoryRetryScheduled' "$RUNTIME" || fail 'retry scheduled state missing'
grep -Fq 'douyinFullInventoryRetryCount' "$RUNTIME" || fail 'retry count state missing'
grep -Fq 'scheduleDouyinFullInventoryRetryAfterFailure' "$RUNTIME" || fail 'retry method declaration missing'
grep -Fq 'scheduleDouyinFullInventoryRetryAfterFailure' "$ADAPTER" || fail 'failed full load must schedule generation-bound retry'
grep -Fq 'BOOL terminalSuccess = loadSucceeded &&' "$ADAPTER" || fail 'retry must remain behind successful full commit'
echo 'MF Douyin full-load retry source tests passed'
