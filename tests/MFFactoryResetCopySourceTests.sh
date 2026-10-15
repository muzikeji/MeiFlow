#!/bin/sh
# Source test: the reset confirmation and the recovery group footer describe
# what MFFactoryReset actually does. It does not delete the root-owned
# diagnostics reports, and it terminates the running WeChat / QQ / Douyin.
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
python3 - "$MF_ROOT" <<'PY'
import pathlib, plistlib, sys
r = pathlib.Path(sys.argv[1])
controller = (r / 'prefs/MFRootListController.m').read_text()
start = controller.index('- (void)resetAllMeiFlowSettings {')
alert = controller[start:controller.index('\n}\n', start)]
reset = (r / 'Runtime/MFFactoryReset.m').read_text()
assert 'Logs/MeiFlowDiagnostics' not in reset, 'reset still leaves the diagnostics reports alone'
assert '诊断记录' not in alert, 'the confirmation must not promise to clear diagnostics records'
assert '不会删除已保存的诊断日志报告' in alert, 'the confirmation says the diagnostics reports stay'
assert '会被立即结束' in alert and '_exit(0)' in reset, 'the confirmation says the running conversation Apps are terminated'
items = plistlib.loads((r / 'prefs/Resources/Root.plist').read_bytes())['items']
footer = next(i for i in items if i.get('cell') == 'PSGroupCell' and i.get('label') == '恢复与重置')['footerText']
assert '诊断日志报告不受影响' in footer and '立即结束' in footer
print('PASS reset copy: diagnostics reports kept and said so, conversation Apps terminated and said so')
PY
