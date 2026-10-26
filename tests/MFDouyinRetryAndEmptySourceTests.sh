#!/bin/sh
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
SRC="$ROOT/QuickReply/App/MFDouyinQuickReplyAdapter.inc"
fail() { echo "MFDouyinRetryAndEmptySourceTests failed: $1" >&2; exit 1; }
grep -Fq 'self.runtime.douyinFullInventoryLoadFinished &&' "$SRC" ||
  fail "successful full load must be the only terminal guard"
grep -Fq 'strongSelf.runtime.douyinFullInventoryLoadFinished = terminalSuccess;' "$SRC" ||
  fail "failed full load must remain retryable and schedule bounded recovery"
grep -Fq 'scheduleDouyinFullInventoryRetryAfterFailure' "$SRC" ||
  fail "failed full load must schedule bounded recovery"
grep -Fq 'douyin-authoritative-empty' "$SRC" ||
  fail "authoritative empty transition must be explicit"
echo "MFDouyinRetryAndEmptySourceTests passed"
