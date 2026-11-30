#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_TWEAK="$MF_PROJECT_DIR/Tweak.xm"
MF_MAKEFILE="$MF_PROJECT_DIR/Makefile"
MF_PROVIDER="$MF_PROJECT_DIR/SmallWindow/Scene/MFIOS17SceneSessionProvider.m"
MF_COORDINATOR="$MF_PROJECT_DIR/SmallWindow/Core/MFSmallWindowCoordinator.m"
MF_INSTALLED_POLICY="$MF_PROJECT_DIR/SmallWindow/Geometry/MFSmallWindowInstalledOrientationPolicy.m"
MF_NATIVE_GEOMETRY="$MF_PROJECT_DIR/SmallWindow/Geometry/MFSmallWindowNativeLandscapeGeometry.c"
MF_PRESENTATION_GEOMETRY="$MF_PROJECT_DIR/SmallWindow/Geometry/MFSmallWindowPresentationGeometry.c"
MF_DISPLAY_MAPPER="$MF_PROJECT_DIR/SmallWindow/Geometry/MFSmallWindowDisplayCoordinateMapper.m"
MF_LAUNCHER="$MF_PROJECT_DIR/SmallWindow/Interaction/MFSmallWindowLauncherController.m"
MF_PRESENTER="$MF_PROJECT_DIR/SmallWindow/Presentation/MFSmallWindowShellPresenter.m"
MF_REPORTING="$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowBundleSession+SurfaceReadiness.inc"
MF_FAILURE="$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowBundleSession+OpenFailure.inc"
MF_HANDOFF="$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowService+ExternalHandoff.inc"
MF_ROUTER_CONTRACTS="$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowService+RoleContracts.inc"
MF_CONTEXT="$MF_PROJECT_DIR/SmallWindow/Core/MFSmallWindowSessionContext.h"
MF_BRIDGE="$MF_PROJECT_DIR/Runtime/MFInterprocessBridgeCore.m"
MF_FOREGROUND="$MF_PROJECT_DIR/Barrage/MFForegroundBarrageClient.m"
MF_SCENE_PUBLISHER="$MF_PROJECT_DIR/Runtime/MFAppSceneStatePublisher.m"

require_text() {
    file=$1
    text=$2
    message=$3
    if ! grep -Fq "$text" "$file"; then
        echo "$message" >&2
        exit 1
    fi
}

reject_text() {
    file=$1
    text=$2
    message=$3
    if grep -Fq "$text" "$file"; then
        echo "$message" >&2
        exit 1
    fi
}

require_text "$MF_MAKEFILE" 'SmallWindow/Geometry/MFSmallWindowNativeLandscapeGeometry.c' \
    "The native portrait-screen landscape-card geometry must be compiled"
require_text "$MF_MAKEFILE" 'SmallWindow/Geometry/MFSmallWindowDisplayCoordinateMapper.m' \
    "The physical display coordinate mapper must be compiled"
require_text "$MF_MAKEFILE" 'SmallWindow/Geometry/MFSmallWindowNativeSurfaceReadiness.c' \
    "The native orientation reveal contract must be compiled"
require_text "$MF_INSTALLED_POLICY" 'UISupportedInterfaceOrientations' \
    "SpringBoard must read the target bundle's declared orientation mask"
require_text "$MF_INSTALLED_POLICY" 'applicationProxyForIdentifier:' \
    "Target orientation must resolve through LaunchServices installation metadata"
require_text "$MF_INSTALLED_POLICY" 'bundleURL' \
    "The installed App bundle URL must be identity-checked"
require_text "$MF_PROVIDER" 'sceneFramePolicy' \
    "Scene construction must report its non-orientation-mutating frame policy"
require_text "$MF_PROVIDER" '@"targetAspectAppliedToSceneFrame": @(!nativeColdOrientation)' \
    "Native cold orientation must retain the natural display frame"
require_text "$MF_PRESENTATION_GEOMETRY" 'targetLandscape' \
    "The unified geometry must distinguish target content aspect"
require_text "$MF_PRESENTATION_GEOMETRY" 'nativeToCardScale = fmin(' \
    "Every slot must strictly aspect-fit the native presentation view"
require_text "$MF_DISPLAY_MAPPER" 'MFSmallWindowCalculateDisplayBasisGeometry' \
    "Physical chrome orientation must come from converted display axes"
require_text "$MF_LAUNCHER" 'directionalConflict' \
    "Physical-edge placement must fail closed on left/right evidence conflicts"
require_text "$MF_LAUNCHER" 'toCoordinateSpace:displaySpace' \
    "Panda placement must convert into the current screen coordinate space"
require_text "$MF_LAUNCHER" 'fromCoordinateSpace:displaySpace' \
    "Panda placement must convert back into the overlay coordinate space"
require_text "$MF_PRESENTER" 'reconcileStagedHostGeometryForRequest:' \
    "The hidden shell must reflow from the current system host bounds"
require_text "$MF_SCENE_PUBLISHER" 'interfaceOrientation' \
    "The App-side foreground witness must publish public Scene orientation"
# The bounded geometry generation of the foreground trust boundary is
# behavior-tested on the real core by MFBridgeCoreContractTests (2026-10-27).
require_text "$MF_REPORTING" 'native-orientation-presenter-refresh-started' \
    "A mismatched native host must use one opening-only presenter refresh"
require_text "$MF_REPORTING" 'refreshOpeningNativeOrientationSurfaceWithCompletion:' \
    "Native orientation repair must use the opening-only coordinator transaction"
require_text "$MF_REPORTING" 'client-native-orientation-surface-timeout' \
    "An unresolved native orientation surface must fail with a specific reason"
require_text "$MF_REPORTING" 'MFSmallWindowCalculateNativeSurfaceReadiness' \
    "Reveal admission must use the tested native surface readiness contract"
# 2026-11-30: an App that never reports (Settings, an App without injection)
# is admitted on its live native layers; the tested policy decides.
require_text "$MF_REPORTING" 'MFSmallWindowClientWitnessAbsenceAdmitsNativeLayers(' \
    "An absent App report must be judged by the tested absence policy"
require_text "$MF_REPORTING" 'clientWindowGeometryReady || clientWitnessAbsenceAdmitted,' \
    "Reveal admission must accept live native layers in place of an absent App report"
require_text "$MF_REPORTING" 'BOOL clientWitnessAbsenceAdmitted = !directNativeSceneViewHost &&' \
    "The direct native host keeps its own client lifecycle predicate"
require_text "$MF_REPORTING" 'MFShouldStartApplicationSceneClient(bundleIdentifier, @"app", YES)' \
    "Whether a report can be expected follows the App client admission policy"
require_text "$MF_REPORTING" 'client-witness-absent-native-layers-admitted' \
    "Admitting without the App report must be recorded in the open report"
require_text "$MF_REPORTING" 'stage=direct-host-client-witness-v143' \
    "Direct native hosts must publish their exact client lifecycle witness"
require_text "$MF_REPORTING" 'geometryAuthority=native-scene-view-reference-size' \
    "Direct host geometry must come from the verified Scene-view reference canvas"
require_text "$MF_REPORTING" 'boundsRequired=0' \
    "The direct host must not reuse Presenter-backed UIWindow bounds authority"
require_text "$MF_REPORTING" 'directHostClientLifecycleReady' \
    "Direct host admission must require an explicit client lifecycle predicate"
require_text "$MF_REPORTING" '[clientGeometryWitness[@"fresh"] boolValue]' \
    "Direct host admission must reject stale App witnesses"
require_text "$MF_REPORTING" 'directNativeSceneViewHost ?' \
    "Only verified direct hosts may use the reference-canvas client gate"
require_text "$MF_REPORTING" 'stage=controller-owned-dual-canvas-geometry-v147' \
    "The hidden evidence host must publish root/content coordinate mapping"
require_text "$MF_REPORTING" 'stage=controller-owned-content-surface-v147' \
    "The hidden evidence host must publish owned-content remote-layer evidence"
require_text "$MF_PRESENTER" 'controller-owned-remote-layer-contract-unverified' \
    "A Scene-named view without a concrete remote layer must not reveal a black host"
require_text "$MF_PRESENTER" 'directRemoteSurfaceContractVerified' \
    "Direct-host live admission must use an explicit remote-content contract"
require_text "$MF_PRESENTER" 'remoteSurfaceRevealAllowed &&' \
    "Direct reveal must require an explicit host-details authorization bit"
require_text "$MF_PRESENTER" '!controllerOwnedDualCanvasEvidenceOnly &&' \
    "The 147 evidence-only host must remain categorically ineligible for reveal"
require_text "$MF_PRESENTER" 'controller-owned-dual-canvas-evidence-only' \
    "Surface diagnostics must identify the intentional 147 reveal prohibition"
require_text "$MF_PRESENTER" 'nativeContentBelongsToControllerRoot' \
    "Owned content must remain inside the system Controller root after hidden attach"
require_text "$MF_PRESENTER" 'nativeContentFrameInOverlay' \
    "Owned content geometry must be converted into overlay coordinates"
require_text "$MF_PRESENTER" 'nativeContentSurfaceEvidence' \
    "Remote-layer evidence must be collected from the owned SceneView, not the envelope"
require_text "$MF_PRESENTER" 'visibleClientCandidateLayerCount' \
    "Remote-layer evidence must not rely only on Scene-named UIView heuristics"
reject_text "$MF_REPORTING" 'stage=controller-owned-host-surface-v146' \
    "The single-canvas 146 surface marker must not remain current"
require_text "$MF_PROVIDER" '@"contextID"' \
    "Native surface readiness must observe exact Scene layer context generations"
require_text "$MF_PROVIDER" 'refreshOpeningPresentationWithCompletion:' \
    "The hosted session must implement opening-only presenter refresh"
require_text "$MF_PROVIDER" 'systemBackgroundMutation=0' \
    "Opening presenter refresh must report that it does not mutate background state"
require_text "$MF_COORDINATOR" 'refreshOpeningNativeOrientationSurfaceWithCompletion:' \
    "Coordinator must expose the opening-only native orientation refresh"
require_text "$MF_REPORTING" 'stage=opening-refresh-trigger-v120' \
    "The diagnostic package must log the exact pre-refresh orientation witness"
require_text "$MF_REPORTING" 'stage=opening-refresh-completion-v120' \
    "The diagnostic package must log replacement host and layer evidence"
require_text "$MF_REPORTING" 'stage=native-surface-state-v129' \
    "The diagnostic package must log bounded semantic Surface state changes"
require_text "$MF_FAILURE" 'stage=floating-open-abort-v120' \
    "The diagnostic package must log the exact internal abort reason"
require_text "$MF_HANDOFF" 'stage=opening-priority-witness-v120' \
    "The diagnostic package must log opening prioritized-Presenter ownership"
require_text "$MF_CONTEXT" 'nativeSurfaceEvidenceSignature' \
    "Identical native Surface evidence must be suppressed per opening context"
require_text "$MF_ROUTER_CONTRACTS" 'stage=record-sync-contract-v121' \
    "The diagnostic package must emit every Registry precommit contract gate"
require_text "$MF_ROUTER_CONTRACTS" 'stage=floating-stable-contract-v121' \
    "The final settled floating contract must remain observable"
require_text "$MF_ROUTER_CONTRACTS" '(!requireSettled || inputContractSatisfied)' \
    "Transactional record synchronization must defer only the executable input gate"
require_text "$MF_ROUTER_CONTRACTS" '[worker.context.presenter reconcileInteractionOwnership]' \
    "Final commit must reconcile the existing Presenter input owner before settlement"
require_text "$MF_ROUTER_CONTRACTS" 'requireSettled:YES' \
    "The authoritative final floating contract must remain fail-closed"
require_text "$MF_LAUNCHER" 'stage=landscape-rail-hit-contract-v121' \
    "Each landscape App rail must publish bounded read-only hit-test evidence"
require_text "$MF_LAUNCHER" 'stage=landscape-rail-tap-v121' \
    "Each delivered landscape rail button tap must identify its exact item"
require_text "$MF_LAUNCHER" 'scroll.delaysContentTouches = NO' \
    "Landscape App buttons must receive immediate control touches before a real pan wins"
require_text "$MF_PRESENTER" 'inputContractDiagnosticSnapshot' \
    "The executable input gate and diagnostics must share one snapshot"
require_text "$MF_PRESENTER" 'directNativeSceneViewHost' \
    "Live binding must explicitly support the verified direct native Scene-view host"
require_text "$MF_PRESENTER" 'ownerBindingValid' \
    "Presenter-backed and direct-host sessions must use separate owner binding contracts"
require_text "$MF_PRESENTER" 'return [[self inputContractDiagnosticSnapshot][@"satisfied"] boolValue]' \
    "Production input admission must derive from the diagnostic snapshot"
require_text "$MF_ROUTER_CONTRACTS" 'stage=input-contract-state-v129' \
    "The final floating contract must report every executable input subcondition"
require_text "$MF_PROVIDER" 'stage=native-scene-plan-v129' \
    "Target/current aspect mismatch must identify the direct native Scene plan"
require_text "$MF_PROVIDER" 'requiresSystemWorkspaceBootstrap=0' \
    "Cross-aspect opens must never require a visible Workspace bootstrap"
require_text "$MF_PROVIDER" 'directNativeScene=1' \
    "Provider diagnostics must identify the direct owner/Scene path"
require_text "$MF_REPORTING" 'clientWindowGeometryReady && currentLayerSignature.length > 0' \
    "Opening refresh must not run before the client window reaches target geometry"
require_text "$MF_PROVIDER" 'businessMutation=0' \
    "Presenter refresh evidence must state its zero-business-mutation contract"
require_text "$MF_PROVIDER" 'stage=geometry-authority-frames-v137' \
    "SpringBoard evidence must compare server, client, and parameter frames"
require_text "$MF_PROVIDER" 'stage=geometry-authority-orientation-v137' \
    "SpringBoard evidence must compare every orientation authority"
require_text "$MF_PROVIDER" 'stage=geometry-authority-abi-v137' \
    "SpringBoard evidence must report the runtime settings ABI"

reject_text "$MF_TWEAK" 'MFSmallWindowSceneOrientationClient' \
    "The target App must not receive a global orientation mutation client"
reject_text "$MF_MAKEFILE" 'MFSmallWindowSceneOrientationClient.m' \
    "The removed App-side orientation mutation client must not be compiled"
reject_text "$MF_SCENE_PUBLISHER" 'setInterfaceOrientation:' \
    "The App evidence publisher must not mutate private orientation"
reject_text "$MF_SCENE_PUBLISHER" 'requestGeometryUpdateWithPreferences:' \
    "The App evidence publisher must not restore the rejected public request"
reject_text "$MF_SCENE_PUBLISHER" 'setFrame:' \
    "The App evidence publisher must remain read-only"
reject_text "$MF_SCENE_PUBLISHER" 'UIScreen' \
    "The global App publisher must not initialize UIScreen during tweak startup"
reject_text "$MF_SCENE_PUBLISHER" 'rootViewController.view' \
    "The global App publisher must not force lazy App view loading"
reject_text "$MF_SCENE_PUBLISHER" 'client-settings-v137' \
    "Private Scene evidence must not execute inside every UIKit App"
reject_text "$MF_PROVIDER" 'setInterfaceOrientation:' \
    "Scene construction must not mutate the private interface orientation"
reject_text "$MF_PROVIDER" 'targetInterfaceOrientationRequired' \
    "Scene construction must not retain the rejected orientation setter gate"
reject_text "$MF_LAUNCHER" 'setInterfaceOrientation:' \
    "Launcher local state must not synthesize a private-looking selector"
reject_text "$MF_REPORTING" 'rebindActiveSurfaceWithCompletion:' \
    "Opening orientation repair must not use stable-session background rebind"
reject_text "$MF_PRESENTER" 'MFHostedSurfaceTransform' \
    "The Presenter must not rotate a stale system presentation host"
reject_text "$MF_PRESENTER" 'CGAffineTransformMakeRotation' \
    "The Presenter must not guess client or display rotation signs"
reject_text "$MF_LAUNCHER" 'CGAffineTransformMakeRotation' \
    "Launcher chrome must not guess physical display rotation signs"
reject_text "$MF_LAUNCHER" 'UIDeviceOrientationDidChangeNotification' \
    "Launcher must not observe physical device orientation"
reject_text "$MF_LAUNCHER" 'sceneGeometryDidChange:' \
    "Launcher must remove the physical-orientation callback"
# 458 (B33): the launcher still never decides or mutates the system's
# orientation; its own window simply declines to rotate. The only orientation
# declarations allowed in the launcher are the root controller's portrait-only
# lock (UIKit then leaves the window in the fixed coordinate space and the
# landscape placement goes through the display-space conversions below).
if [ "$(grep -Fc 'supportedInterfaceOrientations' "$MF_LAUNCHER" || true)" -ne 1 ] ||
    ! grep -A1 -F -- '- (UIInterfaceOrientationMask)supportedInterfaceOrientations {' "$MF_LAUNCHER" |
        grep -Fq 'return UIInterfaceOrientationMaskPortrait;'; then
    echo "Launcher must not become an orientation authority (only the root controller's portrait-only lock is allowed)" >&2
    exit 1
fi
if [ "$(grep -Fc 'shouldAutorotate' "$MF_LAUNCHER" || true)" -ne 1 ] ||
    ! grep -A1 -F -- '- (BOOL)shouldAutorotate {' "$MF_LAUNCHER" | grep -Fq 'return NO;'; then
    echo "Launcher must not become an autorotation authority (only the root controller's refusal is allowed)" >&2
    exit 1
fi
require_text "$MF_LAUNCHER" 'reconcileVisualWindowVisibilityForReason:' \
    "Launcher must centralize visual-window visibility"
require_text "$MF_LAUNCHER" 'MFSmallWindowLauncherVisualWindowShouldBeVisible' \
    "Launcher visibility must use the tested pure policy"

if [ -e "$MF_PROJECT_DIR/SmallWindow/MFSmallWindowHostedSurfaceGeometry.c" ] ||
   [ -e "$MF_PROJECT_DIR/SmallWindow/MFSmallWindowHostedSurfaceGeometry.h" ]; then
    echo "The rejected client-surface rotation adapter must be removed" >&2
    exit 1
fi

if [ -e "$MF_PROJECT_DIR/SmallWindow/MFSmallWindowSceneOrientationClient.m" ] ||
   [ -e "$MF_PROJECT_DIR/SmallWindow/MFSmallWindowSceneOrientationClient.h" ]; then
    echo "The rejected App-side orientation mutation client must be removed" >&2
    exit 1
fi

if sed -n '/- (void)refreshOpeningPresentationWithCompletion:/,/- (void)closeWithCompletion:/p' \
        "$MF_PROVIDER" |
        grep -Eq 'MFSceneSessionCommitSystemBackground|setForeground:|setBackgrounded:'; then
    echo "Opening presenter refresh must never enter the stable system-background transaction" >&2
    exit 1
fi

echo "MFSmallWindowOrientationSourceTests passed"
