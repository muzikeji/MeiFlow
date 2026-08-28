#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_OBSERVER="$MF_PROJECT_DIR/SmallWindow/Scene/MFWorkspaceApplicationLaunchPreparationObserver.m"
MF_HEADER="$MF_PROJECT_DIR/SmallWindow/Scene/MFWorkspaceApplicationLaunchPreparationObserver.h"
MF_SERVICE="$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowService.m"
MF_LIFECYCLE="$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowService+Lifecycle.inc"
MF_PROVIDER="$MF_PROJECT_DIR/SmallWindow/Scene/MFIOS17SceneSessionProvider.m"
MF_MAKEFILE="$MF_PROJECT_DIR/Makefile"

fail() {
    echo "MFWorkspaceApplicationLaunchPreparationObserverSourceTests failed: $1" >&2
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
    'SmallWindow/Scene/MFWorkspaceApplicationLaunchPreparationObserver.m' \
    "179 launch-preparation observer must be linked"
require "$MF_HEADER" \
    'Scene-handle resolution and the generic' \
    "179 responsibility must name the upstream preparation boundary"
require "$MF_HEADER" \
    'original result unchanged' \
    "179 responsibility must preserve every original result"
require "$MF_SERVICE" \
    'MFWorkspaceApplicationLaunchPreparationObserver.h' \
    "SmallWindow service must import the independent 179 observer"
require "$MF_LIFECYCLE" \
    '[[MFWorkspaceApplicationLaunchPreparationObserver sharedObserver] start];' \
    "179 exact hooks must start with the SpringBoard service"
require "$MF_LIFECYCLE" \
    '[[MFWorkspaceAppActivationTransactionObserver sharedObserver] start];' \
    "178 downstream observer must remain the 179 correlation anchor"

for required in \
    'SBMainDisplaySceneManager' \
    'SBMainWorkspace' \
    'fetchOrCreateApplicationSceneHandleForRequest:' \
    '_executeTransitionRequest:options:validator:' \
    '_preflightTransitionRequest:forExecution:' \
    '@24@0:8@16' \
    'B40@0:8@16Q24@?32' \
    'B28@0:8@16B24' \
    'MFLaunchPreparationMaximumObservations' \
    'MFLaunchPreparationMaximumInstallAttempts' \
    'MFLaunchPreparationMaximumBundleItems' \
    'handleContract && executeContract &&' \
    'workspace-launch-preparation-hook-v179' \
    'workspace-launch-handle-enter-v179' \
    'workspace-launch-handle-return-v179' \
    'workspace-launch-generic-execute-enter-v179' \
    'workspace-launch-generic-execute-return-v179' \
    'workspace-launch-preflight-enter-v179' \
    'workspace-launch-preflight-return-v179' \
    'currentLayoutState' \
    'fromApplicationSceneEntities' \
    'toApplicationSceneEntities' \
    'mainWorkspaceRequest=1' \
    'requestForwardedUnchanged=1' \
    'optionsForwardedUnchanged=1' \
    'validatorForwardedUnchanged=1' \
    'validatorInvokedByObserver=0' \
    'forExecutionForwardedUnchanged=1' \
    'originalCallCount=1' \
    'sceneHandleForwardedUnchanged=1' \
    'returnValueForwardedUnchanged=1' \
    '@"requestForwardedUnchanged": @YES' \
    '@"optionsForwardedUnchanged": @YES' \
    '@"validatorForwardedUnchanged": @YES' \
    '@"validatorInvokedByObserver": @NO' \
    '@"forExecutionForwardedUnchanged": @YES' \
    '@"originalCallCount": @1' \
    '@"returnValuesForwardedUnchanged": @YES' \
    '@"setterInvoked": @NO' \
    '@"workspaceCommitted": @NO' \
    '@"businessMutation": @NO'; do
    require "$MF_OBSERVER" "$required" \
        "179 must preserve the exact pass-through contract: $required"
done

hook_count=$(grep -Fc 'MSHookMessageEx(' "$MF_OBSERVER")
[ "$hook_count" -eq 3 ] || \
    fail "179 must install exactly the handle/execute/preflight hooks"

handle_forward_count=$(grep -Fc \
    'id sceneHandle = MFLaunchPreparationHandleOriginal(' "$MF_OBSERVER")
[ "$handle_forward_count" -eq 1 ] || \
    fail "179 handle boundary must call its original exactly once"

execute_forward_count=$(grep -Fc \
    'BOOL result = MFLaunchPreparationExecuteOriginal(' "$MF_OBSERVER")
[ "$execute_forward_count" -eq 1 ] || \
    fail "179 generic execute boundary must call its original exactly once"

preflight_forward_count=$(grep -Fc \
    'BOOL result = MFLaunchPreparationPreflightOriginal(' "$MF_OBSERVER")
[ "$preflight_forward_count" -eq 1 ] || \
    fail "179 preflight boundary must call its original exactly once"

handle_return_count=$(grep -Fc 'return sceneHandle;' "$MF_OBSERVER")
[ "$handle_return_count" -eq 1 ] || \
    fail "179 handle boundary must return the original handle once"

result_return_count=$(grep -Fc 'return result;' "$MF_OBSERVER")
[ "$result_return_count" -eq 2 ] || \
    fail "179 BOOL boundaries must return their original results"

reject "$MF_OBSERVER" 'method_getImplementation' \
    "179 must not obtain another private IMP"
reject "$MF_OBSERVER" 'object_getIvar' \
    "179 must not read private ivar values"
reject "$MF_OBSERVER" 'object_setIvar' \
    "179 must not mutate private ivars"
reject "$MF_OBSERVER" 'NSInvocation' \
    "179 must not invoke additional preparation candidates"
reject "$MF_OBSERVER" 'performSelector:' \
    "179 must not invoke an untyped private selector"
reject "$MF_OBSERVER" 'requestGeometryUpdateWithPreferences:' \
    "179 must not issue Scene geometry requests"
reject "$MF_OBSERVER" 'dispatch_sync' \
    "179 must not add a blocking cross-queue path"
reject "$MF_OBSERVER" 'object description]' \
    "179 must not serialize arbitrary private-object descriptions"
reject "$MF_PROVIDER" 'MFWorkspaceApplicationLaunchPreparationObserver' \
    "179 observer must not enter the Direct provider business path"

echo "MFWorkspaceApplicationLaunchPreparationObserverSourceTests passed"
