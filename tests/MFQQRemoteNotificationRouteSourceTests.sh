#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_HEADER="$MF_PROJECT_DIR/QuickReply/App/MFQQRemoteNotificationRoute.h"
MF_SOURCE="$MF_PROJECT_DIR/QuickReply/App/MFQQRemoteNotificationRoute.m"
MF_RUNTIME="$MF_PROJECT_DIR/QuickReply/App/MFPlatformQuickReplyRuntime.m"
MF_MAKEFILE="$MF_PROJECT_DIR/Makefile"

fail() {
    echo "MFQQRemoteNotificationRoute source test failed: $1" >&2
    exit 1
}

count_exactly() {
    MF_NEEDLE=$1
    MF_EXPECTED=$2
    MF_MESSAGE=$3
    MF_ACTUAL=$(grep -Fc "$MF_NEEDLE" "$MF_SOURCE" || true)
    [ "$MF_ACTUAL" -eq "$MF_EXPECTED" ] ||
        fail "$MF_MESSAGE (expected=$MF_EXPECTED actual=$MF_ACTUAL)"
}

runtime_count_exactly() {
    MF_NEEDLE=$1
    MF_EXPECTED=$2
    MF_MESSAGE=$3
    MF_ACTUAL=$(grep -Fc "$MF_NEEDLE" "$MF_RUNTIME" || true)
    [ "$MF_ACTUAL" -eq "$MF_EXPECTED" ] ||
        fail "$MF_MESSAGE (expected=$MF_EXPECTED actual=$MF_ACTUAL)"
}

[ -f "$MF_HEADER" ] || fail 'remote notification route passive header is missing'
[ -f "$MF_SOURCE" ] || fail 'remote notification route passive source is missing'

for selector in \
    'jumpToAIOVC:originType:' \
    'jumpToAIOVC:originType:bodyContent:' \
    'jumpToAIOVC:originType:bodyContent:userInfo:'; do
    grep -Fq "$selector" "$MF_SOURCE" ||
        fail "C2C notification route selector is missing: $selector"
done

for types in \
    'v32@0:8@16Q24' \
    'v40@0:8@16Q24@32' \
    'v48@0:8@16Q24@32@40'; do
    grep -Fq "$types" "$MF_SOURCE" ||
        fail "C2C notification route type contract is missing: $types"
done

# The direct-owner walk is the shared one (2026-11-25 audit R31).
grep -Fq 'class_copyMethodList' "$(dirname "$MF_SOURCE")/../../Runtime/MFPrivateABI.h" ||
    fail "the shared direct-owner lookup no longer walks each class's own method list"
for required in RemoteNotificationCommonUtil \
                owner=RemoteNotificationCommonUtil object_getClass \
                class_getInstanceMethod MFPrivateABIDirectMethodOwner \
                method_getTypeEncoding method_getNumberOfArguments \
                method_getImplementation MFPrivateABIInstallHook dladdr \
                imagePath.lastPathComponent \
                observeViewControllerDidAppear \
                targetClass originType bodyPresent bodyClass \
                userInfoPresent userInfoClass \
                event=install-deferred installAttempted=0 \
                observerOnly=1 versionRead=0 offsetGated=0 \
                identityLogged=0 contentLogged=0 \
                selectorInvokedByProbe=0 navigationMutated=0; do
    grep -Fq "$required" "$MF_SOURCE" ||
        fail "remote notification route evidence is missing: $required"
done

count_exactly 'MFQQRemoteOriginalBasic(' 1 \
    'basic C2C notification route must forward exactly once'
count_exactly 'MFQQRemoteOriginalBody(' 1 \
    'body C2C notification route must forward exactly once'
count_exactly 'MFQQRemoteOriginalFull(' 1 \
    'full C2C notification route must forward exactly once'

MF_ROUTE_CLASS_LINE=$(grep -nF \
    'Class routeClass = NSClassFromString(@"RemoteNotificationCommonUtil");' \
    "$MF_SOURCE" | head -n 1 | cut -d: -f1)
MF_INSTALL_ATTEMPT_LINE=$(grep -nF 'self.installAttempted = YES;' \
    "$MF_SOURCE" | head -n 1 | cut -d: -f1)
[ -n "$MF_ROUTE_CLASS_LINE" ] && [ -n "$MF_INSTALL_ATTEMPT_LINE" ] &&
    [ "$MF_ROUTE_CLASS_LINE" -lt "$MF_INSTALL_ATTEMPT_LINE" ] ||
    fail 'route class availability must be checked before consuming installAttempted'

for forbidden in objc_msgSend performSelector NSInvocation \
                 pushViewController presentViewController setViewControllers \
                 class_replaceMethod method_setImplementation \
                 MFABICapabilityResolve implementationOffset \
                 RemoteNotificationJumpManager \
                 jumpToGroupAIO 'uin=%@' 'target=%@' 'body=%@' \
                 'userInfo=%@' 'content=%@'; do
    if grep -Fq "$forbidden" "$MF_SOURCE"; then
        fail "remote notification route probe contains forbidden behavior: $forbidden"
    fi
done

grep -Fq '#import "MFQQRemoteNotificationRoute.h"' "$MF_RUNTIME" ||
    fail 'QQ runtime does not import the remote notification route probe'
grep -Fq 'MFQQRemoteNotificationRoute sharedProbe' "$MF_RUNTIME" ||
    fail 'QQ runtime does not install/forward the remote notification route probe'
grep -Fq 'scheduleQQRemoteNotificationRouteProbeInstallation' "$MF_RUNTIME" ||
    fail 'QQ runtime has no process-start route probe installation path'
runtime_count_exactly \
    '[self scheduleQQRemoteNotificationRouteProbeInstallation];' 1 \
    'QQ Runtime start must schedule the route probe exactly once'
grep -Fq 'MFQQRemoteNotificationRoute.m' "$MF_MAKEFILE" ||
    fail 'remote notification route probe is not compiled'

echo 'MFQQRemoteNotificationRoute source tests passed'
