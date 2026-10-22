#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-dock-revocation.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
python3 - "$MF_ROOT" "$MF_TMP/test.m" <<'PYCODE'
from pathlib import Path
import sys
root,out=map(Path,sys.argv[1:]);s=(root/'QuickReply/SpringBoard/MFQuickSessionDockView.m').read_text()
def method(selector):
 a=s.index(selector);b=s.find('\n- (',a+2);return s[a:b] if b>=0 else s[a:]
body='\n'.join(method(x) for x in ['- (NSUInteger)renderableItemCount','- (BOOL)hasRenderableItems','- (void)applySnapshot:','- (void)applyDeferredSnapshotIfReady','- (nullable MFQuickSessionDockItem *)itemForHandle:','- (void)updateControlEnabledStates','- (void)handleAvatarTap:'])
out.write_text((root/'tests/MFQuickSessionDockRevocationTests.m.in').read_text().replace('/* PRODUCTION_METHODS */',body))
PYCODE
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation -I "$MF_ROOT/QuickReply/Shared" -I "$MF_ROOT/QuickReply/SpringBoard" -I "$MF_ROOT/QuickReply/WeChat" -I "$MF_ROOT/QuickReply/App" -I "$MF_ROOT/QuickReply/Extension" \
 "$MF_ROOT/QuickReply/SpringBoard/MFQuickSessionDockInteractionPolicy.m" "$MF_TMP/test.m" -o "$MF_TMP/test"
"$MF_TMP/test"
