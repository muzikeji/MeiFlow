#!/bin/sh
# B21 (2026-10-22, user decision): when another App takes the Mini slot, the
# retired Mini leaves with one medium haptic, played in the Router right before
# it closes the old Mini, and only on the Mini replacement branch. No banner,
# no recovery slot. The contracts and the user guide say the same.
set -eu
MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_ROUTER="$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowService+Router.inc"
fail() { echo "MFMiniReplacementFeedbackSourceTests failed: $1" >&2; exit 1; }
require() { grep -Fq -- "$2" "$1" || fail "$3"; }
count() { grep -Fc -- "$2" "$1" || true; }
require "$MF_ROUTER" 'if (plan.miniRecordToReplace != nil) {' 'the haptic is not gated on the Mini replacement branch'
require "$MF_ROUTER" 'initWithStyle:UIImpactFeedbackStyleMedium];' 'the haptic is not one medium impact'
[ "$(count "$MF_ROUTER" '[feedback impactOccurred];')" -eq 1 ] || fail 'the Router plays the haptic other than exactly once'
python3 - "$MF_ROUTER" <<'PYCODE'
import sys
text = open(sys.argv[1]).read()
block_start = text.index('MFSmallWindowSessionRecord *replacementRecord = plan.miniRecordToReplace ?: plan.interactiveRecordToReplace;')
close = text.index('[victim closeActiveWindowWithReason:plan.miniRecordToReplace != nil ?', block_start)
gate = text.index('if (plan.miniRecordToReplace != nil) {', block_start)
haptic = text.index('[feedback impactOccurred];', block_start)
assert gate < haptic < close, 'the haptic must sit inside the replacement block, after the Mini gate and before the old Mini is closed'
assert 'UINotificationFeedbackGenerator' not in text[block_start:close], 'one impact, not a notification pattern'
print('PASS mini replacement haptic: gated, once, before the close')
PYCODE
require "$MF_PROJECT_DIR/docs/BUSINESS-CONTRACTS.md" '旧 Mini 退出时震动一次' 'the contracts do not state the haptic'
require "$MF_PROJECT_DIR/prefs/Resources/UserGuide.plist" '并震动一次提示' 'the user guide does not mention the haptic'
echo 'MFMiniReplacementFeedbackSourceTests passed'
