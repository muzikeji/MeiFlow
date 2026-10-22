#!/bin/sh
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
SRC="$ROOT/QuickReply/WeChat/MFWeChatSourceRelativeRouter.m"
fail(){ echo "MFWeChat source-relative route retry source test failed: $1" >&2; exit 1; }
python3 - "$SRC" <<'PYCODE' || exit 1
from pathlib import Path
import sys
s=Path(sys.argv[1]).read_text(); a=s.index('static BOOL MFWeChatDirectPushOtherCapability(void)'); b=s.index('static UIViewController *MFWeChatCurrentVisibleController',a); body=s[a:b]
if 'dispatch_once' in body: raise SystemExit('capability must not permanently cache an early negative result')
if 'capabilityRetry' not in body: raise SystemExit('route capability must expose a bounded retry state')
PYCODE
grep -Fq 'MFWeChatSourceCapabilityMaximumAttempts' "$SRC" || fail 'route capability retry must be bounded'
echo 'MFWeChat source-relative route retry source tests passed'
