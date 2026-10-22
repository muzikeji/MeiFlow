#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_TEST_BINARY=$(mktemp /private/tmp/mf-qq-notification-service-probe.XXXXXX)
trap 'rm -f "$MF_TEST_BINARY"' EXIT HUP INT TERM

xcrun --sdk macosx clang -fobjc-arc -fblocks -Wall -Wextra -Werror \
    -framework Foundation \
    "$MF_PROJECT_DIR/QuickReply/Shared/MFABIContractMetadata.m" \
    "$MF_PROJECT_DIR/QuickReply/Shared/MFNotificationIdentityMaterial.m" \
    "$MF_PROJECT_DIR/QuickReply/Shared/MFNotificationIdentityEnvelope.m" \
    "$MF_PROJECT_DIR/QuickReply/Extension/MFQQNotificationServiceProtobuf.m" \
    "$MF_PROJECT_DIR/QuickReply/Extension/MFQQNotificationServiceIdentity.m" "$MF_PROJECT_DIR/Runtime/MFPrivateABI.m" \
    "$MF_TEST_DIR/MFQQNotificationServiceIdentityTests.m" \
    -o "$MF_TEST_BINARY"

"$MF_TEST_BINARY"
