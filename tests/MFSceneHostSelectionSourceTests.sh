#!/bin/sh
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
HELPER="$ROOT/Runtime/MFSceneHostSelection.h"
fail(){ echo "MFSceneHostSelection source test failed: $1" >&2; exit 1; }

test -f "$HELPER" || fail 'shared host selection helper must exist'
for source in \
    "$ROOT/QuickReply/Shared/MFQuickReplyVisibleSurface.m" \
    "$ROOT/Runtime/MFAppSceneStatePublisher.m" \
    "$ROOT/Barrage/MFBarrageController.m"; do
    # Sources outside Runtime import it by the relative path; the publisher moved into Runtime (D16, 2026-10-22) and imports its sibling.
    { grep -Fq '#import "../Runtime/MFSceneHostSelection.h"' "$source" || grep -Fq '#import "../../Runtime/MFSceneHostSelection.h"' "$source" || grep -Fq '#import "MFSceneHostSelection.h"' "$source"; } || \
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
    root/'QuickReply/Shared/MFQuickReplyVisibleSurface.m': 'MFSceneHostSelection()',
    root/'Runtime/MFAppSceneStatePublisher.m': 'MFSceneHostSelection()',
    root/'Barrage/MFBarrageController.m': 'MFSceneHostSelection()',
}
for path, token in checks.items():
    body=path.read_text()
    if token not in body:
        raise SystemExit(f'{path.name} must call {token}')
print('PASS shared scene host selection source wiring')
PY
