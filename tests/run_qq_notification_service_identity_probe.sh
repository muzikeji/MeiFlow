#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_TEST_BINARY=$(mktemp /private/tmp/mf-qq-notification-service-probe.XXXXXX)
trap 'rm -f "$MF_TEST_BINARY"' EXIT HUP INT TERM

xcrun --sdk macosx clang -fobjc-arc -fblocks -Wall -Wextra -Werror \
    -framework Foundation \
    "$MF_PROJECT_DIR/QuickReply/MFABIContractMetadata.m" \
    "$MF_PROJECT_DIR/QuickReply/MFQQNotificationIdentityMaterial.m" \
    "$MF_PROJECT_DIR/QuickReply/MFQQNotificationIdentityEnvelope.m" \
    "$MF_PROJECT_DIR/QuickReply/MFQQNotificationServiceProtobufProbe.m" \
    "$MF_PROJECT_DIR/QuickReply/MFQQNotificationServiceIdentityProbe.m" \
    "$MF_TEST_DIR/MFQQNotificationServiceIdentityProbeTests.m" \
    -o "$MF_TEST_BINARY"

"$MF_TEST_BINARY"
