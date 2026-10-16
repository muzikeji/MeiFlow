#!/bin/sh
set -eu
# Development-time ABI census and shape evidence print only with verbose
# diagnostics on (428): a QQ / Douyin start used to emit ~800 such lines plus
# a class walk, and every small-window open a dozen getter / ABI dumps.
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
python3 - "$ROOT" <<'PY'
import pathlib, re, sys
r = pathlib.Path(sys.argv[1])
probe = (r / 'QuickReply/MFPlatformConversationABIDiagnosticProbe.m').read_text()
start = probe[probe.index('- (void)startPassiveForPlatform:'):]
assert start.index('if (!MFVerboseLoggingEnabled()) {') < start.index('self.started = YES;'), \
    'the ABI census starts only with verbose diagnostics'
observer = (r / 'SmallWindow/Scene/MFSceneOrientationSystemObserver.m').read_text()
observe = observer[observer.index('static void MFSystemOrientationObserve('):]
assert '!MFVerboseLoggingEnabled()) return;' in observe[:observe.index('MFSystemOrientationFacts(')], \
    'orientation facts are read only with verbose diagnostics'
provider = (r / 'SmallWindow/Scene/MFIOS17SceneSessionProvider.m').read_text()
for stage in ('system-orientation-getter-v286',):
    assert 'NSLog(@"[MeiFlow] small-window evidence stage=' + stage not in observer
for stage in ('presentation-private-class-v151', 'presentation-object-abi-v151',
              'native-surface-candidate-abi-v139'):
    assert 'MFVerboseLog(@"[MeiFlow] small-window evidence stage=' + stage in provider, stage
    assert 'NSLog(@"[MeiFlow] small-window evidence stage=' + stage not in provider, stage
print('PASS verbose evidence gate: ABI census, orientation facts and shape dumps are verbose-only')
PY
