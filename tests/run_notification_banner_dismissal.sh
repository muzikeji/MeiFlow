#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_TEST_BINARY=$(mktemp /private/tmp/mf-notification-banner-dismissal.XXXXXX)
trap 'rm -f "$MF_TEST_BINARY"' EXIT HUP INT TERM

xcrun --sdk macosx clang -fobjc-arc -fblocks -Wall -Wextra -Werror \
    -framework Foundation -framework QuartzCore \
    "$MF_PROJECT_DIR/SmallWindow/Interaction/MFNotificationBannerDismissal.m" \
    "$MF_TEST_DIR/MFNotificationBannerDismissalTests.m" \
    -o "$MF_TEST_BINARY"

"$MF_TEST_BINARY"
