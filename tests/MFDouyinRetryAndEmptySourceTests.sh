#!/bin/sh
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
SRC="$ROOT/QuickReply/MFDouyinQuickReplyAdapter.inc"
fail() { echo "MFDouyinRetryAndEmptySourceTests failed: $1" >&2; exit 1; }
grep -Fq 'self.douyinFullInventoryLoadFinished &&' "$SRC" ||
  fail "successful full load must be the only terminal guard"
grep -Fq 'strongSelf.douyinFullInventoryLoadFinished = loadSucceeded;' "$SRC" ||
  fail "failed full load must remain retryable"
grep -Fq 'douyin-authoritative-empty' "$SRC" ||
  fail "authoritative empty transition must be explicit"
echo "MFDouyinRetryAndEmptySourceTests passed"
