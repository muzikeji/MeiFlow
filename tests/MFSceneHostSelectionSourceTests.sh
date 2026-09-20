#!/bin/sh
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
HELPER="$ROOT/Runtime/MFSceneHostSelection.h"
fail(){ echo "MFSceneHostSelection source test failed: $1" >&2; exit 1; }

test -f "$HELPER" || fail 'shared host selection helper must exist'
for source in \
    "$ROOT/QuickReply/MFQuickReplyVisibleSurface.m" \
    "$ROOT/Barrage/MFAppSceneStatePublisher.m" \
    "$ROOT/Barrage/MFBarrageController.m"; do
    grep -Fq '#import "../Runtime/MFSceneHostSelection.h"' "$source" || \
        fail "$(basename "$source") must use the shared host selection helper"
done

grep -Fq 'MFSceneHostSelectionResult' "$HELPER" || fail 'helper must expose a structured selection result'
grep -Fq 'MFSceneHostSelectionFailureReason' "$HELPER" || fail 'helper must expose a failure reason enum'
grep -Fq 'ambiguous' "$HELPER" || fail 'structured result must expose ambiguity'

python3 - "$ROOT" <<'PY'
from pathlib import Path
import sys
root=Path(sys.argv[1])
checks={
    root/'QuickReply/MFQuickReplyVisibleSurface.m': 'MFSceneHostSelection()',
    root/'Barrage/MFAppSceneStatePublisher.m': 'MFSceneHostSelection()',
    root/'Barrage/MFBarrageController.m': 'MFSceneHostSelection()',
}
for path, token in checks.items():
    body=path.read_text()
    if token not in body:
        raise SystemExit(f'{path.name} must call {token}')
print('PASS shared scene host selection source wiring')
PY
