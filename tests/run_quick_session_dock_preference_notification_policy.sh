#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_OUTPUT=$(mktemp /private/tmp/mf-dock-preference-notification.XXXXXX)
trap 'rm -f "$MF_OUTPUT"' EXIT HUP INT TERM

cc -std=c11 -Wall -Wextra -Werror \
    -I"$MF_PROJECT_DIR" \
    "$MF_PROJECT_DIR/QuickReply/SpringBoard/MFQuickSessionDockPreferenceNotificationPolicy.c" \
    "$MF_TEST_DIR/MFQuickSessionDockPreferenceNotificationPolicyTests.c" \
    -o "$MF_OUTPUT"
"$MF_OUTPUT"
