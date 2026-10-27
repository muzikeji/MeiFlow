#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_HEADER="$MF_PROJECT_DIR/QuickReply/Shared/MFABICapabilityResolver.h"
MF_SOURCE="$MF_PROJECT_DIR/QuickReply/Shared/MFABICapabilityResolver.m"
MF_MAKEFILE="$MF_PROJECT_DIR/Makefile"
MF_RUNNER="$MF_TEST_DIR/run.sh"

fail() {
    echo "MF ABI capability resolver source test failed: $1" >&2
    exit 1
}

contains() {
    file=$1
    needle=$2
    label=$3
    grep -Fq -- "$needle" "$file" || fail "$label"
}

reject() {
    file=$1
    needle=$2
    label=$3
    if grep -Fq -- "$needle" "$file"; then
        fail "$label"
    fi
}

count_exactly() {
    file=$1
    needle=$2
    expected=$3
    label=$4
    actual=$(awk -v needle="$needle" '
        {
            line = $0
            while ((position = index(line, needle)) > 0) {
                count += 1
                line = substr(line, position + length(needle))
            }
        }
        END { print count + 0 }
    ' "$file")
    [ "$actual" -eq "$expected" ] ||
        fail "$label (expected $expected, found $actual)"
}

[ -f "$MF_HEADER" ] || fail 'resolver header is missing'
[ -f "$MF_SOURCE" ] || fail 'resolver source is missing'

# The resolver's behavior (direct method found through the hierarchy, the
# image reduced to a basename, exact type and owner identity, the offset as
# diagnostic only, the MiYou image family anchored on prefix / suffix / exactly
# sixteen hex characters, one metadata-to-decision calculation with every
# admission input) is tested on the compiled unit by
# MFABICapabilityResolverTests (2026-10-27). The test seam stays a rule:
contains "$MF_SOURCE" '#if defined(MF_ABI_CAPABILITY_RESOLVER_TESTING)' \
    'decision test seam must remain compile-time test-only'

for prohibited in \
    'objc_msgSend' \
    'NSInvocation' \
    'performSelector' \
    'valueForKey:' \
    'objectForKey:' \
    'object_getIvar' \
    'class_getInstanceVariable' \
    'NSLog' \
    '%p' \
    'fullPath'
do
    reject "$MF_SOURCE" "$prohibited" \
        "resolver must remain receiver-free and privacy-preserving: $prohibited"
done

if grep -Eiq '(^|[[:space:](,])receiver([[:space:]*,)]|$)|App[[:space:]]*\*' \
        "$MF_HEADER" "$MF_SOURCE"; then
    fail 'resolver must not accept a receiver or app object'
fi

count_exactly "$MF_MAKEFILE" 'QuickReply/Shared/MFABICapabilityResolver.m' 1 \
    'resolver Makefile membership must be exactly one'
count_exactly "$MF_RUNNER" 'MFABICapabilityResolverSourceTests.sh' 1 \
    'resolver source test runner membership must be exactly one'
count_exactly "$MF_RUNNER" 'MFABICapabilityResolver.m' 2 \
    'resolver must feed its own host test and the QQ registry host test'
