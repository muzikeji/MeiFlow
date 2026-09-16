#!/bin/sh
set -eu
MF_TEST_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TEST_TMP=$(mktemp -d /private/tmp/mf-barrage-admission.XXXXXX)
trap 'rm -rf "$MF_TEST_TMP"' EXIT HUP INT TERM
cc -std=c11 -Wall -Wextra -Werror "$MF_TEST_ROOT/Barrage/MFBarrageGeometry.c" \
  "$MF_TEST_ROOT/tests/MFBarrageScheduleAdmissionTests.c" -lm -o "$MF_TEST_TMP/test"
"$MF_TEST_TMP/test"
