#!/bin/sh
# The keyboard frame publish on the real bridge core; the test includes the
# unit and fakes only the CFMessagePort to SpringBoard.
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-keyboard-frame-transport.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation \
 -I "$MF_ROOT" -I "$MF_ROOT/Runtime" "$MF_ROOT/tests/MFKeyboardFrameTransportTests.m" -o "$MF_TMP/test"
"$MF_TMP/test"
