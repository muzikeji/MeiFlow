#!/bin/sh
# Behavior test of the shared notification object-graph walker (audit R29):
# the header is compiled as is and walked over a small graph.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
TMP=$(mktemp -d /private/tmp/mf-object-graph-walker.XXXXXX)
trap 'rm -rf "$TMP"' EXIT HUP INT TERM
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation -I "$ROOT" \
    "$ROOT/tests/MFNotificationObjectGraphWalkerTests.m" -o "$TMP/test"
"$TMP/test"
