#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_OUTPUT=$(mktemp /private/tmp/mf-notification-identity-challenge.XXXXXX)
trap 'rm -f "$MF_OUTPUT"' EXIT HUP INT TERM

xcrun --sdk macosx clang -fobjc-arc -fblocks -Wall -Wextra -Werror \
    -framework Foundation \
    "$MF_PROJECT_DIR/QuickReply/Shared/MFNotificationIdentityChallenge.m" \
    "$MF_TEST_DIR/MFNotificationIdentityChallengeTests.m" \
    -o "$MF_OUTPUT"
"$MF_OUTPUT"
