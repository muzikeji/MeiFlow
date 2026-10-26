#!/bin/sh
set -eu
# Development-time ABI census and shape evidence print only with verbose
# diagnostics on (428): a QQ / Douyin start used to emit ~800 such lines plus
# a class walk, and every small-window open a dozen getter / ABI dumps.
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
python3 - "$ROOT" <<'PY'
import pathlib, re, sys
r = pathlib.Path(sys.argv[1])
probe = (r / 'QuickReply/App/MFPlatformConversationABIDiagnosticProbe.m').read_text()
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

# 431 (audit D12 / B15): development evidence is not even started without
# verbose diagnostics; in Apps the switch comes from the published flags.
def block_after(text, anchor, length=400):
    i = text.index(anchor)
    return text[i:i + length]
tweak = (r / 'Tweak.xm').read_text()
gate = 'if (MFVerboseLoggingEnabled()) {'
assert tweak.count('[MFAppLifecycleDiagnostics start];') == 1
assert '[MFAppLifecycleDiagnostics start];' in block_after(tweak, gate, 120), \
    'App lifecycle diagnostics (hooks, pulses) start only with verbose diagnostics'
assert tweak.count('[MFSystemPresentationDiagnostics writeSnapshot];') == 1
snapshot = tweak.index('[MFSystemPresentationDiagnostics writeSnapshot];')
assert tweak.rindex(gate, 0, snapshot) > tweak.rindex('dispatch_after', 0, snapshot), \
    'the presentation ABI snapshot is written only with verbose diagnostics'
assert '[MFSystemPresentationDiagnostics removeSnapshot];' in tweak[snapshot:snapshot + 200], \
    'without verbose diagnostics a stale presentation snapshot is removed'
lifecycle = (r / 'SmallWindow/Service/MFSmallWindowService+Lifecycle.inc').read_text()
# D20: one start in the composition root (start-up), one in the front-display method.
composition = (r / 'SmallWindow/Service/MFSmallWindowComposition.m').read_text()
starts = [(text, i) for text in (lifecycle, composition) for i in range(len(text)) if text.startswith('[orientationAuthorityProbe start];', i)]
assert len(starts) == 2 and all(text.rindex(gate, 0, i) > i - 120 for text, i in starts), \
    'the orientation authority probe starts only with verbose diagnostics'
front = lifecycle.index('observeFrontDisplay:frontDisplay')
assert lifecycle.rindex(gate, 0, front) > front - 200, 'front-display evidence is verbose-only'
orientation = (r / 'SmallWindow/Scene/MFSceneOrientationAuthorityProbe.m').read_text()
for method in ('- (void)observeFrontDisplay:', '- (void)observeWorkspaceRoute:'):
    body = orientation[orientation.index(method):]
    body = body[:body.index('NSThread.isMainThread')]
    assert '!self.started || !MFVerboseLoggingEnabled()' in body, method
for path in ('SmallWindow/Scene/MFSceneOrientationAuthorityProbe.m', 'SmallWindow/Scene/MFSceneLaunchLayoutContextProbe.m'):
    text = (r / path).read_text()
    prepare = block_after(text, '- (void)handleMainTransitionPrepare:(NSNotification *)notification {', 120)
    assert 'if (!MFVerboseLoggingEnabled()) {' in prepare, path
launch = (r / 'SmallWindow/Scene/MFSceneLaunchLayoutContextProbe.m').read_text()
assert '!MFVerboseLoggingEnabled() ||' in block_after(launch, '- (void)observeProviderWorkspaceRequest:', 700), \
    'launch layout snapshots are verbose-only'
diagnostics = (r / 'SmallWindow/Service/MFSmallWindowService+Diagnostics.inc').read_text()
pulse = block_after(diagnostics, '- (void)handleAppDiagnosticPulse:', 300)
assert 'if(!MFVerboseLoggingEnabled())return;' in pulse, 'App pulses are ignored without verbose diagnostics'
assert 'NSLog(@"[MeiFlow] app-lifecycle-surface' not in diagnostics
route = (r / 'QuickReply/App/MFQQRemoteNotificationRoute.m').read_text()
assert 'NSUInteger expectedCount = MFVerboseLoggingEnabled() ? 3 : 1;' in route, \
    'only the production basic route hook installs without verbose diagnostics'
note = block_after(route, '                  userInfo:(id)userInfo {', 200)
assert 'if (!MFVerboseLoggingEnabled()) {' in note and 'return 0;' in note, \
    'route invocations are not recorded without verbose diagnostics'
print('PASS verbose evidence gate: App lifecycle hooks, presentation snapshot, orientation / launch probes and QQ route evidence need verbose diagnostics')

# 433 (audit B10): evidence dumps and per-event state are verbose-only in the
# main dylib; outcome lines (failed / cancelled / aborted / rejected /
# exception / committed / route decision) stay unconditional.
make = (r / 'Makefile').read_text().split('MeiFlowCamera_FILES')[0]
sources = set(re.findall(r'([A-Za-z0-9_/+]+\.(?:m|xm|c))', make))
sources |= {str(p.relative_to(r)) for p in r.rglob('*.inc')}
gated = [
    r'small-window evidence stage=',
    r'bridge event=(keyboard-frame|foreground-state|published|keyboard-state-received|keyboard-state-published) ',
    r'task-bridge stage=(protected-snapshot-refresh|protected-snapshot-refresh-coalesced|switcher-sync|switcher-layout-completion) ',
    r'task-bridge stage=%@ transaction=',
    r'keyboard-carrier stage=(keyboard-frame-transient|frame-rebased|reference-geometry-v295|reacquire-scheduled|lock-state|system-top-touch-latched|mount-deferred|top-drag-began) ',
    r'external-app-diagnostic event=%@ data=',
]
outcome = re.compile(r'small-window evidence stage=[a-z0-9-]*(failed|cancelled|abort|rejected|exception|committed|route-decision)')
# Audit R11: the bootstrap failure path both hand-offs share logs under its
# callers' stages (bootstrap-handoff-failed-v182 / cold-bootstrap-failed-v185),
# both outcomes; this is the one parameterized stage the gate accepts.
outcome_shared = re.compile(r'small-window evidence stage=%@ bundle=%@ reason=%@ wasActive=%d underlayRestoreIssued=%d')
offenders, kept = [], 0
for name in sorted(sources):
    if name.startswith(('tests/', 'prefs/', '.theos/')) or not (r / name).exists():
        continue
    text = (r / name).read_text()
    for m in re.finditer(r'(?<![A-Za-z])NSLog\(\s*@"\[MeiFlow\] ((?:[^"\\]|\\.)*)"(?:\s*@?"((?:[^"\\]|\\.)*)")?', text):
        body = m.group(1) + (m.group(2) or '')
        if outcome.match(body) or outcome_shared.match(body):
            kept += 1
        elif any(re.match(g, body) for g in gated):
            offenders.append(name + ': ' + body[:70])
assert not offenders, 'evidence / per-event lines must use MFVerboseLog: %s' % offenders
assert kept >= 10, 'outcome lines must stay unconditional (%d)' % kept
print('PASS verbose evidence gate: %d outcome lines stay, evidence and per-event state lines are verbose-only' % kept)
PY
