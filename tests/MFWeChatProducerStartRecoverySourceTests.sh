#!/bin/sh
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
SRC="$ROOT/QuickReply/WeChat/MFWeChatQuickReplyEntry.m"
fail(){ echo "MFWeChat producer start recovery source test failed: $1" >&2; exit 1; }
contains(){ grep -Fq -- "$2" "$1" || fail "$3"; }
contains "$SRC" 'BOOL producerStarted = [[MFWeChatLiveDisplayProducer sharedProducer] start];' \
  'WeChat probe must capture producer start result'
contains "$SRC" 'if (!producerStarted)' \
  'producer start failure must leave probe retryable'
contains "$SRC" 'self.started = NO;' \
  'producer start failure must release the probe start latch'
python3 - "$SRC" <<'PY' || exit 1
from pathlib import Path
import sys
s=Path(sys.argv[1]).read_text()
probe=s.index('- (void)start {')
start=s.index('self.started = YES;',probe)
producer=s.index('BOOL producerStarted =',probe)
if start < producer:
    raise SystemExit('probe start latch is still set before producer readiness')
PY
echo 'MFWeChat producer start recovery source tests passed'
