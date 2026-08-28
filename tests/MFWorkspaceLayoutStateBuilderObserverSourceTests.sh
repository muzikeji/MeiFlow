#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_OBSERVER="$MF_PROJECT_DIR/SmallWindow/Scene/MFWorkspaceLayoutStateBuilderObserver.m"
MF_HEADER="$MF_PROJECT_DIR/SmallWindow/Scene/MFWorkspaceLayoutStateBuilderObserver.h"
MF_SERVICE="$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowService.m"
MF_LIFECYCLE="$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowService+Lifecycle.inc"
MF_PROVIDER="$MF_PROJECT_DIR/SmallWindow/Scene/MFIOS17SceneSessionProvider.m"
MF_MAKEFILE="$MF_PROJECT_DIR/Makefile"

fail() {
    echo "MFWorkspaceLayoutStateBuilderObserverSourceTests failed: $1" >&2
    exit 1
}

require() {
    grep -Fq -- "$2" "$1" || fail "$3"
}

reject() {
    if grep -Fq -- "$2" "$1"; then
        fail "$3"
    fi
}

require "$MF_MAKEFILE" \
    'SmallWindow/Scene/MFWorkspaceLayoutStateBuilderObserver.m' \
    "176 layout-state builder observer must be linked"
require "$MF_HEADER" 'returns the original layout state unchanged' \
    "176 responsibility must preserve the original return object"
require "$MF_SERVICE" 'MFWorkspaceLayoutStateBuilderObserver.h' \
    "SmallWindow service must import the independent 176 observer"
require "$MF_LIFECYCLE" \
    '[[MFWorkspaceLayoutStateBuilderObserver sharedObserver] start];' \
    "176 exact hook must start with the SpringBoard service"

for required in \
    'SBWorkspaceTransitionRequest' \
    'layoutStateForApplicationTransitionContext:' \
    '@24@0:8@16' \
    'MFLayoutStateBuilderMaximumObservations' \
    'MFLayoutStateBuilderMaximumInstallAttempts' \
    'layout-state-builder-hook-v176' \
    'layout-state-builder-call-v176' \
    'layout-state-builder-output-v176' \
    'layout-state-builder-mappings-v176' \
    'mainWorkspaceRequest=1' \
    'mainWorkspaceRequest ? atomic_fetch_add_explicit' \
    'argumentForwardedUnchanged=1' \
    'originalCallCount=1' \
    'returnForwardedUnchanged=1' \
    '@"argumentForwardedUnchanged": @YES' \
    '@"originalCallCount": @1' \
    '@"returnForwardedUnchanged": @YES' \
    '@"setterInvoked": @NO' \
    '@"workspaceCommitted": @NO' \
    '@"businessMutation": @NO'; do
    require "$MF_OBSERVER" "$required" \
        "176 must preserve the exact pass-through contract: $required"
done

hook_count=$(grep -Fc 'MSHookMessageEx(' "$MF_OBSERVER")
[ "$hook_count" -eq 1 ] || \
    fail "176 may install only the exact layoutState builder hook"

forward_count=$(grep -Fc 'MFLayoutStateBuilderOriginal(' "$MF_OBSERVER")
[ "$forward_count" -eq 1 ] || \
    fail "176 must call the original exactly once"

return_count=$(grep -Fc 'return returnedState;' "$MF_OBSERVER")
[ "$return_count" -eq 1 ] || \
    fail "176 must return the original result exactly once"

reject "$MF_OBSERVER" 'method_getImplementation' \
    "176 must not obtain another private IMP"
reject "$MF_OBSERVER" 'object_getIvar' \
    "176 must not read private ivar values"
reject "$MF_OBSERVER" 'object_setIvar' \
    "176 must not mutate private ivars"
reject "$MF_OBSERVER" 'NSInvocation' \
    "176 must not invoke additional builder candidates"
reject "$MF_OBSERVER" 'requestGeometryUpdateWithPreferences:' \
    "176 must not issue Scene geometry requests"
reject "$MF_OBSERVER" 'dispatch_sync' \
    "176 must not add a blocking cross-queue path"
reject "$MF_OBSERVER" 'object description]' \
    "176 must not serialize arbitrary private-object descriptions"
reject "$MF_PROVIDER" 'MFWorkspaceLayoutStateBuilderObserver' \
    "176 observer must not enter the Direct provider business path"

echo "MFWorkspaceLayoutStateBuilderObserverSourceTests passed"
