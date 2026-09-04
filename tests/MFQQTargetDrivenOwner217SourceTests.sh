#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_SOURCE="$MF_PROJECT_DIR/QuickReply/MFQQAIOFactoryPassiveProbe.m"
MF_RUNTIME="$MF_PROJECT_DIR/QuickReply/MFPlatformQuickReplyRuntime.m"
MF_ACTIVATION="$MF_PROJECT_DIR/QuickReply/MFQuickReplyActivationPipeline.inc"
MF_MAKEFILE="$MF_PROJECT_DIR/Makefile"
MF_PACKAGE_217="$MF_PROJECT_DIR/packages/com.xcode.meiflow_0.8.8-217_iphoneos-arm64e.deb"
MF_PACKAGE_217_SHA256=7dd44884997c3b1908677afa9d0753a752792b54a05b64482aee86c08a3ee0a8
MF_HOOKS=$(mktemp /private/tmp/mf-qq-target-owner-hooks-217.XXXXXX)
MF_PUBLISH=$(mktemp /private/tmp/mf-qq-target-owner-publish-217.XXXXXX)
MF_QQ_BRANCH=$(mktemp /private/tmp/mf-qq-target-owner-production-217.XXXXXX)
trap 'rm -f "$MF_HOOKS" "$MF_PUBLISH" "$MF_QQ_BRANCH"' \
    EXIT HUP INT TERM

fail() {
    echo "MFQQTargetDrivenOwner217 source test failed: $1" >&2
    exit 1
}

sed -n \
    '/^static id MFQQAIOFactoryHookThree(/,/^static __attribute__((noinline)) void MFQQAIOFactoryHookAsync(/p' \
    "$MF_SOURCE" > "$MF_HOOKS"
sed -n \
    '/^- (void)publishQQLiveDisplaySessions {/,/^- (void)publishSessions {/p' \
    "$MF_RUNTIME" > "$MF_PUBLISH"
sed -n \
    '/if (\[self.platformIdentifier isEqualToString:@"qq"\]) {/,/^    } else {/p' \
    "$MF_ACTIVATION" > "$MF_QQ_BRANCH"

for required in \
    MFQQCallerStreamingRange.h \
    MFQQCallerStreamingRangeInit \
    MFQQCallerStreamingRangeConsider \
    MFQQAIOCallerTarget \
    callerOwnershipTargets \
    callerOwnershipResolutionScheduled \
    noteImmediateCallerOwnershipForCandidate \
    scheduleCallerOwnershipResolutionIfReady \
    caller-target-captured \
    caller-stream-summary \
    'targetCount=2' \
    'streaming=1' \
    'fullTableStored=0' \
    'retainedEntryCount=%lu' \
    'imageMethodCount=%lu' \
    'knownOriginalMethodCount=%lu' \
    MFQQAIOConsiderKnownOriginalFactoryMethods \
    'originalFactoryMethodRestoredToOwnershipScan=%d' \
    'methodCount=%lu' \
    'classCount=%lu' \
    'positiveControlExpected=%d' \
    'positiveControlMatched=%d' \
    QOS_CLASS_UTILITY \
    objc_copyClassNamesForImage \
    class_copyMethodList \
    method_getImplementation \
    method_getName \
    method_getTypeEncoding \
    caller-owner-candidate \
    rangeBounded=%d \
    candidateCount=%lu \
    owner=%@ \
    selector=%@ \
    types=%@ \
    versionRead=0 \
    offsetGated=0 \
    absoluteAddressLogged=0 \
    selectorInvokedByProbe=0 \
    navigationMutated=0; do
    grep -Fq "$required" "$MF_SOURCE" ||
        fail "217 target-driven evidence is missing: $required"
done

for required in \
    'ForCandidate:@"factory-title-param"' \
    '@"factory-contact-title-param"' \
    ntaioContactPresent \
    ocContactPresent \
    titleNonempty \
    extParameterPresent \
    valueLogged=0; do
    grep -Fq "$required" "$MF_HOOKS" ||
        fail "217 factory hot-path evidence is missing: $required"
done

for forbidden in \
    objc_copyClassNamesForImage \
    class_copyMethodList \
    objc_getClassList; do
    if grep -Fq "$forbidden" "$MF_HOOKS"; then
        fail "217 scans runtime classes inside the factory hot path: $forbidden"
    fi
done

for forbidden in \
    callerOwnershipEntries \
    prepareCallerOwnershipMapForImplementation \
    MFQQAIOBuildCallerOwnershipEntries \
    MFQQCallerOwnershipRange \
    MFQQAIOCallerOwnershipMaximumMethodCount \
    caller-owner-map-ready \
    qsort \
    0xd91ac80 \
    0xd95b310; do
    if grep -Fq "$forbidden" "$MF_SOURCE"; then
        fail "217 retains the startup full-table architecture: $forbidden"
    fi
done

for forbidden in \
    MFObservedQQCommonUtilGroupControlledRouteProbeNotification \
    runQQHighLevelGroupControlledProbe \
    'com.xcode.meiflow.qq.commonutil.group.probe.214' \
    pushViewController \
    presentViewController \
    method_invoke; do
    if grep -Fq "$forbidden" "$MF_SOURCE" "$MF_RUNTIME"; then
        fail "217 contains forbidden route/navigation behavior: $forbidden"
    fi
done

grep -Fq 'session.qqAvatarChatType == 1' "$MF_PUBLISH" ||
    fail '217 production publication no longer keeps C2C enabled'
grep -Fq 'session.qqAvatarChatType == 1' "$MF_QQ_BRANCH" ||
    fail '217 production QQ activation no longer preserves C2C'

grep -Fq 'QuickReply/MFQQCallerStreamingRange.c' "$MF_MAKEFILE" ||
    fail '217 streaming helper is not compiled'
if grep -Fq 'QuickReply/MFQQCallerOwnershipRange.c' "$MF_MAKEFILE"; then
    fail '217 still compiles the orphaned startup-table range helper'
fi
[ -f "$MF_PACKAGE_217" ] ||
    fail 'verified 217 target-driven owner package is missing'
MF_ACTUAL_PACKAGE_217_SHA256=$(shasum -a 256 "$MF_PACKAGE_217" |
    awk '{print $1}')
[ "$MF_ACTUAL_PACKAGE_217_SHA256" = "$MF_PACKAGE_217_SHA256" ] ||
    fail 'verified 217 target-driven owner package changed'

echo 'MFQQTargetDrivenOwner217 source tests passed'
