#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_HEADER="$MF_PROJECT_DIR/QuickReply/MFQQAvatarParameterTemplate.h"
MF_SOURCE="$MF_PROJECT_DIR/QuickReply/MFQQAvatarParameterTemplate.m"
MF_MAKEFILE="$MF_PROJECT_DIR/Makefile"
MF_BINARY=$(mktemp /private/tmp/mf-qq-avatar-parameter-template.XXXXXX)
trap 'rm -f "$MF_BINARY"' EXIT HUP INT TERM

fail() {
    echo "MFQQ avatar parameter template test failed: $1" >&2
    exit 1
}

[ -f "$MF_HEADER" ] || fail 'parameter template header is missing'
[ -f "$MF_SOURCE" ] || fail 'parameter template implementation is missing'

xcrun --sdk macosx clang -fobjc-arc -fblocks -Wall -Wextra -Werror \
    -framework Foundation \
    "$MF_SOURCE" \
    "$MF_TEST_DIR/MFQQAvatarParameterTemplateTests.m" \
    -o "$MF_BINARY"
"$MF_BINARY"

for required in safeScalarTree identityCoupled mutableObjectPresent \
                customObjectPresent overLimit comparisonAvailable \
                identityDistinctFromFirst sameObjectAsFirst \
                dictionaryEqual keySetEqual valueShapeEqual templateReady \
                copyTemplateIfReady copyCanonicalJSONIfReady \
                NSJSONWritingSortedKeys; do
    grep -Fq "$required" "$MF_SOURCE" "$MF_HEADER" ||
        fail "parameter template evidence is missing: $required"
done

grep -Fq 'QuickReply/MFQQAvatarParameterTemplate.m' "$MF_MAKEFILE" ||
    fail 'parameter template tracker is not compiled'

echo 'MFQQ avatar parameter template source tests passed'
