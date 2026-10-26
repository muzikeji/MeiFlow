#!/bin/sh
# QQ submission, completion and unchanged gate through the shared live
# publication (434), with the QQ call site's currency rules.
set -eu
MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_OUTPUT=$(mktemp -d /private/tmp/mf-qq-publication-epoch.XXXXXX)
trap 'rm -rf "$MF_OUTPUT"' EXIT HUP INT TERM

# The harness repeats the QQ call site's blocks; keep them identical.
python3 - "$MF_PROJECT_DIR" <<'PY'
import pathlib, sys
root = pathlib.Path(sys.argv[1])
runtime = (root / 'QuickReply/App/MFPlatformQuickReplyRuntime.m').read_text()
qq = runtime[runtime.index('- (void)publishQQLiveDisplaySessions {'):]
qq = qq[:qq.index('\n}\n')]
for needed in (
    '[self submitLiveDisplayItems:items',
    'return [weakSelf.qqAdapter.qqPseudonymKeyMaterial.keyID isEqualToString:pseudonymKeyID] &&\n            weakSelf.qqAdapter.qqDisplayInventoryRevision == inventoryRevision;',
    'return session.qqDisplayInventoryRevision == inventoryRevision;',
    'inventoryAvailable:inventoryAvailable',
):
    assert needed in qq, needed
douyin = (root / 'QuickReply/App/MFDouyinQuickReplyAdapter+Live.inc').read_text()
assert douyin.count('[self.runtime submitLiveDisplayItems:items') == 1  # audit D6: the Douyin adapter publishes through the runtime
for path in ('QuickReply/App/MFPlatformQuickReplyRuntime.m', 'QuickReply/App/MFDouyinQuickReplyAdapter+Live.inc'):
    assert 'publishLiveDisplayItems:' not in (root / path).read_text(), path + ' must publish through the shared method'
print('PASS QQ and Douyin publish through the shared live publication')
PY

cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation \
    "$MF_TEST_DIR/MFQQLivePublicationEpochTests.m" -o "$MF_OUTPUT/test"
"$MF_OUTPUT/test"
