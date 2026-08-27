#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_OBSERVER="$MF_PROJECT_DIR/SmallWindow/Scene/MFWorkspaceApplicationContextBuilderObserver.m"
MF_HEADER="$MF_PROJECT_DIR/SmallWindow/Scene/MFWorkspaceApplicationContextBuilderObserver.h"
MF_SERVICE="$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowService.m"
MF_LIFECYCLE="$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowService+Lifecycle.inc"
MF_PROVIDER="$MF_PROJECT_DIR/SmallWindow/Scene/MFIOS17SceneSessionProvider.m"
MF_MAKEFILE="$MF_PROJECT_DIR/Makefile"

fail() {
    echo "MFWorkspaceApplicationContextBuilderObserverSourceTests failed: $1" >&2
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
    'SmallWindow/Scene/MFWorkspaceApplicationContextBuilderObserver.m' \
    "175 builder observer must be linked"
require "$MF_HEADER" 'forwards the original block unchanged' \
    "175 observer responsibility must preserve the original call"
require "$MF_SERVICE" 'MFWorkspaceApplicationContextBuilderObserver.h' \
    "SmallWindow service must import the independent 175 observer"
require "$MF_LIFECYCLE" '[contextBuilderObserver start];' \
    "175 exact hook must start with the SpringBoard service"
require "$MF_LIFECYCLE" \
    'observeFrontDisplayForBundleIdentifier:' \
    "175 must sample the authoritative current layout after front-display"

for required in \
    'SBWorkspaceTransitionRequest' \
    'modifyApplicationContext:' \
    'v24@0:8@?16' \
    'MFWorkspaceBuilderMaximumHookObservations' \
    'MFWorkspaceBuilderMaximumFrontDisplaySnapshots' \
    'MFWorkspaceBuilderMaximumInstallAttempts' \
    'layout-builder-hook-v175' \
    'layout-builder-modify-v175' \
    'mainWorkspaceRequest=1' \
    'mainWorkspaceRequest ? atomic_fetch_add_explicit' \
    'layout-builder-requested-v175' \
    'layout-builder-mappings-v175' \
    'layout-builder-target-method-v175' \
    'layout-builder-target-property-v175' \
    'layout-builder-target-metadata-complete-v175' \
    'layout-authority-current-state-v175' \
    'layout-authority-current-mappings-v175' \
    'argumentsForwardedUnchanged=1' \
    'originalCallCount=1' \
    '@"argumentsForwardedUnchanged": @YES' \
    '@"originalCallCount": @1' \
    '@"setterInvoked": @NO' \
    '@"builderArgumentsMutated": @NO' \
    '@"workspaceCommitted": @NO' \
    '@"businessMutation": @NO'; do
    require "$MF_OBSERVER" "$required" \
        "175 must preserve the exact pass-through evidence contract: $required"
done

hook_count=$(grep -Fc 'MSHookMessageEx(' "$MF_OBSERVER")
[ "$hook_count" -eq 1 ] || \
    fail "175 may install only the one exact modifyApplicationContext hook"

forward_count=$(grep -Fc \
    'MFWorkspaceBuilderOriginalModifyApplicationContext(' "$MF_OBSERVER")
[ "$forward_count" -eq 1 ] || \
    fail "175 must call the original exactly once"

reject "$MF_OBSERVER" 'method_getImplementation' \
    "175 must not obtain another private IMP"
reject "$MF_OBSERVER" 'object_getIvar' \
    "175 must not read private ivar values"
reject "$MF_OBSERVER" 'object_setIvar' \
    "175 must not mutate private ivars"
reject "$MF_OBSERVER" 'NSInvocation' \
    "175 must not invoke targeted setter candidates"
reject "$MF_OBSERVER" 'requestGeometryUpdateWithPreferences:' \
    "175 must not issue Scene geometry requests"
reject "$MF_OBSERVER" 'dispatch_sync' \
    "175 must not add a blocking cross-queue path"
reject "$MF_OBSERVER" 'object description]' \
    "175 must not serialize arbitrary private-object descriptions"
reject "$MF_PROVIDER" 'MFWorkspaceApplicationContextBuilderObserver' \
    "175 observer must not enter the Direct provider business path"

echo "MFWorkspaceApplicationContextBuilderObserverSourceTests passed"
