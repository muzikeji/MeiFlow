#!/bin/sh
set -eu
# Douyin's authoritative-empty inventory is an empty live publication (425):
# SpringBoard shows no Douyin conversation and stores nothing.
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
ADAPTER="$ROOT/QuickReply/App/MFDouyinQuickReplyAdapter.inc"
LIVE="$ROOT/QuickReply/App/MFDouyinQuickReplyAdapter+Live.inc"
fail(){ echo "MFDouyin authoritative-empty source test failed: $1" >&2; exit 1; }
contains(){ grep -Fq -- "$2" "$1" || fail "$3"; }
python3 - "$ADAPTER" <<'PY' || fail 'Douyin authoritative-empty must publish an empty live inventory'
import sys
s=open(sys.argv[1]).read()
a=s.index('- (BOOL)commitDouyinAuthoritativeEmptyIfPossibleForKnownEmptyDictionary:')
body=s[a:s.index('\n- (',a+2)]
assert 'clearLegacyPublicationForCurrentGenerationWithCompletion' not in body
clear=body.index('[self.runtime.sessionsByIdentity removeAllObjects];')
known=body.index('self.runtime.douyinLiveInventoryKnown = YES;')
publish=body.index('[self.runtime publishSessions];')
assert clear < known < publish
PY
contains "$ADAPTER" 'authoritative-empty' \
  'Douyin must retain an explicit authoritative-empty evidence boundary'
contains "$LIVE" 'inventoryAvailable:YES' \
  'an empty Douyin inventory is published as a complete one'
echo 'MFDouyin authoritative-empty source tests passed'
