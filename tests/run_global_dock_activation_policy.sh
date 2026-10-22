#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_OUTPUT=$(mktemp /private/tmp/mf-global-dock-activation-policy.XXXXXX)
trap 'rm -f "$MF_OUTPUT"' EXIT HUP INT TERM

clang -std=c11 -Wall -Wextra -Werror \
    "$MF_PROJECT_DIR/QuickReply/App/MFGlobalDockActivationPolicy.c" \
    "$MF_TEST_DIR/MFGlobalDockActivationPolicyTests.c" \
    -o "$MF_OUTPUT"
"$MF_OUTPUT"
