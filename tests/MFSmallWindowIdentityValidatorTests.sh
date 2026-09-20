#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-small-window-validator.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM

grep -Fq 'MFSmallWindowValidateIdentity' \
    "$MF_ROOT/SmallWindow/Service/MFSmallWindowService+NativeApplication.inc"
grep -Fq 'MFSmallWindowValidateIdentity' \
    "$MF_ROOT/SmallWindow/Service/MFSmallWindowService+RoleContracts.inc"
grep -Fq 'SmallWindow/Core/MFSmallWindowIdentityValidator.m' \
    "$MF_ROOT/Makefile"

cc -fobjc-arc -Wall -Wextra -Werror -framework Foundation \
    -I "$MF_ROOT" -I "$MF_ROOT/SmallWindow/Core" \
    "$MF_ROOT/tests/MFSmallWindowIdentityValidatorTests.m" \
    "$MF_ROOT/SmallWindow/Core/MFSmallWindowIdentityValidator.m" \
    -o "$MF_TMP/test"
"$MF_TMP/test"
