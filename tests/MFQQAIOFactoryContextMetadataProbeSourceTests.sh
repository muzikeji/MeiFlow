#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_SOURCE="$MF_PROJECT_DIR/QuickReply/MFQQAIOFactoryContextMetadataProbe.m"
MF_RUNTIME="$MF_PROJECT_DIR/QuickReply/MFPlatformQuickReplyRuntime.m"
MF_MAKEFILE="$MF_PROJECT_DIR/Makefile"

fail() {
    echo "MFQQAIOFactoryContextMetadataProbe source test failed: $1" >&2
    exit 1
}

[ -f "$MF_SOURCE" ] || fail 'factory/context metadata source is missing'
for class_name in QQAIOOpenService QQNTAIOGenerateService \
    QQAIOViewControllerExBuilder QQAIOBizViewControllerRouter \
    QQAIOBizViewControllerRouterProxy AIOServiceImpl \
    AIOChatServiceRegister GroupAIOChatServiceRegister \
    NTAIOHandlerBuildersProtocolServiceRegister; do
    grep -Fq "$class_name" "$MF_SOURCE" ||
        fail "target class is missing: $class_name"
done

for required in class_copyMethodList method_getTypeEncoding \
                method_getNumberOfArguments class_copyPropertyList \
                property_getAttributes class_copyIvarList \
                ivar_getTypeEncoding dladdr metadataOnly=1 \
                selectorInvoked=0 receiverRead=0 navigationMutated=0; do
    grep -Fq "$required" "$MF_SOURCE" ||
        fail "metadata boundary is missing: $required"
done

for forbidden in MSHookMessageEx objc_msgSend performSelector NSInvocation \
                 pushViewController presentViewController \
                 class_replaceMethod method_setImplementation; do
    if grep -Fq "$forbidden" "$MF_SOURCE"; then
        fail "metadata probe contains forbidden behavior: $forbidden"
    fi
done

grep -Fq 'MFQQAIOFactoryContextMetadataProbe.m' "$MF_MAKEFILE" ||
    fail 'factory/context metadata probe is not compiled'
grep -Fq 'MFQQAIOFactoryContextMetadataProbe' "$MF_RUNTIME" ||
    fail 'QQ list lifecycle does not start the targeted probe'
if grep -Fq 'MFObservedQQControlledRouteProbeDarwinCallback,' "$MF_RUNTIME"; then
    fail '199 still registers the 197/198 controlled route notification'
fi

echo 'MFQQAIOFactoryContextMetadataProbe source tests passed'
