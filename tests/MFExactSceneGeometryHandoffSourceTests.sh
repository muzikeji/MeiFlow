#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_PROVIDER="$MF_PROJECT_DIR/SmallWindow/MFSceneSessionProviderIOS17.m"
MF_ENVIRONMENT="$MF_PROJECT_DIR/SmallWindow/MFSmallWindowEnvironment.m"
MF_OPEN="$MF_PROJECT_DIR/SmallWindow/MFSmallWindowService+OwnerResolution-02-Open.inc"
MF_FAILURE="$MF_PROJECT_DIR/SmallWindow/MFSmallWindowService+OwnerResolution-01-Failure.inc"
MF_REPORTING="$MF_PROJECT_DIR/SmallWindow/MFSmallWindowService+Reporting.inc"

fail() {
    echo "MFExactSceneGeometryHandoffSourceTests failed: $1" >&2
    exit 1
}

require() {
    grep -Fq -- "$2" "$1" || fail "$3"
}

for required in \
    'MFSceneSessionSettingsGeometrySnapshot' \
    '@"parameterGeometry"' \
    '@"parameterFrameMatch"' \
    '@"displayConfigurationMutationVerified": @YES' \
    '@"parameterDisplayMutationVerified"' \
    '@"parameterDisplayGetterMatch"' \
    'parameterDisplayMutationVerified && exactIdentity' \
    '@"usesSceneMutableSettings": @NO' \
    '@"usesFBUpdateSceneTransaction": @YES' \
    '@"exactIdentity"' \
    '@"createsSecondScene": @NO' \
    '@"clientSurfaceRotationApplied": @NO' \
    'exact-owner-transaction-input-v135' \
    'exact-owner-transaction-completion-v135' \
    'exact-owner-lifecycle-ready-v135' \
    'exact-presenter-preflight-rejected-v135' \
    'exact-presenter-host-staged-v135' \
    'exact-presenter-scene-geometry-rejected-v135' \
    'exact-presenter-stale-host-staged-v135' \
    'stage=geometry-authority-frames-v137' \
    'stage=geometry-authority-orientation-v137' \
    'stage=geometry-authority-abi-v137' \
    'stage=transition-actions-v139' \
    'stage=transition-layout-v139' \
    'stage=native-surface-candidate-abi-v139' \
    'newSceneViewWithReferenceSize:contentOrientation:containerOrientation:hostRequester:' \
    '_updateClientSettingsToInterfaceOrientation:withAnimationDuration:' \
    'candidateInvoked=0' \
    'stage=native-cross-orientation-manager-input-v140' \
    'stage=native-cross-orientation-manager-result-v140' \
    'stage=native-scene-view-object-v141' \
    'stage=native-scene-view-lifecycle-abi-v141' \
    'businessMutation=hidden-native-view-factory-only' \
    'candidateAttached=0' \
    'candidateRevealed=0' \
    'stage=native-scene-view-direct-host-admission-v142' \
    'stage=native-scene-view-content-v144' \
    'contentMutationInvoked=0' \
    'stage=scene-view-controller-key-abi-v145' \
    'stage=scene-view-controller-methods-v145' \
    'SBDeviceApplicationSceneViewController' \
    'instanceCreated=0' \
    'system-handle-native-scene-view-direct-host' \
    '@"directNativeSceneViewHost": @YES' \
    '@"nativeSceneViewHandleIdentityVerified": @YES' \
    '@"fallbackToDefaultPresenterAllowed": @NO' \
    'The native cross-orientation Scene view did not satisfy the direct-host identity and geometry contract.' \
    'usesDirectNativeSceneViewHost' \
    'close-after-direct-native-host-detach' \
    'keepalive-after-direct-native-host-detach' \
    '@"@56@0:8{CGSize=dd}16q32q40@48"' \
    'useNativeCrossOrientationManager' \
    'system-handle-native-cross-orientation-manager' \
    '@"hostRequesterNil": @YES' \
    '@"createsSecondScene": @NO' \
    '@"clientSurfaceRotationApplied": @NO' \
    '@"serverSettingsGeometry"' \
    '@"clientSettingsGeometry"' \
    '@"parameterSettingsGeometry"' \
    'requiresOpeningPresenterRefresh' \
    '@"finalHostGateDelegatedToSurfaceReadiness": @YES' \
    '@"matchesVerified129OwnerTransactionTiming": @YES' \
    'self.exactHotReuseGeometryRequired' \
    'MFSceneSessionGeometrySnapshotMatchesFrame' \
    'CGSizeEqualToSize(hostSize, self.exactHotReuseTargetFrame.size)'; do
    require "$MF_PROVIDER" "$required" \
        "exact Scene handoff must commit and verify target-native geometry: $required"
done

for required in \
    'exactExistingBackgroundTask' \
    '@"existing-background-exact"' \
    'owner-route-decision-v135' \
    'unique-system-background-scene-will-use-exact-owner-resume-without-workspace-reactivation' \
    'if (exactRetainedBackgroundTask || exactExistingBackgroundTask)' \
    'exactSceneOnly:YES'; do
    require "$MF_OPEN" "$required" \
        "a unique exact background task must bypass Workspace reactivation: $required"
done

if grep -Fq 'MFSceneSessionRequestExactTargetGeometry' "$MF_PROVIDER" ||
   grep -Fq 'exact-background-geometry-request-v132' "$MF_PROVIDER"; then
    fail "the device-rejected background scene.mutableSettings route must be removed"
fi

require "$MF_OPEN" 'activeRequestStartedFromTargetFullscreen' \
    "open failure rollback must use the request's actual starting owner"
if grep -Fq 'restoreFullscreen:exactSceneOnly' "$MF_OPEN"; then
    fail "exact identity must not imply that failure should restore fullscreen"
fi
require "$MF_FAILURE" 'floating-open-rollback-policy-v135' \
    "rollback evidence must distinguish exact identity from fullscreen origin"

for required in \
    'stage=opening-refresh-trigger-v120' \
    'refreshOpeningNativeOrientationSurfaceWithCompletion:' \
    'stage=opening-refresh-completion-v120' \
    'hostAspectMatches' \
    'clientWindowGeometryReady' \
    'activeRequestStartedFromTargetFullscreen'; do
    require "$MF_REPORTING" "$required" \
        "stale initial hosts must remain hidden until bounded same-Scene refresh: $required"
done
if grep -Fq 'restoreFullscreen:' "$MF_REPORTING" &&
   grep -Fq 'self.context.activeOpenUsesExactExistingScene]' "$MF_REPORTING"; then
    fail "surface/refresh failure must not restore fullscreen solely for exact identity"
fi

require "$MF_ENVIRONMENT" 'MFEnvironmentReadRect' \
    "shared lifecycle evidence must safely read the server Scene frame"
require "$MF_ENVIRONMENT" '@"sceneFrameReadable"' \
    "shared lifecycle evidence must report frame readability"
require "$MF_ENVIRONMENT" '@"sceneFrame"' \
    "shared lifecycle evidence must report the scalar Scene frame"

if grep -Fq 'CGAffineTransformMakeRotation' "$MF_PROVIDER"; then
    fail "the Scene provider must not rotate a stale presentation surface"
fi

if sed -n '/static void MFSceneSessionLogTransitionSurfaceEvidenceV139(/,/static BOOL MFSceneSessionGeometrySnapshotMatchesFrame(/p' \
        "$MF_PROVIDER" |
        grep -Eq 'objc_msgSend|NSSelectorFromString|performSelector|methodForSelector'; then
    fail "the 139 ABI probe must not invoke any candidate transition or Scene-view selector"
fi

if ! sed -n '/static BOOL MFSceneSessionCreatePresenterHostView(/,/static BOOL MFSceneSessionBuildSceneInputs(/p' \
        "$MF_PROVIDER" |
        grep -Fq 'createNativeSceneView('; then
    fail "the cross-orientation path must call only the verified exact handle Scene-view ABI"
fi

if sed -n '/static BOOL MFSceneSessionCreatePresenterHostView(/,/static BOOL MFSceneSessionBuildSceneInputs(/p' \
        "$MF_PROVIDER" |
        grep -Eq 'CGAffineTransformMakeRotation|setInterfaceOrientation:|requestGeometryUpdate'; then
    fail "the native cross-orientation manager must not rotate pixels or mutate App orientation"
fi

if grep -Eq 'scenePresenter[[:space:]]*=[[:space:]]*\(?.*nativeSceneView' "$MF_PROVIDER"; then
    fail "the direct native Scene view must not masquerade as a UIScenePresenter"
fi

if sed -n '/static void MFSceneSessionLogSceneViewControllerABIV145(/,/static BOOL MFSceneSessionGeometrySnapshotMatchesFrame(/p' \
        "$MF_PROVIDER" |
        grep -Eq 'alloc|new\]|objc_msgSend|performSelector|methodForSelector'; then
    fail "the 145 controller ABI probe must not instantiate or invoke candidates"
fi

echo "MFExactSceneGeometryHandoffSourceTests passed"
