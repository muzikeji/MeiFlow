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
    'stage=scene-view-controller-key-abi-v147' \
    'stage=scene-view-controller-methods-v147' \
    'stage=scene-view-controller-dual-canvas-input-v147' \
    'stage=scene-view-controller-dual-canvas-result-v147' \
    'stage=scene-view-controller-dual-canvas-rejected-v147' \
    'stage=scene-view-controller-dual-canvas-exception-v147' \
    'SBDeviceApplicationSceneViewController' \
    '@"initWithSceneHandle:"' \
    '@"_sceneView"' \
    '@"setContentReferenceSize:withContentOrientation:andContainerOrientation:"' \
    'instanceCreated=1' \
    'candidateInvoked=1' \
    'system-scene-view-controller-dual-canvas-evidence-envelope' \
    '@"directNativeSceneViewHost": @YES' \
    '@"controllerOwnedNativeSceneViewHost": @YES' \
    '@"controllerOwnedDualCanvasEvidenceOnly": @YES' \
    '@"remoteSurfaceRevealAllowed": @NO' \
    '@"nativeSceneViewHandleIdentityVerified": @YES' \
    '@"sceneViewControllerHandleIdentityVerified": @YES' \
    '@"sceneViewControllerSceneViewIdentityVerified": @YES' \
    '@"fallbackToDefaultPresenterAllowed": @NO' \
    'The system Scene view controller did not produce an exact dual-canvas evidence host.' \
    'controllerRootMatchesContainerAspect' \
    'ownedContentGeometryExact' \
    'controllerRootUnattached' \
    '[hostView addSubview:(UIView *)controllerView]' \
    'usesDirectNativeSceneViewHost' \
    'close-after-direct-native-host-detach' \
    'close-after-scene-view-controller-invalidate' \
    'keepalive-after-direct-native-host-detach' \
    'keepalive-after-scene-view-controller-invalidate' \
    'invalidateSceneViewControllerIfNeeded:' \
    '@"@24@0:8@16"' \
    '@"v48@0:8{CGSize=dd}16q32q40"' \
    'crossOrientationPresentation' \
    'stage=presentation-manager-default-context-v150' \
    'stage=presentation-manager-route-v150' \
    'stage=presentation-manager-create-result-v150' \
    'managerCreatePresenterInvoked=1' \
    'controllerOwnedHostInvoked=0' \
    '@"hostRequesterNil": @NO' \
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
    'requiresWorkspaceWarmActivation' \
    '@"workspace-warm-activation"' \
    'owner-route-decision-v135' \
    'exact-background-scene-will-use-system-workspace-activation-before-handoff' \
    'workspaceActivationStartedWithExistingScene = YES' \
    'beginWorkspaceColdLaunchForBundleIdentifier:'; do
    require "$MF_OPEN" "$required" \
        "a unique exact background task must use system activation before Handoff: $required"
done
if grep -Fq 'MFExactExistingSceneSessionAdapter' "$MF_OPEN"; then
    fail "the device-rejected direct background presenter adapter must be removed"
fi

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

if sed -n '/static void MFSceneSessionLogTransitionSurfaceEvidenceV139(/,/static NSString \*MFSceneSessionSizeGetterValueV149(/p' \
        "$MF_PROVIDER" |
        grep -Eq 'objc_msgSend|NSSelectorFromString|performSelector|methodForSelector'; then
    fail "the 139 ABI probe must not invoke any candidate transition or Scene-view selector"
fi

if sed -n '/MFSceneSessionCreateControllerOwnedHostView(/,/static BOOL MFSceneSessionCreatePresenterHostView(/p' \
        "$MF_PROVIDER" |
        grep -Eq 'newSceneViewWithReferenceSize|_setSceneView:|setSceneView:'; then
    fail "the controller-owned path must not invoke the rejected standalone SceneView factory or setter"
fi

if sed -n '/static BOOL MFSceneSessionCreatePresenterHostView(/,/static BOOL MFSceneSessionBuildSceneInputs(/p' \
        "$MF_PROVIDER" |
        grep -Eq 'CGAffineTransformMakeRotation|setInterfaceOrientation:|requestGeometryUpdate'; then
    fail "the native cross-orientation manager must not rotate pixels or mutate App orientation"
fi

if grep -Eq 'scenePresenter[[:space:]]*=[[:space:]]*\(?.*nativeSceneView' "$MF_PROVIDER"; then
    fail "the direct native Scene view must not masquerade as a UIScenePresenter"
fi

if ! sed -n '/MFSceneSessionCreateControllerOwnedHostView(/,/static BOOL MFSceneSessionCreatePresenterHostView(/p' \
        "$MF_PROVIDER" |
        grep -Fq 'MFSceneSessionInvalidateSceneViewController('; then
    fail "every rejected controller-owned host must invalidate its exact controller"
fi

if grep -Fq 'system-scene-view-controller-owned-host' "$MF_PROVIDER"; then
    fail "the 146 single-canvas Controller host strategy must not remain active"
fi
if grep -Fq 'CGSizeEqualToSize(controllerBounds.size, referenceSize)' \
        "$MF_PROVIDER"; then
    fail "the container root canvas must not be forced to equal the cross-orientation content canvas"
fi

echo "MFExactSceneGeometryHandoffSourceTests passed"
