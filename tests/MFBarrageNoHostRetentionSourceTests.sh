#!/bin/sh
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
SRC="$ROOT/Barrage/MFBarrageController.m"
fail(){ echo "MFBarrage no-host retention source test failed: $1" >&2; exit 1; }
grep -Fq -- '- (void)cancelVisualsKeepingQueuedEvents' "$SRC" || fail 'no-host failure needs visual-only cancellation'
python3 - "$SRC" <<'PY' || exit 1
from pathlib import Path
import sys
s=Path(sys.argv[1]).read_text()
a=s.index('- (UIView *)prepareForegroundOverlayView')
b=s.index('\n- (MFActiveBarrageItem *)lastActiveItemInLane',a)
body=s[a:b]
if 'hostWindow == nil' not in body or '[self cancelVisualsKeepingQueuedEvents]' not in body:
 raise SystemExit('no-host preparation must preserve the queued event')
PY
echo 'MFBarrage no-host retention source tests passed'
