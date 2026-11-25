#!/bin/sh
# Behavior test of the interprocess bridge core (Runtime/MFInterprocessBridgeCore.m),
# compiled as is with the CFMessagePort primitives and the Darwin post faked:
# the barrage tap-to-open request, the keyboard dismissal command and the
# foreground state publish. Each scenario runs in a fresh process.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
TMP=$(mktemp -d /private/tmp/mf-bridge-core-contract.XXXXXX)
trap 'rm -rf "$TMP"' EXIT HUP INT TERM
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation -I "$ROOT" \
    "$ROOT/tests/MFBridgeCoreContractTests.m" -o "$TMP/test"
for mode in barrage-open keyboard-dismissal foreground-dedupe barrage-audience; do
    "$TMP/test" "$mode"
done
