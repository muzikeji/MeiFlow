#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_SOURCE="$MF_PROJECT_DIR/QuickReply/MFQQAIOFactoryPassiveProbe.m"
MF_PACKAGE_216="$MF_PROJECT_DIR/packages/com.xcode.meiflow_0.8.8-216_iphoneos-arm64e.deb"
MF_PACKAGE_216_SHA256=afb0a13ee59e73287e310a0bfc2785281eabd83e07078c89950066cc6314e435

fail() {
    echo "MFQQCallerOwnerMapFailure216 baseline test failed: $1" >&2
    exit 1
}

[ -f "$MF_PACKAGE_216" ] ||
    fail 'verified 216 method-limit package is missing'
MF_ACTUAL_PACKAGE_216_SHA256=$(shasum -a 256 "$MF_PACKAGE_216" |
    awk '{print $1}')
[ "$MF_ACTUAL_PACKAGE_216_SHA256" = "$MF_PACKAGE_216_SHA256" ] ||
    fail 'verified 216 method-limit package changed'

for obsolete in \
    MFQQAIOCallerOwnershipBuildFailureMethodLimit \
    MFQQAIOCallerOwnershipBuildReport \
    MFQQAIOCallerOwnershipMaximumMethodCount \
    callerOwnershipEntries \
    caller-owner-map-ready; do
    if grep -Fq "$obsolete" "$MF_SOURCE"; then
        fail "failed 216 startup-table diagnostic remains current: $obsolete"
    fi
done

for required in \
    caller-target-captured \
    caller-stream-summary \
    streaming=1 \
    fullTableStored=0; do
    grep -Fq "$required" "$MF_SOURCE" ||
        fail "current target-driven replacement is missing: $required"
done

echo 'MFQQCallerOwnerMapFailure216 baseline tests passed'
