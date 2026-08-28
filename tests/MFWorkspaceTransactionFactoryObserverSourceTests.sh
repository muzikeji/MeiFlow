#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_OBSERVER="$MF_PROJECT_DIR/SmallWindow/Scene/MFWorkspaceTransactionFactoryObserver.m"
MF_HEADER="$MF_PROJECT_DIR/SmallWindow/Scene/MFWorkspaceTransactionFactoryObserver.h"
MF_SERVICE="$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowService.m"
MF_LIFECYCLE="$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowService+Lifecycle.inc"
MF_PROVIDER="$MF_PROJECT_DIR/SmallWindow/Scene/MFIOS17SceneSessionProvider.m"
MF_MAKEFILE="$MF_PROJECT_DIR/Makefile"

fail() {
    echo "MFWorkspaceTransactionFactoryObserverSourceTests failed: $1" >&2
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
    'SmallWindow/Scene/MFWorkspaceTransactionFactoryObserver.m' \
    "177 transaction factory observer must be linked"
require "$MF_HEADER" 'returns the original transaction unchanged' \
    "177 responsibility must preserve the original transaction"
require "$MF_SERVICE" 'MFWorkspaceTransactionFactoryObserver.h' \
    "SmallWindow service must import the independent 177 observer"
require "$MF_LIFECYCLE" \
    '[[MFWorkspaceTransactionFactoryObserver sharedObserver] start];' \
    "177 exact hook must start with the SpringBoard service"

for required in \
    'SBMainWorkspace' \
    '_transactionForTransitionRequest:' \
    '@24@0:8@16' \
    'MFTransactionFactoryMaximumObservations' \
    'MFTransactionFactoryMaximumInstallAttempts' \
    'workspace-transaction-factory-hook-v177' \
    'workspace-transaction-factory-call-v177' \
    'workspace-transaction-factory-output-v177' \
    'workspace-transaction-factory-mappings-v177' \
    'mainWorkspaceRequest=1' \
    'mainWorkspaceRequest ? atomic_fetch_add_explicit' \
    'requestForwardedUnchanged=1' \
    'originalCallCount=1' \
    'transactionForwardedUnchanged=1' \
    '@"requestForwardedUnchanged": @YES' \
    '@"originalCallCount": @1' \
    '@"transactionForwardedUnchanged": @YES' \
    '@"setterInvoked": @NO' \
    '@"workspaceCommitted": @NO' \
    '@"businessMutation": @NO'; do
    require "$MF_OBSERVER" "$required" \
        "177 must preserve the exact pass-through contract: $required"
done

hook_count=$(grep -Fc 'MSHookMessageEx(' "$MF_OBSERVER")
[ "$hook_count" -eq 1 ] || \
    fail "177 may install only the exact transaction factory hook"

forward_count=$(grep -Fc 'MFTransactionFactoryOriginal(' "$MF_OBSERVER")
[ "$forward_count" -eq 1 ] || \
    fail "177 must call the original exactly once"

return_count=$(grep -Fc 'return transaction;' "$MF_OBSERVER")
[ "$return_count" -eq 1 ] || \
    fail "177 must return the original transaction exactly once"

reject "$MF_OBSERVER" 'method_getImplementation' \
    "177 must not obtain another private IMP"
reject "$MF_OBSERVER" 'object_getIvar' \
    "177 must not read private ivar values"
reject "$MF_OBSERVER" 'object_setIvar' \
    "177 must not mutate private ivars"
reject "$MF_OBSERVER" 'NSInvocation' \
    "177 must not invoke additional transaction candidates"
reject "$MF_OBSERVER" '_executeApplicationTransitionRequest:' \
    "177 must not execute an application transition"
reject "$MF_OBSERVER" 'requestGeometryUpdateWithPreferences:' \
    "177 must not issue Scene geometry requests"
reject "$MF_OBSERVER" 'dispatch_sync' \
    "177 must not add a blocking cross-queue path"
reject "$MF_OBSERVER" 'object description]' \
    "177 must not serialize arbitrary private-object descriptions"
reject "$MF_PROVIDER" 'MFWorkspaceTransactionFactoryObserver' \
    "177 observer must not enter the Direct provider business path"

echo "MFWorkspaceTransactionFactoryObserverSourceTests passed"
