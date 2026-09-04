#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_MAKEFILE="$MF_PROJECT_DIR/Makefile"
MF_RUNTIME="$MF_PROJECT_DIR/QuickReply/MFPlatformQuickReplyRuntime.m"
MF_ACTIVATION="$MF_PROJECT_DIR/QuickReply/MFQuickReplyActivationPipeline.inc"

fail() {
    echo "MFQQ production diagnostic retirement 246 source test failed: $1" >&2
    exit 1
}

for retired in \
    MFQQAIOFactoryContextMetadataProbe \
    MFQQAIOFactoryPassiveProbe \
    MFQQCallerStreamingRange
do
    if grep -Fq "$retired" "$MF_MAKEFILE"; then
        fail "$retired remains linked into the production tweak"
    fi
    if grep -Fq "$retired" "$MF_RUNTIME"; then
        fail "$retired remains reachable from the production runtime"
    fi
done

grep -Fq 'MFObservedQQCommonUtilRouteContract' "$MF_RUNTIME" ||
    fail 'the accepted QQ C2C high-level route contract was removed'
grep -Fq 'MFObservedQQGroupProductionRouteContract' "$MF_RUNTIME" ||
    fail 'the accepted QQ group high-level route contract was removed'
grep -Fq 'provider=commonutil-c2c' "$MF_ACTIVATION" ||
    fail 'the production QQ C2C route invocation was removed'
grep -Fq 'provider=groupremote-group' "$MF_ACTIVATION" ||
    fail 'the production QQ group route invocation was removed'
grep -Fq 'MFQQRemoteNotificationRoutePassiveProbe' "$MF_RUNTIME" ||
    fail 'the currently required C2C route wrapper was removed'

echo 'MFQQ production diagnostic retirement 246 source tests passed'
