#!/bin/sh
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
SRC="$ROOT/QuickReply/WeChat/MFWeChatLiveDisplayProducer.m"
fail(){ echo "MFWeChat transient inventory source test failed: $1" >&2; exit 1; }
contains(){ grep -Fq -- "$2" "$1" || fail "$3"; }
contains "$SRC" 'MFWeChatTransientInventoryRetentionSeconds' \
  'transient inventory retention must have a bounded lifetime'
contains "$SRC" 'transient-unready' \
  'invalid candidates must be classified as transient-unready'
contains "$SRC" 'lastPublicationConfirmed' \
  'transient inventory handling must distinguish a confirmed publication'
contains "$SRC" 'inventoryEpoch' \
  'transient retention must be generation/epoch bound'
echo 'MFWeChat transient inventory source tests passed'
