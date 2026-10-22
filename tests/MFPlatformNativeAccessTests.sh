#!/bin/sh
set -eu
MF_NATIVE_PROJECT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_NATIVE_TMP=$(mktemp -d /private/tmp/mf-platform-native-access.XXXXXX)
trap 'rm -rf "$MF_NATIVE_TMP"' EXIT HUP INT TERM
cc -fobjc-arc -Wall -Wextra -Werror -framework Foundation \
    -I "$MF_NATIVE_PROJECT" \
    "$MF_NATIVE_PROJECT/QuickReply/App/MFPlatformNativeAccess.m" \
    "$MF_NATIVE_PROJECT/QuickReply/App/MFDouyinRuntimeCapability.m" \
    "$MF_NATIVE_PROJECT/QuickReply/Shared/MFABICapabilityResolver.m" \
    "$MF_NATIVE_PROJECT/tests/MFPlatformNativeAccessTests.m" \
    -o "$MF_NATIVE_TMP/test"
"$MF_NATIVE_TMP/test"
