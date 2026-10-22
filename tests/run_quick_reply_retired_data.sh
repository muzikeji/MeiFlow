#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_TEST_BINARY=$(mktemp /private/tmp/mf-quick-reply-retired-data.XXXXXX)
trap 'rm -f "$MF_TEST_BINARY"' EXIT HUP INT TERM

xcrun --sdk macosx clang -fobjc-arc -fblocks -Wall -Wextra -Werror \
    -framework Foundation \
    "$MF_PROJECT_DIR/QuickReply/SpringBoard/MFQuickReplyRetiredData.m" \
    "$MF_TEST_DIR/MFQuickReplyRetiredDataTests.m" \
    -o "$MF_TEST_BINARY"

"$MF_TEST_BINARY"

# SpringBoard runs the cleanup once at start, before the transport and Dock
# come up; no other process touches the SpringBoard-owned directory.
python3 - "$MF_PROJECT_DIR/Tweak.xm" <<'PY'
import sys
s = open(sys.argv[1]).read()
call = 'MFQuickReplyRemoveRetiredSpringBoardData();'
assert s.count(call) == 1, 'the retired-data cleanup must run exactly once'
springboard = s.index('[MFCameraAccessState registerSpringBoardProvider];')
assert springboard < s.index(call) < s.index('[MFPlatformQuickReplyTransport startSpringBoardServerState];'), \
    'the cleanup must run in SpringBoard before the transport starts'
print('PASS retired-data cleanup is wired into SpringBoard start')
PY
