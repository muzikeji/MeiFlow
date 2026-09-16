#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp /private/tmp/mf-barrage-delivery.XXXXXX)
trap 'rm -f "$MF_TMP"' EXIT HUP INT TERM
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation \
 -I "$MF_ROOT" "$MF_ROOT/tests/MFBarrageBridgeDeliveryTests.m" -o "$MF_TMP"
if [ "$#" -eq 0 ]; then set -- current duplicate restart late-main queued-old-server expires-during-batch legacy-request denied revoked-batch revoke-active; fi
for MF_CASE in "$@"; do "$MF_TMP" "$MF_CASE"; done
