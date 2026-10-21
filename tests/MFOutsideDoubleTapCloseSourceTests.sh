#!/bin/sh
# 1.0.4-001: "双击窗外关闭小窗". The lightweight window's touches are owned by
# MFSystemLightweightGestureRecognizer, whose white-bar region already turns a
# tap pair into Close. Behind a default-off switch the same pair rule applies
# to the Background (outside) region; the first outside tap keeps yielding
# (Lightweight -> Mini) but the shell defers that yield for the pair window so
# a second tap closes instead. Mini and edge-hidden windows are untouched.
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
fail() { echo "MFOutsideDoubleTapCloseSourceTests failed: $1" >&2; exit 1; }
require() { grep -Fq -- "$2" "$1" || fail "$3"; }
MF_REC_H="$MF_ROOT/SmallWindow/Interaction/MFSystemLightweightGestureRecognizer.h"
MF_REC_M="$MF_ROOT/SmallWindow/Interaction/MFSystemLightweightGestureRecognizer.m"
MF_SHELL="$MF_ROOT/SmallWindow/Presentation/MFSmallWindowShellPresenter.m"
MF_PLIST="$MF_ROOT/prefs/Resources/Root.plist"
MF_CONTRACTS="$MF_ROOT/docs/BUSINESS-CONTRACTS.md"
MF_GUIDE="$MF_ROOT/prefs/Resources/UserGuide.plist"
require "$MF_REC_H" 'BOOL outsideDoubleTapCloses' 'the lightweight target carries no outside-double-tap flag'
require "$MF_REC_M" 'MFSmallWindowInputRegionBackground' 'the recognizer has no Background branch for the tap pair'
require "$MF_REC_M" 'lastOutsideTap' 'outside taps are not tracked separately from white-bar taps'
require "$MF_SHELL" 'MFSmallWindowPreferenceBool(@"OutsideDoubleTapCloseEnabled", NO)' 'the shell does not read the switch (default off)'
require "$MF_SHELL" 'target.outsideDoubleTapCloses' 'the shell does not hand the switch to the input owner'
require "$MF_SHELL" 'lightweight-outside-double-tap-close-keepalive-requested' 'an outside double-tap close leaves no distinct event'
require "$MF_SHELL" 'lightweight-outside-single-tap-yield-deferred' 'the deferred single-tap yield leaves no event'
require "$MF_SHELL" 'pendingOutsideYieldGeneration' 'the single-tap yield is not deferred for the pair window'
require "$MF_SHELL" 'MF_SMALL_WINDOW_TAP_PAIR_MAXIMUM_INTERVAL' 'the deferral does not use the shared pair interval'
require "$MF_ROOT/SmallWindow/Geometry/MFSmallWindowInputPolicy.h" 'MF_SMALL_WINDOW_TAP_PAIR_MAXIMUM_INTERVAL' 'the pair interval is not a named constant'
python3 - "$MF_PLIST" "$MF_CONTRACTS" "$MF_GUIDE" <<'PY'
import plistlib, sys
root = plistlib.load(open(sys.argv[1], 'rb'))
items = root['items']
sw = next((s for s in items if s.get('key') == 'OutsideDoubleTapCloseEnabled'), None)
assert sw is not None, 'the switch is missing from Root.plist'
assert sw['cell'] == 'PSSwitchCell' and sw['default'] is False and sw['label'] == '双击窗外关闭小窗'
groups = [i for i, s in enumerate(items) if s['cell'] == 'PSGroupCell']
start = next(i for i in groups if items[i].get('label') == '小窗')
end = next((i for i in groups if i > start), len(items))
assert items.index(sw) in range(start + 1, end), 'the switch lives in the 小窗 group'
assert '不会传给下层 App' in items[start]['footerText'], 'the footer does not say the outside taps stay with MeiFlow'
assert '延迟' in items[start]['footerText'] or '稍后' in items[start]['footerText'], 'the footer does not mention the deferred single-tap minimize'
contracts = open(sys.argv[2], encoding='utf-8').read()
assert '`OutsideDoubleTapCloseEnabled`' in contracts and '双击窗外' in contracts, 'BUSINESS-CONTRACTS does not document the switch'
guide = plistlib.load(open(sys.argv[3], 'rb'))
page3 = '\n'.join(guide['pages'][2]['items'])
assert '双击窗外' in page3, 'guide page 3 does not mention the outside double tap'
settings = '\n'.join(i for s in next(p for p in guide['pages'] if p['title'] == '设置项清单')['sections'] for i in s['items'])
assert '双击窗外关闭小窗' in settings, 'the guide settings list does not name the switch'
print('PASS outside double-tap close: default-off switch in 小窗, recognizer Background pair rule, deferred single-tap yield, events, contracts and guide')
PY
