#!/bin/sh
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
HEADER="$ROOT/QuickReply/MFPlatformQuickReplyTransport.h"
TRANSPORT="$ROOT/QuickReply/MFPlatformQuickReplyTransport.m"
ADAPTER="$ROOT/QuickReply/MFDouyinQuickReplyAdapter.inc"
fail(){ echo "MFDouyin authoritative-empty source test failed: $1" >&2; exit 1; }
contains(){ grep -Fq -- "$2" "$1" || fail "$3"; }
contains "$HEADER" 'clearLegacyPublicationForCurrentGenerationWithCompletion' \
  'legacy transport must expose an explicit authoritative-empty operation'
contains "$TRANSPORT" 'authoritativeEmpty' \
  'legacy transport must carry an explicit empty-publication marker'
contains "$ADAPTER" 'clearLegacyPublicationForCurrentGenerationWithCompletion' \
  'Douyin authoritative-empty must submit the clear operation'
contains "$ADAPTER" 'authoritative-empty' \
  'Douyin must retain an explicit authoritative-empty evidence boundary'
echo 'MFDouyin authoritative-empty source tests passed'
