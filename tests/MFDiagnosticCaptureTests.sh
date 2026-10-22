#!/bin/sh
set -eu
python3 "$(dirname -- "$0")/MFDiagnosticInstallTests.py"
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
TMP=$(mktemp -d /private/tmp/mf-diagnostic-tests.XXXXXX)
trap 'rm -rf "$TMP"' EXIT HUP INT TERM
CFLAGS='-fobjc-arc -fblocks -Wall -Wextra -Werror -Wno-deprecated-declarations -DMF_DIAGNOSTIC_TESTING=1'
cc $CFLAGS -framework Foundation \
    "$ROOT/Runtime/Diagnostics/MFDiagnosticSessionStore.m" \
    "$ROOT/Runtime/Diagnostics/MFDiagnosticPaths.m" \
    "$ROOT/tests/MFDiagnosticCaptureStoreTests.m" -o "$TMP/store-tests"
"$TMP/store-tests"
cc $CFLAGS -framework Foundation "$ROOT/Runtime/Diagnostics/MFDiagnosticPaths.m" "$ROOT/Runtime/Diagnostics/MFDiagnosticLogSource.m" "$ROOT/tests/MFDiagnosticLogSourceTests.m" -o "$TMP/source-tests"
"$TMP/source-tests"
cc $CFLAGS -framework Foundation "$ROOT/Runtime/Diagnostics/MFDiagnosticPaths.m" "$ROOT/Runtime/Diagnostics/MFDiagnosticLogSource.m" "$ROOT/Runtime/Diagnostics/MFDiagnosticSessionStore.m" "$ROOT/tests/MFDiagnosticCollectorTests.m" -o "$TMP/collector-tests"
"$TMP/collector-tests"
cc $CFLAGS -framework Foundation -lz "$ROOT/Runtime/Diagnostics/MFDiagnosticArchive.m" "$ROOT/tests/MFDiagnosticArchiveTests.m" -o "$TMP/archive-tests"
python3 - "$TMP" <<'PY'
import pathlib,sys,subprocess,zipfile,hashlib,os
r=pathlib.Path(sys.argv[1]); a=r/'原始.log'; b=r/'large.bin'
a.write_bytes(('original 系统日志\n'*1000).encode()+b'\xff\xfe')
with b.open('wb') as f: f.truncate((4*1024**3+37) if os.environ.get('MF_DIAGNOSTIC_LARGE_TEST') else 145*1024**2+37)
subprocess.run([str(r/'archive-tests'),str(r/'capture.zip'),str(a),str(b)],check=True)
with zipfile.ZipFile(r/'capture.zip') as z:
 assert z.testzip() is None
 assert z.read(a.name)==a.read_bytes()
 assert z.getinfo(b.name).file_size==b.stat().st_size
 assert z.getinfo(b.name).extract_version==45
assert subprocess.run([str(r/'archive-tests'),str(r/'capture.zip'),str(a)],capture_output=True).returncode!=0
print('PASS ZIP64: raw UTF8/invalid bytes, CRC, complete sizes, >140MiB (or >4GiB optional), no overwrite')
PY
cc $CFLAGS -fsyntax-only "$ROOT/Diagnostics/main.m" "$ROOT/Diagnostics/MFNativeLogStream.m"
python3 - "$ROOT" <<'PY'
import pathlib, plistlib, sys
r=pathlib.Path(sys.argv[1])
p=plistlib.loads((r/'prefs/Resources/Root.plist').read_bytes())
items=p['items']
switch=next(x for x in items if x.get('id')=='MFDiagnosticCaptureSwitch')
assert switch['cell']=='PSSwitchCell' and switch['get']=='diagnosticCaptureValue:'
assert switch['set']=='setDiagnosticCaptureValue:specifier:'
assert items[items.index(switch)+1]['action']=='showDiagnosticReports'
assert not any(x.get('action')=='captureNormalApplicationLaunchObservation' for x in items)
control=plistlib.loads((r/'layout/Library/libSandy/MeiFlowDiagnostics.plist').read_bytes())
assert control['AllowedProcesses']==['com.apple.Preferences']
assert all(x['mach_name']=='com.xcode.meiflow.diagnostics.ipc' for x in control['Extensions'])
make=(r/'Makefile').read_text()
assert 'SUBPROJECTS += prefs Diagnostics' in make
assert 'MFDiagnosticCollector.m' not in make and 'MFDiagnosticLog.m' not in make
camera=make.split('MeiFlowCamera_FILES =',1)[1].split('\n',1)[0]
assert 'MFDiagnosticIdentityReporter.m' in camera and 'MFDiagnosticSessionStore.m' not in camera
main=(r/'Diagnostics/main.m').read_text();client=(r/'prefs/MFDiagnosticClientTransport.m').read_text()
assert 'self.source.rawHandler=' in main and 'MFRunNativeLogStream()' in main
assert '30*60' not in main and '130*1024*1024' not in main+client
assert 'MFDiagnosticFileIdentity' in client and 'entry[@"sha256"]' in client
ui=(r/'prefs/MFDiagnosticSettingsUI.m').read_text()
assert 'MFDiagnosticRequest(' not in ui and 'MFDiagnosticClient' in ui
# Audit B5: on-demand service, idle exit, usage reminder (never a quota).
daemon=plistlib.loads((r/'layout/Library/LaunchDaemons/com.xcode.meiflow.diagnostics.plist').read_bytes())
assert daemon['MachServices']=={'com.xcode.meiflow.diagnostics.ipc':True} and daemon['UserName']=='root'
assert not daemon.get('KeepAlive') and not daemon.get('RunAtLoad')
assert '@"MachServices":@{MFDiagnosticPortName:@YES}' in main and '@"KeepAlive"' not in main and '@"RunAtLoad"' not in main
assert 'MFDiagnosticShouldExitIdle(status,self.source!=nil' in main and 'self.lastRequestUptime=NSProcessInfo.processInfo.systemUptime' in main
assert 'kCFMessagePortReceiveTimeout' in client
assert 'MFDiagnosticUsageExceeded(' in ui and 'MFDiagnosticReminderSeconds=2*60*60' in ui and 'MFDiagnosticReminderBytes=1024ull*1024*1024' in ui
assert 'remindDiagnosticUsageIfNeeded' in ui and '@"停止采集"' in ui and 'durationLimit' not in ui and 'sessionByteLimit' not in ui
print('PASS wiring: one daemon, one profile, raw sink, current client/UI, no duration/export quota, SHA checks, on-demand launchd + idle exit + usage reminder')
PY
