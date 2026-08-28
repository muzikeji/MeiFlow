#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_OBSERVER="$MF_PROJECT_DIR/SmallWindow/Scene/MFWorkspaceAppActivationTransactionObserver.m"
MF_HEADER="$MF_PROJECT_DIR/SmallWindow/Scene/MFWorkspaceAppActivationTransactionObserver.h"
MF_SERVICE="$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowService.m"
MF_LIFECYCLE="$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowService+Lifecycle.inc"
MF_PROVIDER="$MF_PROJECT_DIR/SmallWindow/Scene/MFIOS17SceneSessionProvider.m"
MF_MAKEFILE="$MF_PROJECT_DIR/Makefile"

fail() {
    echo "MFWorkspaceAppActivationTransactionObserverSourceTests failed: $1" >&2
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
    'SmallWindow/Scene/MFWorkspaceAppActivationTransactionObserver.m' \
    "178 App activation transaction observer must be linked"
require "$MF_HEADER" \
    'execute/select/set-current boundaries' \
    "178 responsibility must name the three adjacent boundaries"
require "$MF_HEADER" \
    'returns the original result unchanged' \
    "178 responsibility must preserve every original result"
require "$MF_SERVICE" \
    'MFWorkspaceAppActivationTransactionObserver.h' \
    "SmallWindow service must import the independent 178 observer"
require "$MF_LIFECYCLE" \
    '[[MFWorkspaceAppActivationTransactionObserver sharedObserver] start];' \
    "178 exact hooks must start with the SpringBoard service"

for required in \
    'SBMainWorkspace' \
    '_executeApplicationTransitionRequest:' \
    '_selectTransactionForAppActivationRequest:' \
    '_setCurrentTransactionForRequest:fallbackProvider:' \
    'B24@0:8@16' \
    '@24@0:8@16' \
    'B32@0:8@16@?24' \
    'MFActivationMaximumObservations' \
    'MFActivationMaximumInstallAttempts' \
    'MFActivationMaximumBundleItems' \
    'executeContract && selectContract &&' \
    'workspace-app-activation-transaction-hook-v178' \
    'workspace-app-activation-execute-enter-v178' \
    'workspace-app-activation-execute-return-v178' \
    'workspace-app-activation-select-enter-v178' \
    'workspace-app-activation-select-return-v178' \
    'workspace-app-activation-set-current-enter-v178' \
    'workspace-app-activation-set-current-return-v178' \
    'mainWorkspaceRequest=1' \
    'requestForwardedUnchanged=1' \
    'fallbackProviderForwardedUnchanged=1' \
    'fallbackProviderInvokedByObserver=0' \
    'originalCallCount=1' \
    'transactionForwardedUnchanged=1' \
    'returnValueForwardedUnchanged=1' \
    '@"requestForwardedUnchanged": @YES' \
    '@"fallbackProviderForwardedUnchanged": @YES' \
    '@"fallbackProviderInvokedByObserver": @NO' \
    '@"originalCallCount": @1' \
    '@"returnValuesForwardedUnchanged": @YES' \
    '@"setterInvoked": @NO' \
    '@"workspaceCommitted": @NO' \
    '@"businessMutation": @NO'; do
    require "$MF_OBSERVER" "$required" \
        "178 must preserve the exact pass-through contract: $required"
done

hook_count=$(grep -Fc 'MSHookMessageEx(' "$MF_OBSERVER")
[ "$hook_count" -eq 3 ] || \
    fail "178 must install exactly the execute/select/set-current hooks"

execute_forward_count=$(grep -Fc \
    'BOOL result = MFActivationExecuteOriginal(' "$MF_OBSERVER")
[ "$execute_forward_count" -eq 1 ] || \
    fail "178 execute boundary must call its original exactly once"

select_forward_count=$(grep -Fc \
    'id transaction = MFActivationSelectOriginal(' "$MF_OBSERVER")
[ "$select_forward_count" -eq 1 ] || \
    fail "178 select boundary must call its original exactly once"

set_current_forward_count=$(grep -Fc \
    'BOOL result = MFActivationSetCurrentOriginal(' "$MF_OBSERVER")
[ "$set_current_forward_count" -eq 1 ] || \
    fail "178 set-current boundary must call its original exactly once"

transaction_return_count=$(grep -Fc 'return transaction;' "$MF_OBSERVER")
[ "$transaction_return_count" -eq 1 ] || \
    fail "178 select boundary must return the original transaction once"

result_return_count=$(grep -Fc 'return result;' "$MF_OBSERVER")
[ "$result_return_count" -eq 2 ] || \
    fail "178 BOOL boundaries must return their original results"

reject "$MF_OBSERVER" 'method_getImplementation' \
    "178 must not obtain another private IMP"
reject "$MF_OBSERVER" 'object_getIvar' \
    "178 must not read private ivar values"
reject "$MF_OBSERVER" 'object_setIvar' \
    "178 must not mutate private ivars"
reject "$MF_OBSERVER" 'NSInvocation' \
    "178 must not invoke additional transaction candidates"
reject "$MF_OBSERVER" 'performSelector:' \
    "178 must not invoke an untyped private selector"
reject "$MF_OBSERVER" 'requestGeometryUpdateWithPreferences:' \
    "178 must not issue Scene geometry requests"
reject "$MF_OBSERVER" 'dispatch_sync' \
    "178 must not add a blocking cross-queue path"
reject "$MF_OBSERVER" 'object description]' \
    "178 must not serialize arbitrary private-object descriptions"
reject "$MF_PROVIDER" 'MFWorkspaceAppActivationTransactionObserver' \
    "178 observer must not enter the Direct provider business path"

echo "MFWorkspaceAppActivationTransactionObserverSourceTests passed"
