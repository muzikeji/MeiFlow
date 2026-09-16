#!/bin/sh
# Historical 258 bug witness: current 259 acceptance is tests/run.sh.
# These old assertions intentionally do not describe the corrected behavior.
# Audit reproduction only. Not included in run.sh: success confirms the
# currently documented defects, and must not be read as a product health test.
set -eu
MF_AUDIT_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_AUDIT_PROJECT_DIR=$(dirname "$MF_AUDIT_TEST_DIR")
MF_AUDIT_OUTPUT_DIR=$(mktemp -d /private/tmp/mf-audit-20260905-quickreply.XXXXXX)
trap 'rm -rf "$MF_AUDIT_OUTPUT_DIR"' EXIT HUP INT TERM

python3 - "$MF_AUDIT_PROJECT_DIR" "$MF_AUDIT_OUTPUT_DIR/repro.m" <<'PY'
from pathlib import Path
import sys
root, output = Path(sys.argv[1]), Path(sys.argv[2])
source = (root / 'QuickReply/MFWeChatSessionInventoryProbe.m').read_text()
start_marker = '    BOOL enumerationComplete ='
end_marker = '    BOOL activationContextContract ='
assert source.count(start_marker) == 1 and source.count(end_marker) == 1
start, end = source.index(start_marker), source.index(end_marker)
assert start < end
exact_gate = source[start:end]
assert 'BOOL identityMappingComplete =' in exact_gate
assert 'BOOL nonemptyVisibleInventory =' in exact_gate
template = (root / 'tests/audit_20260905_quickreply.m.in').read_text()
marker = '/* MF_AUDIT_EXACT_INVENTORY_GATE */'
assert template.count(marker) == 1
output.write_text(template.replace(marker, exact_gate))
PY

xcrun --sdk macosx clang -fobjc-arc -fblocks -Wall -Wextra -Werror \
    -framework Foundation -I"$MF_AUDIT_PROJECT_DIR/QuickReply" \
    "$MF_AUDIT_PROJECT_DIR/QuickReply/MFQuickReplyLiveDisplayState.m" \
    "$MF_AUDIT_PROJECT_DIR/QuickReply/MFWeChatStableSessionPseudonym.m" \
    "$MF_AUDIT_PROJECT_DIR/QuickReply/MFWeChatLiveDisplayItemBuilder.m" \
    "$MF_AUDIT_OUTPUT_DIR/repro.m" -o "$MF_AUDIT_OUTPUT_DIR/repro"
"$MF_AUDIT_OUTPUT_DIR/repro"
