#!/bin/sh
set -eu
MF_GUIDE_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_GUIDE_TMP=$(mktemp -d /private/tmp/mf-user-guide.XXXXXX)
trap 'rm -rf "$MF_GUIDE_TMP"' EXIT HUP INT TERM
cc -fobjc-arc -Wall -Wextra -Werror -framework Foundation -I "$MF_GUIDE_ROOT" \
    "$MF_GUIDE_ROOT/tests/MFUserGuideModelTests.m" "$MF_GUIDE_ROOT/prefs/MFUserGuideModel.m" \
    -o "$MF_GUIDE_TMP/test"
"$MF_GUIDE_TMP/test" "$MF_GUIDE_ROOT"
