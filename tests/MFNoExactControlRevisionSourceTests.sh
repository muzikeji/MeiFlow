#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)

matches=$(rg -n "Version: [0-9]+\\.[0-9]+\\.[0-9]+-[0-9]+" "$MF_TEST_DIR" \
    --glob '*.sh' --glob '!MFNoExactControlRevisionSourceTests.sh' || true)
if [ -n "$matches" ]; then
    echo 'MFNoExactControlRevisionSourceTests failed: source/architecture tests still pin exact package revisions' >&2
    printf '%s\n' "$matches" >&2
    exit 1
fi

echo 'MFNoExactControlRevisionSourceTests passed'
