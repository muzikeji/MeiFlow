#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_PROBE="$MF_PROJECT_DIR/SmallWindow/Scene/MFSceneLaunchLayoutContextProbe.m"
MF_HEADER="$MF_PROJECT_DIR/SmallWindow/Scene/MFSceneLaunchLayoutContextProbe.h"
MF_PROVIDER="$MF_PROJECT_DIR/SmallWindow/Scene/MFIOS17SceneSessionProvider.m"
MF_SERVICE="$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowService.m"
MF_LIFECYCLE="$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowService+Lifecycle.inc"
MF_MAKEFILE="$MF_PROJECT_DIR/Makefile"

fail() {
    echo "MFSceneLaunchLayoutContextProbeSourceTests failed: $1" >&2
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
    'SmallWindow/Scene/MFSceneLaunchLayoutContextProbe.m' \
    "174 layout-context probe must be linked"
require "$MF_HEADER" \
    'never constructs, mutates, or commits a Workspace/layout transaction' \
    "174 responsibility must remain evidence-only"
reject "$MF_SERVICE" 'MFSceneLaunchLayoutContextProbe.h' \
    "174 evidence source must remain archived outside the active service"
reject "$MF_LIFECYCLE" \
    '[[MFSceneLaunchLayoutContextProbe sharedProbe] start];' \
    "174 metadata inventory must not start in package 180"
require "$MF_PROVIDER" 'stage:@"cold-generic-request"' \
    "174 must observe the real cold Direct provider context"
require "$MF_PROVIDER" 'stage:@"hot-generic-request"' \
    "174 must observe the real hot Direct provider context"

for required in \
    'MFSystemMainTransitionPrepareDidObserveNotification' \
    'class_copyMethodList' \
    'class_copyIvarList' \
    'class_copyPropertyList' \
    'MFSceneLaunchLayoutMaximumMethodsPerSide' \
    'MFSceneLaunchLayoutMaximumMetadataFieldsPerClass' \
    'MFSceneLaunchLayoutMaximumCollectionItems' \
    'MFSceneLaunchLayoutMaximumProviderSnapshots' \
    'layout-builder-admitted-v174' \
    'layout-builder-inventory-plan-v174' \
    'layout-builder-method-v174' \
    'layout-builder-ivar-v174' \
    'layout-builder-property-v174' \
    'layout-builder-class-v174' \
    'layout-builder-inventory-complete-v174' \
    'layout-provider-context-v174' \
    'layout-provider-state-v174' \
    'layout-provider-elements-v174' \
    'layout-provider-orientation-map-v174' \
    'layout-provider-attributes-v174' \
    'layout-provider-entity-v174' \
    '@"setterInvoked": @NO' \
    '@"builderInvoked": @NO' \
    '@"workspaceCommitted": @NO' \
    '@"businessMutation": @NO'; do
    require "$MF_PROBE" "$required" \
        "174 must preserve its bounded metadata/getter contract: $required"
done

reject "$MF_PROBE" 'MSHookMessageEx' \
    "174 must not add another private hook"
reject "$MF_PROBE" 'method_getImplementation' \
    "174 method inventory must not obtain callable IMPs"
reject "$MF_PROBE" 'object_getIvar' \
    "174 must not read private ivar values"
reject "$MF_PROBE" 'object_setIvar' \
    "174 must not mutate private ivars"
reject "$MF_PROBE" 'NSInvocation' \
    "174 must not dynamically invoke candidate builders"
reject "$MF_PROBE" 'NSSelectorFromString(@"setInterfaceOrientation:")' \
    "174 must not call the observed orientation setter"
reject "$MF_PROBE" 'NSSelectorFromString(@"setLayoutState:")' \
    "174 must not call an unverified layout-state setter"
reject "$MF_PROBE" 'NSSelectorFromString(@"executeTransitionRequest:")' \
    "174 must not execute a Workspace transition"
reject "$MF_PROBE" 'createRequestWithOptions:displayConfiguration:' \
    "174 probe itself must not construct a Workspace request"
reject "$MF_PROBE" 'requestGeometryUpdateWithPreferences:' \
    "174 must not issue public Scene geometry requests"
reject "$MF_PROBE" 'dispatch_sync' \
    "174 must not add a blocking cross-queue path"
reject "$MF_PROBE" 'object description]' \
    "174 must not serialize arbitrary private-object descriptions"

echo "MFSceneLaunchLayoutContextProbeSourceTests passed"
