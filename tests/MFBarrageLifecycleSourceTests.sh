#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_HEADER="$MF_PROJECT_DIR/Barrage/MFBarrageController.h"
MF_CONTROLLER="$MF_PROJECT_DIR/Barrage/MFBarrageController.m"
MF_CLIENT="$MF_PROJECT_DIR/Barrage/MFForegroundBarrageClient.m"

fail() {
    echo "MFBarrage lifecycle source test failed: $1" >&2
    exit 1
}

contains() {
    grep -Fq -- "$2" "$1" || fail "$3"
}

contains "$MF_HEADER" '- (void)cancelAndClear;' \
    "controller must expose an explicit lifecycle cleanup operation"
contains "$MF_CONTROLLER" '- (void)cancelAndClear {' \
    "controller must implement lifecycle cleanup"
contains "$MF_CONTROLLER" '[self.queuedEvents removeAllObjects];' \
    "resign cleanup must clear queued events"
contains "$MF_CONTROLLER" '[self.activeBarrageItems removeAllObjects];' \
    "resign cleanup must clear active animations"
contains "$MF_CONTROLLER" 'self.animationGeneration += 1;' \
    "late animation completions must be invalidated by generation"
contains "$MF_CLIENT" '[[MFBarrageController sharedController] cancelAndClear];' \
    "foreground resign must invoke controller cleanup"

echo "MFBarrage lifecycle source tests passed"
