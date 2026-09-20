#!/bin/sh
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
GEOM_H="$ROOT/SmallWindow/Geometry/MFSmallWindowShellGeometryPlan.h"
GEOM_M="$ROOT/SmallWindow/Geometry/MFSmallWindowShellGeometryPlan.m"
INPUT_H="$ROOT/SmallWindow/Geometry/MFSmallWindowShellInputContractPolicy.h"
INPUT_M="$ROOT/SmallWindow/Geometry/MFSmallWindowShellInputContractPolicy.m"
PRES="$ROOT/SmallWindow/Presentation/MFSmallWindowShellPresenter.m"
MAKE="$ROOT/Makefile"
fail(){ echo "MFSmallWindowShellPlan source test failed: $1" >&2; exit 1; }
for f in "$GEOM_H" "$GEOM_M" "$INPUT_H" "$INPUT_M"; do [ -f "$f" ] || fail "missing plan/evaluator file: $f"; done
for entry in \
    'SmallWindow/Geometry/MFSmallWindowShellGeometryPlan.m' \
    'SmallWindow/Geometry/MFSmallWindowShellInputContractPolicy.m'; do
    grep -Fq "$entry" "$MAKE" || fail "Makefile does not compile $entry"
done
grep -Fq '#import "MFSmallWindowShellGeometryPlan.h"' "$PRES" || fail 'Presenter does not consume geometry plan'
grep -Fq '#import "MFSmallWindowShellInputContractPolicy.h"' "$PRES" || fail 'Presenter does not consume input evaluator'
grep -Fq 'planWithInput:' "$PRES" || fail 'Presenter does not construct geometry plans'
grep -Fq 'evaluateFacts:' "$PRES" || fail 'Presenter does not apply pure input evaluator'
grep -Fq 'MFSmallWindowShouldUseProvisionalColdLandscapeWorkspace' "$PRES" ||
    fail 'Presenter does not consume the DirectCold mixed-basis policy'
grep -Fq 'displayCoordinateMappingReady' "$PRES" ||
    fail 'DirectCold provisional layout is not gated by a resolved display mapping'
python3 - "$PRES" <<'PY'
from pathlib import Path
import sys
s = Path(sys.argv[1]).read_text()
a = s.index('- (BOOL)attachHostView:')
b = s.index('\n- (void)updateForSceneSize:', a)
attach = s[a:b]
if attach.index('MFSmallWindowShouldUseProvisionalColdLandscapeWorkspace') > attach.index('MFSmallWindowCalculatePortraitLandscapeCardGeometry'):
    raise SystemExit('DirectCold workspace selection must precede portrait-landscape card validation')
PY
for file in "$GEOM_M" "$INPUT_M"; do
    for forbidden in 'UIView' 'UIWindow' 'dispatch_' 'objc_msgSend' 'MSHookMessageEx' 'self.'; do
        grep -Fq "$forbidden" "$file" && fail "pure plan/evaluator has side effect symbol: $forbidden"
    done
done
for symbol in MFSmallWindowShellGeometryPlan MFSmallWindowShellInputFacts MFSmallWindowShellInputContractEvaluation; do
    grep -Fq "$symbol" "$GEOM_H" "$INPUT_H" "$PRES" || fail "missing plan/evaluation symbol: $symbol"
done
echo 'PASS Shell geometry/input ownership source wiring'
