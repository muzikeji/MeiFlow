#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_PRESENTER_HEADER="$MF_PROJECT_DIR/SmallWindow/Presentation/MFSmallWindowShellPresenter.h"
MF_PRESENTER_SOURCE="$MF_PROJECT_DIR/SmallWindow/Presentation/MFSmallWindowShellPresenter.m"
MF_MINI_RECOGNIZER_HEADER="$MF_PROJECT_DIR/SmallWindow/Interaction/MFSystemMiniGestureRecognizer.h"
MF_MINI_RECOGNIZER_SOURCE="$MF_PROJECT_DIR/SmallWindow/Interaction/MFSystemMiniGestureRecognizer.m"
MF_PRESENTER_OWNER_OBSERVER_HEADER="$MF_PROJECT_DIR/SmallWindow/Scene/MFSceneOwnerHandoffController.h"
MF_PRESENTER_OWNER_OBSERVER_SOURCE="$MF_PROJECT_DIR/SmallWindow/Scene/MFSceneOwnerHandoffController.m"
MF_PRESENTER_OWNER_PROBE="$MF_PROJECT_DIR/SmallWindow/Scene/MFSceneOwnerHandoffRuntimeProbe.m"
MF_PROVIDER="$MF_PROJECT_DIR/SmallWindow/Scene/MFIOS17SceneSessionProvider.m"
MF_SERVICE_SOURCE=$(mktemp /private/tmp/mf-small-window-hard-boundary.XXXXXX)
# D20: the observers and handlers are installed by the composition root.
MF_COMPOSITION_SOURCE="$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowComposition.m"
trap 'rm -f "$MF_SERVICE_SOURCE" "$MF_ENVIRONMENT_HEADER" "$MF_ENVIRONMENT_SOURCE"' EXIT HUP INT TERM
# Audit D14: the service text the pins read is the admission controller (the
# Router slice), the service, and the internal header both share.
sh "$MF_TEST_DIR/materialize_service_text.sh" > "$MF_SERVICE_SOURCE"
# Audit D1: the worker close is the bundle session's override of closeActiveWindowWithReason:.
MF_BUNDLE_SESSION_SOURCE=$(mktemp /private/tmp/mf-small-window-hard-boundary-session.XXXXXX)
sh "$MF_TEST_DIR/materialize_local_includes.sh" "$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowBundleSession.m" > "$MF_BUNDLE_SESSION_SOURCE"
MF_SERVICE_SUPPORT_SOURCE="$MF_PROJECT_DIR/SmallWindow/Core/MFSmallWindowServiceSupport.m"
MF_MAKEFILE="$MF_PROJECT_DIR/Makefile"
MF_COORDINATOR_SOURCE="$MF_PROJECT_DIR/SmallWindow/Core/MFSmallWindowCoordinator.m"
MF_LAUNCHER_HEADER="$MF_PROJECT_DIR/SmallWindow/Interaction/MFSmallWindowLauncherController.h"
MF_LAUNCHER_SOURCE="$MF_PROJECT_DIR/SmallWindow/Interaction/MFSmallWindowLauncherController.m"
MF_FULLSCREEN_SHRINK_RECOGNIZER_SOURCE="$MF_PROJECT_DIR/SmallWindow/Interaction/MFFullscreenShrinkGestureRecognizer.m"
MF_PREFERENCES_ROOT="$MF_PROJECT_DIR/prefs/Resources/Root.plist"
MF_GEOMETRY_HEADER="$MF_PROJECT_DIR/SmallWindow/Geometry/MFSmallWindowInteractionGeometry.h"
MF_LIGHTWEIGHT_GEOMETRY_SOURCE="$MF_PROJECT_DIR/SmallWindow/Geometry/MFSmallWindowLightweightGeometry.c"
MF_SURFACE_LEASE_SOURCE="$MF_PROJECT_DIR/SmallWindow/Core/MFSmallWindowSurfaceLease.c"
MF_PRESENTATION_GEOMETRY_SOURCE="$MF_PROJECT_DIR/SmallWindow/Geometry/MFSmallWindowPresentationGeometry.c"
MF_CORNER_RECOGNIZER_SOURCE="$MF_PROJECT_DIR/SmallWindow/Interaction/MFSystemCornerPanGestureRecognizer.m"
# Audit D2 (2026-10-22): the environment is three units now; the pins below read them as one text.
MF_ENVIRONMENT_HEADER=$(mktemp /private/tmp/mf-small-window-environment-header.XXXXXX)
MF_ENVIRONMENT_SOURCE=$(mktemp /private/tmp/mf-small-window-environment-source.XXXXXX)
cat "$MF_PROJECT_DIR/SmallWindow/System/MFSmallWindowSystemAdaptation.h" "$MF_PROJECT_DIR/SmallWindow/System/MFSmallWindowOverlayState.h" "$MF_PROJECT_DIR/SmallWindow/System/MFSmallWindowPreferences.h" > "$MF_ENVIRONMENT_HEADER"
cat "$MF_PROJECT_DIR/SmallWindow/System/MFSmallWindowSystemAdaptation.m" "$MF_PROJECT_DIR/SmallWindow/System/MFSmallWindowOverlayState.m" "$MF_PROJECT_DIR/SmallWindow/System/MFSmallWindowPreferences.m" > "$MF_ENVIRONMENT_SOURCE"
MF_TASK_BRIDGE_SOURCE="$MF_PROJECT_DIR/SmallWindow/Scene/MFSceneTaskLifecycleBridge.m"
MF_SCENE_EXECUTION_LEASE_SOURCE="$MF_PROJECT_DIR/SmallWindow/Scene/MFSceneExecutionLease.m"
MF_SCENE_PRESENTATION_LEASE_SOURCE="$MF_PROJECT_DIR/SmallWindow/Scene/MFScenePresentationLease.m"
MF_SCENE_HANDOFF_SOURCE="$MF_PROJECT_DIR/SmallWindow/Scene/MFSceneSurfaceHandoff.m"
MF_SCENE_HANDOFF_REGISTRY_SOURCE="$MF_PROJECT_DIR/SmallWindow/Scene/MFSceneSurfaceHandoffRegistry.m"
MF_SCENE_SURFACE_CONTAINER_SOURCE="$MF_PROJECT_DIR/SmallWindow/Presentation/MFSceneSurfaceContainerView.m"
MF_SCENE_HANDOFF_SESSION_SOURCE="$MF_PROJECT_DIR/SmallWindow/Scene/MFSceneSurfaceHandoffSession.m"
MF_SCENE_HANDOFF_PROVIDER_SOURCE="$MF_PROJECT_DIR/SmallWindow/Scene/MFSceneSurfaceHandoffSessionProvider.m"

fail() {
    echo "MFSmallWindow hard-boundary source test failed: $1" >&2
    exit 1
}

assert_file_contains() {
    file=$1
    needle=$2
    label=$3
    grep -Fq "$needle" "$file" || fail "$label"
}

assert_file_excludes() {
    file=$1
    needle=$2
    label=$3
    if grep -Fq "$needle" "$file"; then
        fail "$label"
    fi
}

assert_file_contains "$MF_SERVICE_SOURCE" \
    '#import "MFSmallWindowServiceSupport.h"' \
    "Service must consume the extracted stateless support boundary"
assert_file_contains "$MF_MAKEFILE" \
    'SmallWindow/Core/MFSmallWindowServiceSupport.m' \
    "build must link the extracted Service support implementation"
assert_file_contains "$MF_SERVICE_SUPPORT_SOURCE" \
    'MFSmallWindowSurfaceLeaseSnapshot(' \
    "Service support must own lease diagnostics"
assert_file_contains "$MF_SERVICE_SUPPORT_SOURCE" \
    'MFSmallWindowLockRecoveryReadinessIsAuthoritativelyLost(' \
    "Service support must own lock-recovery readiness classification"
assert_file_excludes "$MF_SERVICE_SOURCE" \
    'static NSString *MFSmallWindowStateName' \
    "Service must not retain the extracted state-name implementation"

assert_file_sequence() {
    file=$1
    first=$2
    second=$3
    third=$4
    fourth=$5
    label=$6
    awk -v first="$first" -v second="$second" \
        -v third="$third" -v fourth="$fourth" '
        stage == 0 && index($0, first) > 0 {
            stage = 1
            next
        }
        stage == 1 && index($0, second) > 0 {
            stage = 2
            next
        }
        stage == 2 && index($0, third) > 0 {
            stage = 3
            next
        }
        stage == 3 && index($0, fourth) > 0 {
            stage = 4
        }
        END {
            if (stage != 4) {
                exit 1
            }
        }
    ' "$file" || fail "$label"
}

# Objective-C selectors can span several lines.  These helpers identify a
# method by its selector on the declaration line and stop at the next method,
# so the gates follow semantic method boundaries instead of fixed line ranges.
assert_method_contains() {
    file=$1
    selector=$2
    needle=$3
    label=$4
    awk -v selector="$selector" -v needle="$needle" '
        /^@implementation/ {
            in_implementation = 1
        }
        /^@end/ {
            in_implementation = 0
        }
        in_implementation && /^[-+] \(/ && index($0, ";") == 0 {
            if (inside) {
                inside = 0
            }
            if (index($0, selector) > 0) {
                inside = 1
                method_found = 1
            }
        }
        inside && index($0, needle) > 0 {
            needle_found = 1
        }
        END {
            if (!method_found || !needle_found) {
                exit 1
            }
        }
    ' "$file" || fail "$label"
}

assert_method_sequence() {
    file=$1
    selector=$2
    first=$3
    second=$4
    third=$5
    fourth=$6
    label=$7
    awk -v selector="$selector" \
        -v first="$first" -v second="$second" \
        -v third="$third" -v fourth="$fourth" '
        /^@implementation/ {
            in_implementation = 1
        }
        /^@end/ {
            in_implementation = 0
        }
        in_implementation && /^[-+] \(/ && index($0, ";") == 0 {
            if (inside) {
                exit
            }
            if (index($0, selector) > 0) {
                inside = 1
                method_found = 1
            }
        }
        inside && stage == 0 && index($0, first) > 0 {
            stage = 1
            next
        }
        inside && stage == 1 && index($0, second) > 0 {
            stage = 2
            next
        }
        inside && stage == 2 && index($0, third) > 0 {
            stage = 3
            next
        }
        inside && stage == 3 && index($0, fourth) > 0 {
            stage = 4
        }
        END {
            if (!method_found || stage != 4) {
                exit 1
            }
        }
    ' "$file" || fail "$label"
}

assert_method_region_excludes() {
    file=$1
    selector=$2
    first=$3
    last=$4
    forbidden=$5
    label=$6
    awk -v selector="$selector" -v first="$first" -v last="$last" \
        -v forbidden="$forbidden" '
        /^@implementation/ {
            in_implementation = 1
        }
        /^@end/ {
            in_implementation = 0
        }
        in_implementation && /^[-+] \(/ && index($0, ";") == 0 {
            if (inside) {
                exit
            }
            if (index($0, selector) > 0) {
                inside = 1
                method_found = 1
            }
        }
        inside && !region && index($0, first) > 0 {
            region = 1
            region_found = 1
        }
        inside && region && index($0, forbidden) > 0 {
            forbidden_found = 1
        }
        inside && region && index($0, last) > 0 {
            region = 0
            region_completed = 1
        }
        END {
            if (!method_found || !region_found || !region_completed ||
                forbidden_found) {
                exit 1
            }
        }
    ' "$file" || fail "$label"
}

assert_method_excludes() {
    file=$1
    selector=$2
    forbidden=$3
    label=$4
    awk -v selector="$selector" -v forbidden="$forbidden" '
        /^@implementation/ {
            in_implementation = 1
        }
        /^@end/ {
            in_implementation = 0
        }
        in_implementation && /^[-+] \(/ && index($0, ";") == 0 {
            if (inside) {
                exit
            }
            if (index($0, selector) > 0) {
                inside = 1
                method_found = 1
            }
        }
        inside && index($0, forbidden) > 0 {
            forbidden_found = 1
        }
        END {
            if (!method_found || forbidden_found) {
                exit 1
            }
        }
    ' "$file" || fail "$label"
}

assert_every_source_rejection_requests_close() {
    file=$1
    awk '
        index($0, "source-contract-rejected") > 0 {
            if (awaiting_close) {
                exit 1
            }
            awaiting_close = 1
            rejection_count += 1
            next
        }
        awaiting_close && index($0, "requestCloseWorker:") > 0 {
            awaiting_close = 0
            close_count += 1
            next
        }
        awaiting_close && $0 ~ /^[[:space:]]*return([[:space:]]|;)/ {
            exit 1
        }
        END {
            if (awaiting_close || rejection_count == 0 ||
                rejection_count != close_count) {
                exit 1
            }
        }
    ' "$file" || fail \
        "Every source-contract-rejected branch must request a routed fail-close"
}

# Presenter input ownership is an executable contract, not an enum label.
assert_file_contains "$MF_PRESENTER_HEADER" \
    '@property (nonatomic, assign, readonly) BOOL inputContractSatisfied;' \
    "Presenter must expose its verified input-owner result"
assert_method_contains "$MF_PRESENTER_SOURCE" "inputContractDiagnosticSnapshot" \
    "miniSystemOwnerArmed" \
    "Mini input contract must prove the system-global owner is armed"
assert_method_contains "$MF_PRESENTER_SOURCE" "inputContractDiagnosticSnapshot" \
    "edgeCapsuleOwnsCenterHit" \
    "EdgeHidden input contract must prove the capsule owns the hit-test"
assert_method_contains "$MF_PRESENTER_SOURCE" "inputContractDiagnosticSnapshot" \
    "windowsNeverMadeKey" \
    "Floating input windows must never become key windows"
assert_method_contains "$MF_PRESENTER_SOURCE" "inputContractDiagnosticSnapshot" \
    "lightweightSystemOwnerArmed" \
    "Lightweight must prove that the system input owner is armed"
assert_method_contains "$MF_PRESENTER_SOURCE" "inputContractSatisfied" \
    "inputContractDiagnosticSnapshot" \
    "The executable input boolean must consume the same diagnostic snapshot"
assert_file_contains "$MF_GEOMETRY_HEADER" \
    "MF_SMALL_WINDOW_TOP_MOVE_DEPTH 40.0" \
    "Lightweight top movement must retain the confirmed 40-point local depth"
assert_file_contains "$MF_GEOMETRY_HEADER" \
    "MF_SMALL_WINDOW_TOP_MOVE_OUTSIDE_DEPTH 20.0" \
    "Lightweight top movement must keep 20 local points above the visual edge"
assert_method_sequence "$MF_PRESENTER_SOURCE" "attachHostView:" \
    "UIView *topInteractionView = [UIView new];" \
    "interactionView.backgroundColor = UIColor.clearColor;" \
    "topInteractionView.userInteractionEnabled = YES;" \
    "[topInteractionView addGestureRecognizer:topPan];" \
    "App top movement must own the full transparent hit surface without root-window pass-through"
assert_file_contains "$MF_GEOMETRY_HEADER" \
    "MF_SMALL_WINDOW_CORNER_RESIZE_EXTENT 64.0" \
    "Lightweight resize corners must retain the confirmed local extent"
assert_file_contains "$MF_GEOMETRY_HEADER" \
    "MF_SMALL_WINDOW_CORNER_RESIZE_ARM_THICKNESS 20.0" \
    "Lightweight resize corners must use two scale-relative L-shaped arms"
assert_method_sequence "$MF_PRESENTER_SOURCE" "updateInteractionRegions" \
    "contentVisualFrame" \
    "MFSmallWindowInteractionRegionsForVisualFrames(" \
    "visual," \
    "cornerVisual," \
    "screen," \
    "self.currentScale" \
    "Lightweight geometry must scale locally and anchor corner arms to App content"
assert_method_contains "$MF_PRESENTER_SOURCE" \
    "gestureRecognizer:" \
    "bottomLeftResizeHorizontalInteractionView.bounds" \
    "Left resize admission must consume both arms of its L-shaped hot region"
assert_method_contains "$MF_PRESENTER_SOURCE" \
    "gestureRecognizer:" \
    "bottomRightResizeHorizontalInteractionView.bounds" \
    "Right resize admission must consume both arms of its L-shaped hot region"
assert_method_sequence "$MF_PRESENTER_SOURCE" "inputContractDiagnosticSnapshot" \
    "outsideTouchPassesThrough = YES;" \
    "UIView *hitView = [self.overlayWindow hitTest:candidate" \
    "if (hitView != nil)" \
    "outsideCandidateCount > 0;" \
    "Outside pass-through proof must come from nonempty runtime hit testing"
assert_method_contains "$MF_PRESENTER_SOURCE" \
    "inputContractDiagnosticSnapshot" \
    "primaryChromeOwnsPoint" \
    "Outside pass-through sampling must exclude Presenter-owned interaction chrome"
assert_method_contains "$MF_PRESENTER_SOURCE" \
    "inputContractDiagnosticSnapshot" \
    "ownedInteractionCandidateCount" \
    "Diagnostics must count owned chrome separately from true outside samples"
assert_method_contains "$MF_PRESENTER_SOURCE" "inputContractDiagnosticSnapshot" \
    "bottomIndicatorDoubleTapArmed" \
    "Lightweight must prove that its white-bar double-tap recognizer is armed"
assert_method_contains "$MF_PRESENTER_SOURCE" "updateLightweightSystemInputPublication" \
    "MFSystemLightweightGestureRecognizer sharedRecognizer" \
    "Lightweight must use a separate registered system owner"
assert_method_contains "$MF_PRESENTER_SOURCE" "updateLightweightSystemInputPublication" \
    "publishTargetIdentity:identity generation:generation" \
    "Lightweight input must bind an exact identity and generation"
assert_method_contains "$MF_PRESENTER_SOURCE" "handleLightweightSystemGesture:" \
    "MFSystemMiniGestureIntentClose" \
    "The white bar must route close independently from background yield"
assert_method_contains "$MF_PRESENTER_SOURCE" "handleLightweightSystemGesture:" \
    "yieldToWorkspaceRequestHandler" \
    "Background interaction must route a distinct role intent"
assert_file_excludes "$MF_PRESENTER_SOURCE" "addGestureRecognizer:bottomIndicatorDoubleTap" \
    "No local white-bar recognizer may compete with the system owner"
assert_method_sequence "$MF_PRESENTER_SOURCE" \
    "bottomIndicatorDoubleTapLocalHitFrame" \
    "CGRectGetMaxY(contentLocalFrame)" \
    "chromeBottom = CGRectGetMaxY(shellLocalBounds)" \
    "return CGRectMake(targetX" \
    "chromeBottom - chromeTop" \
    "Double-tap hit geometry must remain outside App content in one local coordinate space"
assert_method_contains "$MF_PRESENTER_SOURCE" \
    "bottomIndicatorDoubleTapHitFrame" \
    "[self.shellView convertRect:localFrame" \
    "The local white-bar chrome must be converted once into overlay input coordinates"
assert_method_contains "$MF_PRESENTER_SOURCE" \
    "gestureRecognizer:(__unused UIGestureRecognizer *)gestureRecognizer" \
    "return NO;" \
    "White-bar close must never recognize simultaneously with App or pan input"
assert_method_contains "$MF_PRESENTER_SOURCE" "diagnosticSnapshot" \
    '@"outsideTapClosesLightweight": @NO' \
    "Diagnostics must report the removed outside-tap close contract"
assert_method_contains "$MF_PRESENTER_SOURCE" "diagnosticSnapshot" \
    '@"whiteBarDoubleTapClosesLightweight": @YES' \
    "Diagnostics must report the replacement white-bar double-tap contract"
assert_method_contains "$MF_PRESENTER_SOURCE" \
    "applyWindowLevelForCurrentPresentationRole" \
    "MFSmallWindowStablePresentationBaseWindowLevel()" \
    "Stable shell roles must use the bounded system-overlay-safe level policy"
assert_method_contains "$MF_PRESENTER_SOURCE" \
    "applyWindowLevelForCurrentPresentationRole" \
    "MFSmallWindowMountedShellLevelOffset" \
    "Mounted must remain above Interactive without crossing the system overlay floor"
assert_file_excludes "$MF_ENVIRONMENT_SOURCE" \
    "MFSmallWindowVisibleSwitcherLevelValid" \
    "Transparent AppSwitcher occlusion must not depend on a numeric level override"
assert_file_contains "$MF_PRESENTER_HEADER" \
    '@property (nonatomic, assign, readonly) BOOL systemSwitcherVisuallyOccluded;' \
    "Presenter must expose the orthogonal AppSwitcher visual state"
assert_file_contains "$MF_PRESENTER_HEADER" \
    'setSystemSwitcherVisuallyOccluded:' \
    "Presenter must expose the reversible AppSwitcher visual gate"
assert_method_sequence "$MF_PRESENTER_SOURCE" \
    "applySystemSwitcherVisualOcclusion" \
    "switcherOcclusionWindowStateCaptured" \
    "self.overlayWindow.alpha = 0.0;" \
    "self.overlayWindow.userInteractionEnabled = NO;" \
    "return;" \
    "AppSwitcher entry must atomically capture then suppress final-window pixels and input"
assert_method_contains "$MF_PRESENTER_SOURCE" \
    "applySystemSwitcherVisualOcclusion" \
    "self.switcherOcclusionSavedWindowAlpha" \
    "AppSwitcher exit must restore the exact captured window alpha"
assert_method_contains "$MF_PRESENTER_SOURCE" \
    "applySystemSwitcherVisualOcclusion" \
    "self.switcherOcclusionSavedWindowInteractionEnabled" \
    "AppSwitcher exit must restore the exact captured window input flag"
assert_method_excludes "$MF_PRESENTER_SOURCE" \
    "setSystemSwitcherVisuallyOccluded:" \
    "presentationTransitionGeneration +=" \
    "Visual occlusion must not create a presentation transition"
assert_method_excludes "$MF_PRESENTER_SOURCE" \
    "setSystemSwitcherVisuallyOccluded:" \
    "relinquishMiniSystemInputOwnership" \
    "Visual occlusion must preserve the exact Mini system owner"
assert_method_contains "$MF_PRESENTER_SOURCE" \
    "inputContractDiagnosticSnapshot" \
    "switcherOcclusionApplied" \
    "Stable input validation must explicitly recognize temporary AppSwitcher suppression"
assert_method_contains "$MF_PRESENTER_SOURCE" \
    "inputContractDiagnosticSnapshot" \
    "self.systemSwitcherVisuallyOccluded ||" \
    "EdgeHidden validation must not require a local center hit while the whole window is suppressed"
assert_method_sequence "$MF_SERVICE_SOURCE" \
    "handleSwitcherWindowVisibilityNotification:" \
    "BOOL exactApplicationKeyVisualEvidence" \
    "window.isKeyWindow" \
    "MFSmallWindowSwitcherVisualOcclusionAllowed(" \
    "@\"switcher-window-semantic-app-switcher-and-application-key\"" \
    "reconcileSwitcherVisualOcclusionForReason:visualReason" \
    "Only semantic AppSwitcher plus the exact application-key window may suppress MeiFlow visuals"
assert_method_contains "$MF_SERVICE_SOURCE" \
    "handleSwitcherWindowVisibilityNotification:" \
    "resolved, semanticActive, exactApplicationKeyVisualEvidence" \
    "Ordinary App transitions must not be hidden by a retained application-key Switcher window"
assert_method_sequence "$MF_SERVICE_SOURCE" \
    "handleSwitcherWindowVisibilityNotification:" \
    "MFSystemAppSwitcherObserveSwitcherWindowHidden();" \
    "MFSystemAppSwitcherIsActive(&resolved, NULL);" \
    "reconcileSwitcherVisualOcclusionForReason:" \
    "@\"switcher-window-hidden-negative-evidence\"" \
    "Only the exact hidden SBMainSwitcherWindow may publish negative AppSwitcher evidence"
assert_method_excludes "$MF_SERVICE_SOURCE" \
    "handleSwitcherWindowVisibilityNotification:" \
    "MFSystemAppSwitcherPublishState" \
    "Exact Switcher window visual evidence must never publish semantic AppSwitcher authority"
assert_method_contains "$MF_SERVICE_SOURCE" \
    "handleSystemAppSwitcherStateDidChangeNotification:" \
    "MFSystemAppSwitcherIsActive(&resolved, &details)" \
    "Service visual suppression must consume the same authoritative state as the Environment gesture gate"
assert_method_contains "$MF_SERVICE_SOURCE" \
    "handleSystemAppSwitcherStateDidChangeNotification:" \
    "MFSmallWindowSwitcherVisualOcclusionAllowed(" \
    "A semantic state callback must require authority and exact key-window evidence together"
assert_file_contains "$MF_ENVIRONMENT_SOURCE" \
    "return 25.01;" \
    "Persistent MeiFlow shells must share the verified above-FloatingDock tier"
assert_method_contains "$MF_LAUNCHER_SOURCE" \
    "ensureGlobalGestureRecognizersInstalled" \
    "self.systemSwitcherVisuallyOccluded" \
    "A real AppSwitcher visual gate must reject corner gesture ownership instead of producing hidden haptics"
assert_method_contains "$MF_SERVICE_SOURCE" \
    "reconcileSwitcherVisualOcclusionForReason:" \
    "setSystemSwitcherVisuallyOccluded:occluded" \
    "Switcher occlusion must use the Presenter final-window gate for every worker"
assert_method_contains "$MF_COMPOSITION_SOURCE" \
    "installForService:" \
    "UIWindowDidBecomeKeyNotification" \
    "Switcher occlusion must refresh when the evidenced system window becomes key even if it was already visible"
assert_method_contains "$MF_COMPOSITION_SOURCE" \
    "installForService:" \
    "UIWindowDidResignKeyNotification" \
    "Switcher visual suppression must clear if the exact system window resigns key before it becomes hidden"
assert_method_sequence "$MF_SERVICE_SOURCE" \
    "handleSwitcherWindowVisibilityNotification:" \
    "UIWindowDidResignKeyNotification" \
    "reconcileSwitcherVisualOcclusionForReason:" \
    "@\"switcher-window-resigned-application-key-visual-evidence\"" \
    "occluded:NO" \
    "The exact Switcher window resign-key path must restore MeiFlow visuals without mutating semantic authority"
assert_method_contains "$MF_COMPOSITION_SOURCE" \
    "installForService:" \
    "MFSmallWindowIsMainSwitcherWindow(window)" \
    "Service startup must detect a Switcher window that was already visible"
assert_method_excludes "$MF_SERVICE_SOURCE" \
    "handleSwitcherWindowVisibilityNotification:" \
    "closeActiveWindow" \
    "Switcher visibility must never enter a product close transaction"
assert_method_excludes "$MF_SERVICE_SOURCE" \
    "handleSwitcherWindowVisibilityNotification:" \
    "freezeClientSurface" \
    "Switcher visibility must not freeze or replace the hosted surface"
assert_method_excludes "$MF_SERVICE_SOURCE" \
    "reconcileSwitcherVisualOcclusionForReason:" \
    "bringPresentationToFrontWithError" \
    "Transparent AppSwitcher handling must not fall back to the disproven level-only path"
assert_method_contains "$MF_SERVICE_SOURCE" \
    "rootActiveSessionIndexSnapshot" \
    '"switcherVisualOcclusionActive"' \
    "Persistent root diagnostics must expose AppSwitcher visual suppression"
assert_file_sequence "$MF_SERVICE_SOURCE" \
    "MFSmallWindowShellPresenter *presenter = [MFSmallWindowShellPresenter new];" \
    "setSystemSwitcherVisuallyOccluded:" \
    "MFSmallWindowCoordinator *coordinator" \
    "[self replacePresenter:presenter inContext:self.context];" \
    "A Presenter created while AppSwitcher is already visible must inherit suppression before attach"
assert_method_contains "$MF_LAUNCHER_SOURCE" \
    "reconcileLauncherWindowLevelForReason:" \
    "MFSmallWindowStablePresentationBaseWindowLevel()" \
    "Launcher z-order must share the NC/CC-safe presentation base"
assert_method_contains "$MF_LAUNCHER_SOURCE" \
    "reconcileLauncherWindowLevelForReason:" \
    '@"windowLevelOffsetFromStableBase"' \
    "Launcher diagnostics must report the new stable-base topology"
assert_file_excludes "$MF_LAUNCHER_SOURCE" \
    "windowLevelOffsetFromAlert" \
    "Launcher must not retain the obsolete Alert-relative level contract"
assert_method_sequence "$MF_MINI_RECOGNIZER_SOURCE" \
    "gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer" \
    'if (![self target:target admitsPoint:point])' \
    'MFSystemOverlayOccludesStablePresentations(' \
    '[self acquireSystemGestureDisableAssertion]' \
    'self.latchedTargetIdentity = target.identity;' \
    "Mini touch must reject live NC/CC occlusion before assertion and latch"
assert_method_excludes "$MF_MINI_RECOGNIZER_SOURCE" \
    "isArmedForTargetIdentity:" \
    "MFSystemOverlayOccludesStablePresentations" \
    "System occlusion must not destroy the stable Mini owner contract"
assert_file_contains "$MF_ENVIRONMENT_SOURCE" 'SBCoverSheetWindow' \
    "System occlusion probe must include the verified CoverSheet window"
assert_file_contains "$MF_ENVIRONMENT_SOURCE" 'SBControlCenterWindow' \
    "System occlusion probe must include the verified Control Center window"
assert_file_contains "$MF_ENVIRONMENT_SOURCE" \
    'SBTransitionSwitcherModifierEvent' \
    "System occlusion probe must consume authoritative Switcher transition events"
assert_file_excludes "$MF_ENVIRONMENT_SOURCE" \
    '@"SBMainSwitcherWindow",' \
    "A persistent SBMainSwitcherWindow must not remain in the positive overlay-window class list"
assert_file_contains "$MF_ENVIRONMENT_SOURCE" \
    '@"authoritative-app-switcher-active"' \
    "Environment must reject gestures from authoritative active state even before the window becomes visible"
assert_file_contains "$MF_ENVIRONMENT_SOURCE" \
    'BOOL switcherOccluding = switcherResolved && switcherActive;' \
    "An unavailable observer must remain diagnostic instead of permanently blocking portrait gestures"
assert_file_excludes "$MF_ENVIRONMENT_SOURCE" \
    '!switcherResolved || switcherActive' \
    "Environment must never promote unresolved transition authority to positive AppSwitcher occlusion"
assert_file_excludes "$MF_SERVICE_SOURCE" \
    '!resolved || active' \
    "Service must never suppress all floating windows merely because transition authority is unresolved"
assert_file_contains "$MF_TASK_BRIDGE_SOURCE" \
    'MFTaskExactInstanceMethod' \
    "Switcher observer must reject inherited NSObject description implementations"
assert_file_contains "$MF_TASK_BRIDGE_SOURCE" \
    'MFTaskInstanceMethodOwner' \
    "Switcher observer must identify the real owner of an inherited description implementation"
assert_file_contains "$MF_TASK_BRIDGE_SOURCE" \
    'inheritedOwnerIsNSObject' \
    "Switcher observer must reject a description inherited directly from NSObject"
assert_file_contains "$MF_TASK_BRIDGE_SOURCE" \
    'class_addMethod(' \
    "An inherited implementation may only be published as a subclass-local override"
assert_file_excludes "$MF_TASK_BRIDGE_SOURCE" \
    'method_setImplementation(' \
    "Switcher observation must not replace a shared superclass implementation"
assert_file_contains "$MF_TASK_BRIDGE_SOURCE" \
    '@"@16@0:8"' \
    "Switcher description observer must require the exact verified getter ABI"
assert_method_sequence "$MF_TASK_BRIDGE_SOURCE" \
    "attemptSwitcherDescriptionHookForTrigger:" \
    'MFTaskExactInstanceMethod(' \
    'atomic_store_explicit(' \
    'MFPrivateABIInstallHook(@"scene-task-lifecycle-bridge",' \
    'BOOL postInstallVerified' \
    "TaskBridge must seed forwarding before its one replacement call and verify publication afterward"
assert_method_sequence "$MF_TASK_BRIDGE_SOURCE" \
    "attemptSwitcherDescriptionHookForTrigger:" \
    'MFPrivateABIInstallHook(@"scene-task-lifecycle-bridge",' \
    'BOOL postInstallVerified' \
    'if (postInstallVerified)' \
    'MFSystemAppSwitcherSetTransitionObserverContract(' \
    "TaskBridge must publish positive authority only after replacement verification"
assert_method_sequence "$MF_TASK_BRIDGE_SOURCE" \
    "installLifecycleHooks" \
    '[self installStableLifecycleHooks];' \
    '[self ensureSwitcherDescriptionHookForTrigger:@"service-start"]' \
    'stage=hooks-installed' \
    'self.hookContracts' \
    "TaskBridge must keep stable hook installation separate from the late Switcher probe"
assert_method_contains "$MF_TASK_BRIDGE_SOURCE" \
    "scheduleSwitcherHookRetryWithTrigger:" \
    'MFTaskSwitcherHookStartupMaximumAttempts' \
    "Switcher startup retries must have a fixed per-process budget"
assert_method_contains "$MF_TASK_BRIDGE_SOURCE" \
    "attemptSwitcherDescriptionHookForTrigger:" \
    'self.switcherHookMSHookCalled = YES;' \
    "Switcher replacement publication must consume its one MSHook call"
assert_method_contains "$MF_TASK_BRIDGE_SOURCE" \
    "attemptSwitcherDescriptionHookForTrigger:" \
    'postInstallVerified' \
    "Switcher authority must remain unavailable until the replacement is verified"
assert_method_contains "$MF_SERVICE_SOURCE" \
    "handleSwitcherWindowVisibilityNotification:" \
    '@"switcher-window-notification"' \
    "A real Switcher window event may trigger the bounded late-class probe"
assert_file_excludes "$MF_TASK_BRIDGE_SOURCE" \
    '@"workspace-prepare-before"' \
    "Unrelated workspace transitions must not refresh protected task snapshots"
assert_file_contains "$MF_TASK_BRIDGE_SOURCE" \
    'bridge.protectedSessions = [NSHashTable hashTableWithOptions:' \
    "Task snapshot refresh must track protected sessions without creating another owner"
assert_file_contains "$MF_TASK_BRIDGE_SOURCE" \
    'NSPointerFunctionsWeakMemory' \
    "Protected task snapshot session tracking must not retain the Scene session"
for scene_protection_fragment in \
    'MFTaskSceneProtectionLease' \
    '@property (nonatomic, weak, nullable) id scene' \
    'sceneProtectionLeases' \
    'beginProtectingSceneObject:' \
    'stopProtectingSceneLeaseToken:' \
    'stage=scene-protection-began-v160' \
    'stage=scene-protection-ended-v160' \
    'stage=scene-deactivation-suppressed-v160' \
    'MFTaskSceneIdentifier(scene)' \
    'protectedByAnotherLease' \
    'protectedBySession'
do
    assert_file_contains "$MF_TASK_BRIDGE_SOURCE" \
        "$scene_protection_fragment" \
        "160 exact Scene protection lease is incomplete: $scene_protection_fragment"
done
assert_method_sequence "$MF_TASK_BRIDGE_SOURCE" \
    'beginProtectingSceneObject:' \
    'MFTaskSceneIdentifier(scene)' \
    'self.sceneProtectionLeases[token] = lease' \
    '[self rebuildProtectionIndex]' \
    'stage=scene-protection-began-v160' \
    "160 must publish protection only after exact identity and token storage"
assert_method_sequence "$MF_TASK_BRIDGE_SOURCE" \
    'stopProtectingSceneLeaseToken:' \
    '[self.sceneProtectionLeases removeObjectForKey:token]' \
    'protectedByAnotherLease' \
    'protectedBySession' \
    '[self rebuildProtectionIndex]' \
    "160 must end only its own lease without removing another live protection"
assert_method_contains "$MF_TASK_BRIDGE_SOURCE" \
    "refreshProtectedSessionSnapshotsForTrigger:" \
    'MFTaskPersistSuspendSnapshot(' \
    "Switcher refresh must reuse the ABI-gated snapshot persistence contract"
assert_file_contains "$MF_TASK_BRIDGE_SOURCE" \
    '@"exceptionIsolationEnabled": @YES' \
    "Each snapshot persistence call must expose an isolated exception boundary"
assert_file_excludes "$MF_TASK_BRIDGE_SOURCE" \
    'NSSelectorFromString(@"newSnapshotContext")' \
    "440 (B25): one persist saves one snapshot; the context-keyed second save left a full-screen IOSurface per close in SpringBoard"
assert_file_excludes "$MF_TASK_BRIDGE_SOURCE" \
    'NSSelectorFromString(@"saveSnapshotForSceneHandle:context:completion:")' \
    "440 (B25): the snapshot-context save route must stay removed"
assert_file_sequence "$MF_TASK_BRIDGE_SOURCE" \
    'NSSelectorFromString(@"newSnapshot")' \
    'snapshotExceptionName = exception.name' \
    '@"saveSuspendSnapshot:forSceneHandle:"' \
    'applicationSuspendSaveExceptionName = exception.name' \
    "A rejected snapshot creation must stay inside its own boundary ahead of the suspend save"
assert_file_sequence "$MF_TASK_BRIDGE_SOURCE" \
    '@"saveSuspendSnapshot:forSceneHandle:"' \
    'applicationSuspendSaveExceptionName = exception.name' \
    'NSSelectorFromString(@"saveSuspendSnapshot:")' \
    'handleSuspendSaveExceptionName = exception.name' \
    "A rejected application save must not prevent the handle fallback from running"
assert_method_contains "$MF_TASK_BRIDGE_SOURCE" \
    "refreshProtectedSessionSnapshotsForTrigger:" \
    '@"taskExistenceMutationPerformed": @NO' \
    "A refresh must not create or admit an AppSwitcher task"
assert_method_contains "$MF_TASK_BRIDGE_SOURCE" \
    "refreshProtectedSessionSnapshotsForTrigger:" \
    '@"switcherOrderMutationPerformed": @NO' \
    "A refresh must not reorder AppSwitcher tasks"
assert_method_contains "$MF_SERVICE_SOURCE" \
    "handleSwitcherWindowVisibilityNotification:" \
    '@"switcher-window-became-visible"' \
    "The exact Switcher window must provide a coalesced late snapshot fallback"
assert_file_contains "$MF_ENVIRONMENT_SOURCE" \
    '@"MainTransition"' \
    "Switcher authority must require MainTransition"
assert_file_contains "$MF_ENVIRONMENT_SOURCE" \
    '@"Prepare"' \
    "Switcher authority must publish at Prepare before window visibility"
assert_file_contains "$MF_ENVIRONMENT_SOURCE" \
    '@"app-switcher"' \
    "Switcher authority must recognize the exact active target mode"
assert_file_contains "$MF_ENVIRONMENT_SOURCE" \
    '@"application"' \
    "Ordinary App launches must authoritatively clear stale Switcher windows"
assert_file_contains "$MF_ENVIRONMENT_SOURCE" \
    '@"home-screen"' \
    "Home transitions must authoritatively clear AppSwitcher state"
assert_file_excludes "$MF_SERVICE_SOURCE" 'springboard.lockcomplete' \
    "Lock completion must not close a stable floating presentation"
assert_file_excludes "$MF_SERVICE_SOURCE" 'MFSmallWindowServiceLockCallback' \
    "Lock completion must not retain a hidden close callback"
assert_file_excludes "$MF_SERVICE_SOURCE" 'lock-complete' \
    "LockScreen occlusion must not enter the close transaction"
assert_file_contains "$MF_TASK_BRIDGE_SOURCE" 'reasons = 0;' \
    "Protected scenes must keep clearing transient system-shell deactivation"
assert_file_contains "$MF_ENVIRONMENT_SOURCE" \
    'main-window-scene-unavailable-fail-closed' \
    "An unavailable SpringBoard main scene must not fail open Mini input"
assert_file_excludes "$MF_PRESENTER_SOURCE" \
    "UIWindowLevelAlert - 1.0" \
    "Stable shells must not sit above CoverSheet or Control Center"
assert_method_contains "$MF_PRESENTER_SOURCE" "updateInputOwnership" \
    "self.hostView.userInteractionEnabled = lightweightInput && !self.clientInputSettling;" \
    "Only a settled Lightweight may enable the hosted App input path"
assert_method_contains "$MF_PRESENTER_SOURCE" "updateInputOwnership" \
    "[self updateMiniSystemInputPublication];" \
    "Mini must publish through the single system-global owner"
assert_file_contains "$MF_PRESENTER_HEADER" \
    'relinquishMiniSystemInputOwnership;' \
    "Workspace takeover must be able to synchronously withdraw Mini input"
for forbidden_local_mini_owner in \
    compactInputWindow \
    compactShield \
    compactPanGesture \
    compactSingleTapGesture \
    handleCompactSingleTap \
    handleCompactDrag
do
    assert_file_excludes "$MF_PRESENTER_SOURCE" \
        "$forbidden_local_mini_owner" \
        "Mini must not retain local UIKit input owner: $forbidden_local_mini_owner"
done

# Mini's only input owner is one process-wide custom continuous recognizer.
assert_file_contains "$MF_MINI_RECOGNIZER_HEADER" \
    '+ (instancetype)sharedRecognizer;' \
    "Mini recognizer must be process-wide and unique"
assert_file_contains "$MF_MINI_RECOGNIZER_HEADER" \
    'action:(nullable SEL)action NS_UNAVAILABLE;' \
    "Mini recognizer must forbid additional public instances"
assert_method_contains "$MF_MINI_RECOGNIZER_SOURCE" \
    "ensureSystemRegistrationWithDetails:" \
    "MFRegisterSystemGlobalGestureRecognizer" \
    "Mini recognizer must use the verified system-global registration ABI"
assert_method_contains "$MF_MINI_RECOGNIZER_SOURCE" \
    "ensureSystemRegistrationWithDetails:" \
    "probeAssertionRuntimeContract" \
    "Stable Mini must runtime-probe the verified assertion ABI"
assert_method_contains "$MF_MINI_RECOGNIZER_SOURCE" \
    "ensureSystemRegistrationWithDetails:" \
    "probeLockRuntimeContract" \
    "Stable Mini must fail closed when SpringBoard lock ABI is unavailable"
assert_method_sequence "$MF_MINI_RECOGNIZER_SOURCE" \
    "gestureRecognizer:" \
    "[self target:target admitsPoint:point]" \
    "[self acquireSystemGestureDisableAssertion]" \
    "self.latchedTargetIdentity = target.identity;" \
    "return YES;" \
    "Mini must reject outside starts and acquire before accepting touch-down"
assert_method_sequence "$MF_MINI_RECOGNIZER_SOURCE" \
    "touchesBegan:" \
    "!self.assertionActive" \
    "self.state = UIGestureRecognizerStateBegan;" \
    "[self notifyInteractionHandler];" \
    "}" \
    "Mini must become continuous Began at accepted touch-down"
assert_method_sequence "$MF_MINI_RECOGNIZER_SOURCE" \
    "touchesEnded:" \
    "self.terminalIntent = [self releaseIntentForTouch:touch];" \
    "self.state = UIGestureRecognizerStateEnded;" \
    "[self notifyInteractionHandler];" \
    "[self invalidateSystemGestureDisableAssertion];" \
    "Mini Ended must deliver one intent then release its assertion"
for terminal_method in \
    gestureRecognizerShouldBegin: \
    touchesCancelled: \
    cancelCurrentInteraction \
    reset
do
    assert_method_contains "$MF_MINI_RECOGNIZER_SOURCE" \
        "$terminal_method" \
        "invalidateSystemGestureDisableAssertion" \
        "Mini terminal path must release assertion: $terminal_method"
done
assert_method_contains "$MF_MINI_RECOGNIZER_SOURCE" \
    "withdrawTargetIdentity:" \
    "self.publishedTargetGeneration != generation" \
    "A stale Presenter must not withdraw a newer Mini generation"
assert_method_sequence "$MF_MINI_RECOGNIZER_SOURCE" \
    "invalidateSystemGestureDisableAssertion" \
    "[self.assertionLease invalidateObject:assertion" \
    "if (invalidated)" \
    "[self.assertionLease clearHandle];" \
    'assertionHandleRetainedForRetry' \
    "A failed assertion invalidation must retain its only retry handle"
assert_file_contains "$MF_PRESENTER_SOURCE" \
    'mini-system-input-touch-rejected' \
    "Runtime assertion acquisition failure must reach Presenter fail-close"
assert_file_contains "$MF_PRESENTER_SOURCE" \
    'mini-system-input-contract-invalidated' \
    "Runtime Mini ABI invalidation must reach Presenter fail-close"
assert_file_contains "$MF_MINI_RECOGNIZER_SOURCE" \
    'mini-system-input-touch-occluded' \
    "NC/CC occlusion must use a dedicated non-terminal Mini event"
assert_file_excludes "$MF_PRESENTER_SOURCE" \
    'mini-system-input-touch-occluded' \
    "Temporary system occlusion must not enter Presenter fail-close"
assert_method_sequence "$MF_PRESENTER_SOURCE" \
    "handleMiniSystemInputContractFailureIdentity:" \
    "self.miniSystemInputFailClosed = YES;" \
    "[self relinquishMiniSystemInputOwnership];" \
    "dispatch_async(dispatch_get_main_queue(), ^{" \
    "self.closeRequestHandler();" \
    "An input-owner failure must revoke exactly and route the visible Mini closed"
assert_method_excludes "$MF_PRESENTER_SOURCE" \
    "updateForSceneSize:" \
    "miniSystemInputFailClosed = NO" \
    "Scene-size reconciliation must not re-arm a fail-closed Mini"
assert_method_excludes "$MF_PRESENTER_SOURCE" \
    "updateForSceneSize:" \
    "detachHostViewForRequest" \
    "Display-only workspace reflow must not detach the hosted Scene"
assert_method_excludes "$MF_PRESENTER_SOURCE" \
    "updateForSceneSize:" \
    "requestGeometryUpdate" \
    "Display-only workspace reflow must not mutate client Scene geometry"
assert_method_excludes "$MF_PRESENTER_SOURCE" \
    "reconcileDisplayWorkspaceForReason:" \
    "detachHostViewForRequest" \
    "The event-facing reflow entrypoint must not detach the hosted Scene"
assert_method_excludes "$MF_PRESENTER_SOURCE" \
    "reconcileDisplayWorkspaceForReason:" \
    "requestGeometryUpdate" \
    "The event-facing reflow entrypoint must not request client geometry"
assert_method_contains "$MF_SERVICE_SOURCE" \
    "handleForegroundDisplayStateDidChangeNotification:" \
    "reconcileDisplayWorkspaceForReason:" \
    "Stable foreground display evidence must reach every active Presenter"
assert_method_contains "$MF_PRESENTER_SOURCE" \
    "minimizeHostViewForRequest:" \
    "self.miniSystemInputFailClosed = NO;" \
    "A later explicit Mini transition may retry the verified runtime contract"
assert_method_contains "$MF_SERVICE_SOURCE" \
    "validateFloatingContractForWorker:" \
    '[inputContractDetails[@"satisfied"] boolValue]' \
    "Service stable commits must reject an unverified Presenter input owner"
assert_method_contains "$MF_SERVICE_SOURCE" \
    "validateFloatingContractForWorker:" \
    '[presenter inputContractDiagnosticSnapshot]' \
    "Service must obtain the same real input snapshot used for its decision and diagnostics"

# Stable floating state requires the exact live Scene/host/window binding.
assert_method_contains "$MF_PRESENTER_SOURCE" \
    "surfaceBindingSnapshotForSession:" \
    "expectedHostMatchesPresentationView" \
    "Surface binding must compare the session host with presentationView"
assert_method_contains "$MF_PRESENTER_SOURCE" \
    "surfaceBindingSnapshotForSession:" "shellHostMatchesExpectedHost" \
    "Surface binding must compare the shell host with the session host"
assert_method_contains "$MF_PRESENTER_SOURCE" \
    "surfaceBindingSnapshotForSession:" "hostAttachedToShell" \
    "Surface binding must require the host to remain attached to the shell"
assert_method_contains "$MF_PRESENTER_SOURCE" \
    "surfaceBindingSnapshotForSession:" "hostWindowMatchesOverlay" \
    "Surface binding must require exact overlay-window identity"
assert_method_contains "$MF_PRESENTER_SOURCE" \
    "surfaceBindingSnapshotForSession:" "overlaySceneMatchesHostScene" \
    "Surface binding must require exact UIWindowScene identity"
assert_method_contains "$MF_PRESENTER_SOURCE" \
    "surfaceBindingSnapshotForSession:" "liveSurfaceBindingValid" \
    "Surface binding must publish a verified live result"
for binding_key in \
    sessionPhaseReady \
    expectedHostMatchesPresentationView \
    shellHostMatchesExpectedHost \
    hostAttachedToShell \
    hostWindowMatchesOverlay \
    hostWindowSceneMatchesOverlay \
    liveSurfaceBindingValid
do
    assert_method_contains "$MF_SERVICE_SOURCE" \
        "validateFloatingContractForWorker:" \
        "surfaceBinding[@\"$binding_key\"]" \
        "Service floating validator must consume $binding_key"
done

# WorkspaceFull is valid only for the same indexed, backgrounded session with
# exact identity and an idle Workspace-owned surface lease.
for workspace_fragment in \
    'validateStableRecord:record' \
    'MFSmallWindowSessionPresentationNone' \
    'MFSmallWindowSurfaceOwnerWorkspaceFull' \
    'MFSmallWindowSurfaceTransferPhaseIdle' \
    'context.workspaceFullRetainedSession' \
    'retainedSession == indexedSession' \
    'MFHostedSceneSessionPhaseBackgrounded' \
    'context.coordinator == nil' \
    'context.presenter == nil' \
    'record.coordinator == nil' \
    'record.presenter == nil' \
    'record.sceneToken isEqualToString:retainedSceneToken' \
    'record.handleToken isEqualToString:retainedHandleToken' \
    'record.processToken isEqualToString:retainedProcessToken'
do
    assert_method_contains "$MF_SERVICE_SOURCE" \
        "validateWorkspaceFullContractForWorker:" "$workspace_fragment" \
        "WorkspaceFull validator is missing: $workspace_fragment"
done
assert_method_contains "$MF_SERVICE_SOURCE" \
    "validateWorkspaceFullContractForWorker:" "baseOwnerStable" \
    "WorkspaceFull must be the exact current frontmost Base owner"
assert_method_contains "$MF_SERVICE_SOURCE" \
    "retireWorkspaceFullRecordsExceptBundleIdentifier:" \
    "retireWorkspaceFullRecordToBackgroundTask:" \
    "A new WorkspaceFull owner must retire older Base records"

# The verified device has the exact prioritized-presenter setter but no active
# getter.  A receiver-local shadow may therefore issue a one-use capability,
# while canonical getter evidence remains empty.  Service consumes the shadow
# objects through a separate mode and may never relabel them as read-back data.
assert_file_contains "$MF_PRESENTER_OWNER_OBSERVER_HEADER" \
    'one-use capability' \
    "Presenter-owner observation must document its one-use qualification"
assert_file_contains "$MF_PRESENTER_OWNER_OBSERVER_SOURCE" \
    '"v24@0:8@16"' \
    "Presenter-owner setter hook must require its exact ABI"
assert_file_contains "$MF_PRESENTER_OWNER_OBSERVER_SOURCE" \
    '"@16@0:8"' \
    "Presenter-owner getter metadata must still validate its exact ABI"
assert_file_sequence "$MF_PRESENTER_OWNER_OBSERVER_SOURCE" \
    "originalSetter(owner, selector, newPresenter);" \
    "[observer advanceShadowForOwner:owner" \
    "[observer publishOwner:owner" \
    "selector:selector];" \
    "Presenter-owner hook must call UIKit before recording setter shadow evidence"
for locked_getter_gate in \
    '@"oldPresenterObject": NSNull.null' \
    '@"currentPresenterObject": NSNull.null' \
    '@"prioritizedGetterAvailable": @NO' \
    '@"oldPresenterGetterSucceeded": @NO' \
    '@"currentPresenterGetterSucceeded": @NO' \
    '@"postCurrentMatchesArgument": @NO'
do
    assert_file_contains "$MF_PRESENTER_OWNER_OBSERVER_SOURCE" \
        "$locked_getter_gate" \
        "Setter shadow must not fabricate getter evidence: $locked_getter_gate"
done
for shadow_capability_fragment in \
    '@"setter-shadow-v1"' \
    'shadowCapabilityObject' \
    'shadowOwnerEpochObject' \
    'shadowCapabilitySequence' \
    'consumeAuthoritativeShadowObservation:' \
    'state.capabilityObject = nil;' \
    'state.sequence == sequence' \
    'capabilitySequence != sequence' \
    'runtimeImplementation == state.capabilityHookImplementation'
do
    assert_file_contains "$MF_PRESENTER_OWNER_OBSERVER_SOURCE" \
        "$shadow_capability_fragment" \
        "Setter shadow one-use boundary is missing: $shadow_capability_fragment"
done
for runtime_hook_fragment in \
    'objc_getClassList(NULL, 0)' \
    'MFSceneOwnerHandoffSetterContract(directSetter)' \
    'MFSceneOwnerHandoffActiveGetterContract(effectiveGetter)' \
    'imp_implementationWithBlock(' \
    'MFSceneOwnerHandoffTargetDiagnosticsLimit' \
    'safeCopiedClassCount > runtimeClassCount'
do
    assert_file_contains "$MF_PRESENTER_OWNER_OBSERVER_SOURCE" \
        "$runtime_hook_fragment" \
        "Runtime presenter-owner override coverage is missing: $runtime_hook_fragment"
done
assert_file_contains "$MF_PRESENTER_OWNER_PROBE" \
    'MFSceneOwnerHandoffRuntimeDirectInstanceMethod(' \
    "Runtime presenter-owner read-only probe is missing direct method ownership"
assert_file_excludes "$MF_PRESENTER_OWNER_OBSERVER_SOURCE" \
    'ForwardingPresentationScene' \
    "Runtime presenter-owner coverage must not guess a concrete private class"
for owner_evidence in \
    oldPresenterObject \
    newPresenterObject \
    currentPresenterObject \
    oldPresenterGetterSucceeded \
    currentPresenterGetterSucceeded \
    postCurrentMatchesArgument \
    setterRanOnMainThread
do
    assert_file_contains "$MF_PRESENTER_OWNER_OBSERVER_SOURCE" \
        "@\"$owner_evidence\"" \
        "Presenter-owner observation is missing exact evidence: $owner_evidence"
done
for raw_owner_object in \
    ownerObject \
    oldPresenterObject \
    newPresenterObject \
    currentPresenterObject \
    shadowPreviousPresenterObject \
    shadowNewPresenterObject \
    shadowPreviousPresenterSceneObject \
    shadowOwnerEpochObject \
    shadowCapabilityObject \
    shadowHookTargetClassObject \
    sceneObject \
    ownerSceneObject
do
    assert_file_contains "$MF_PRESENTER_OWNER_OBSERVER_SOURCE" \
        "removeObjectForKey:@\"$raw_owner_object\"" \
        "Presenter-owner history must scrub raw object: $raw_owner_object"
done

for handoff_evidence_fragment in \
    'stage=presenter-handoff-setter-v148' \
    'stage=presenter-handoff-view-v148' \
    'stage=presenter-handoff-followup-v148' \
    'MFSceneOwnerHandoffPresenterEvidenceV148' \
    'MFSceneOwnerHandoffViewEvidenceV148' \
    '@"SBDeviceApplicationSceneViewController"' \
    '@"viewTraversalSkippedByIdentifier"' \
    '[identifier hasPrefix:@"sceneID:"]' \
    'stage=presenter-geometry-v149' \
    'MFSceneOwnerHandoffAffineTransformGetter' \
    '@"firstCandidateLayerAffineTransform"' \
    '@property (nonatomic, weak, nullable) id object' \
    'previousPresenterWeakBox.object' \
    '@[@0.0, @0.05, @0.25, @1.0]' \
    '@"observerOnly": @YES' \
    '@"ownerStateMutated": @NO' \
    '@"argumentsMutated": @NO'
do
    assert_file_contains "$MF_PRESENTER_OWNER_OBSERVER_SOURCE" \
        "$handoff_evidence_fragment" \
        "148 presenter handoff evidence is incomplete: $handoff_evidence_fragment"
done
assert_file_sequence "$MF_PRESENTER_OWNER_OBSERVER_SOURCE" \
    "prePreviousPresenterEvidence =" \
    "originalSetter(owner, selector, newPresenter);" \
    "[observer advanceShadowForOwner:owner" \
    "[observer publishOwner:owner" \
    "148 must capture only read-only pre-state, call UIKit once, then record post-state"
for manager_evidence_fragment in \
    'stage=presentation-manager-handoff-abi-v148' \
    'stage=presentation-manager-handoff-methods-v148' \
    'createPresenterInvoked=0' \
    'ownerSetterInvoked=0' \
    'MFSceneSessionLogPresentationManagerHandoffABIV148('
do
    assert_file_contains "$MF_PROVIDER" "$manager_evidence_fragment" \
        "148 PresentationManager evidence must remain read-only: $manager_evidence_fragment"
done
for final_context_fragment in \
    'stage=presentation-route-decision-v149' \
    'stage=presentation-context-known-v149' \
    'stage=presentation-context-methods-v149' \
    'contentReferenceSize' \
    'preferredContentSize' \
    'containerOrientation' \
    'newGeometrySetterInvoked=0' \
    'presentationViewFrameMutated=0' \
    'clientOrientationMutated=0'
do
    assert_file_contains "$MF_PROVIDER" "$final_context_fragment" \
        "149 final presentation-context evidence is incomplete: $final_context_fragment"
done
for manager_context_fragment in \
    'stage=presentation-manager-default-context-v150' \
    'stage=presentation-manager-route-v150' \
    'stage=presentation-manager-create-result-v150' \
    'defaultPresentationContext' \
    'crossOrientationPresentation' \
    'managerCreatePresenterInvoked=1' \
    'controllerOwnedHostInvoked=0' \
    'fallbackToControllerAllowed=0' \
    'contextMutationScope=%@'
do
    assert_file_contains "$MF_PROVIDER" "$manager_context_fragment" \
        "150 native manager/context evidence is incomplete: $manager_context_fragment"
done
for layer_context_fragment in \
    'stage=presentation-context-host-contract-v151' \
    'stage=presentation-private-class-v151' \
    'stage=presentation-object-abi-v151' \
    'stage=presentation-layer-target-contract-v151' \
    'hostTransformer' \
    'layerPresentationOverrides' \
    'resizesHostedContext' \
    'presentedLayerTypes' \
    '_defaultPresentationContext' \
    'UISceneLayerPresentationContext' \
    'UIMutableSceneLayerPresentationContext' \
    'UISceneWindowLayerPresentationContext' \
    'UIMutableSceneWindowLayerPresentationContext' \
    'UISceneLayerTargetFactory' \
    'UITransformer' \
    'UIMutableTransformer' \
    'createPresenterForLayerTarget:identifier:priority:' \
    'hostTransformerSetterInvoked=0' \
    'layerOverrideBlockInvoked=0' \
    'createForLayerTargetInvoked=0'
do
    assert_file_contains "$MF_PROVIDER" "$layer_context_fragment" \
        "151 transformer/layer-target evidence is incomplete: $layer_context_fragment"
done
for context_lifecycle_fragment in \
    'stage=presenter-layer-context-v152' \
    'stage=scene-layer-context-lifecycle-v152' \
    '@"contextId"' \
    '@"contextID"' \
    '@"sourceContextId"' \
    '@"sourceContextID"' \
    '@"hostContextId"' \
    '@"hostContextID"' \
    '@"sourceContext"' \
    '@"transaction-input"' \
    '@"transaction-completion"' \
    '@"foreground-lifecycle-ready"' \
    '@"floating-presenter-active-hidden"' \
    'targetFactoryInvoked=0' \
    'layerTargetConstructed=0'
do
    if [ "$context_lifecycle_fragment" = 'stage=presenter-layer-context-v152' ]; then
        assert_file_contains "$MF_PRESENTER_OWNER_OBSERVER_SOURCE" \
            "$context_lifecycle_fragment" \
            "152 presenter layer-context evidence is incomplete"
    else
        assert_file_contains "$MF_PROVIDER" "$context_lifecycle_fragment" \
        "152 Scene layer-context evidence is incomplete: $context_lifecycle_fragment"
    fi
done
assert_file_contains "$MF_PRESENTER_OWNER_OBSERVER_SOURCE" \
    'stage=presenter-layer-context-v152' \
    "152 full-screen presenter lifecycle must expose LayerHost Context IDs"
assert_file_contains "$MF_PRESENTER_OWNER_OBSERVER_SOURCE" \
    'MFSceneOwnerHandoffLayerContextEvidenceV152' \
    "152 presenter evidence must use the bounded Context ID reader"
assert_file_contains "$MF_PRESENTER_OWNER_OBSERVER_SOURCE" \
    '@"layerContextEvidence"' \
    "152 presenter snapshots must retain per-LayerHost Context ID evidence"
for forbidden_152_invocation in \
    'NSSelectorFromString(@"targetForExternalSceneID:")' \
    'NSSelectorFromString(@"targetForUIWindow:")'
do
    assert_file_excludes "$MF_PROVIDER" "$forbidden_152_invocation" \
        "152 must not construct a layer target: $forbidden_152_invocation"
done
for target_retention_fragment in \
    'stage=pre-release-layer-target-v153' \
    'MFSceneOwnerHandoffCreateRetainedLayerTargetV153' \
    'targetForContextID:' \
    '@"@20@0:8I16"' \
    'transition isEqualToString:@"assign-presenter"' \
    '[identifier containsString:' \
    'uniqueContextIDs.count != 1' \
    'isfinite(rootBounds.size.width) && isfinite(rootBounds.size.height)' \
    'rootBounds.size.width > 0.0 && rootBounds.size.height > 0.0' \
    'contextId > 0' \
    'MFSceneOwnerHandoffLayerTargetRetentionSecondsV153' \
    'targetFactoryInvoked=%d' \
    'targetRetained=1' \
    'sourcePresenterRetained=0' \
    'layerTargetPresenterInvoked=0'
do
    assert_file_contains "$MF_PRESENTER_OWNER_OBSERVER_SOURCE" \
        "$target_retention_fragment" \
        "153 pre-release layer-target retention boundary is incomplete: $target_retention_fragment"
done
if [ "$(grep -Fc 'NSSelectorFromString(@"targetForContextID:")' "$MF_PRESENTER_OWNER_OBSERVER_SOURCE")" -ne 1 ]; then
    fail "153 must invoke targetForContextID: from exactly one audited call site"
fi
for inactive_presenter_fragment in \
    'stage=pre-release-layer-presenter-v154' \
    'MFSceneOwnerHandoffCreateInactiveLayerPresenterV154' \
    'createPresenterForLayerTarget:identifier:' \
    '@"@32@0:8@16@24"' \
    'meiflow-pre-release-layer-' \
    'MFSceneOwnerHandoffInactivePresenterRetentionSecondsV154' \
    'presenterCreateInvoked=%d' \
    'presenterRetained=1' \
    'presenterActivated=0' \
    'activateInvoked=0' \
    'modifyPresentationContextInvoked=0' \
    'sourcePresenterRetained=0' \
    'exactInvalidateInvoked=%d'
do
    assert_file_contains "$MF_PRESENTER_OWNER_OBSERVER_SOURCE" \
        "$inactive_presenter_fragment" \
        "154 inactive layer-target presenter boundary is incomplete: $inactive_presenter_fragment"
done
if [ "$(grep -Fc 'NSSelectorFromString(@"createPresenterForLayerTarget:identifier:")' "$MF_PRESENTER_OWNER_OBSERVER_SOURCE")" -ne 1 ]; then
    fail "154 must create an inactive layer-target presenter from exactly one audited call site"
fi
for forbidden_154_invocation in \
    'NSSelectorFromString(@"createPresenterForLayerTarget:identifier:priority:")'
do
    assert_file_excludes "$MF_PRESENTER_OWNER_OBSERVER_SOURCE" \
        "$forbidden_154_invocation" \
        "154 must not activate or mutate the inactive presenter: $forbidden_154_invocation"
done
if sed -n '/static id MFSceneOwnerHandoffCreateInactiveLayerPresenterV154(/,/static BOOL MFSceneOwnerHandoffClassNameContains(/p' \
        "$MF_PRESENTER_OWNER_OBSERVER_SOURCE" | \
        grep -Eq 'NSSelectorFromString\(@"activate"\)|NSSelectorFromString\(@"modifyPresentationContext:"\)'; then
    fail "154 presenter creation/cleanup helpers must not activate or modify the presenter"
fi
for scene_layer_match_fragment in \
    'stage=scene-layer-target-match-v157' \
    'MFSceneOwnerHandoffMatchLayerTargetV157' \
    'sel_registerName("matchesLayer:")' \
    '@"B24@0:8@16"' \
    'MFSceneOwnerHandoffLayerHostCandidatesV157' \
    'maximumCandidates = 12' \
    'maximumSceneLayers = 16' \
    'scene, @"layerManager"' \
    'layerManager, @"layers"' \
    'sceneLayer, @"contextID"' \
    'sceneLayer, @"contextId"' \
    'matcherEligible ?' \
    'kind=scene-layer-candidate' \
    'kind=host-correlation' \
    'matchesLayerInvoked=0 matchesLayer=0' \
    'handleMainTransitionPrepareV162:' \
    '@"prepare-sync"' \
    '@"prepare-next-turn"' \
    '@0.01, @0.025, @0.05' \
    '@0.10, @0.25' \
    '@"owner-release-pre"' \
    '@"owner-release-post"' \
    'matchesLayerInvoked=%d' \
    'matchesLayerTrueCount=%lu' \
    'activateInvoked=0' \
    'deactivateInvoked=0' \
    'ownerSetterInvoked=0' \
    'businessMutation=0'
do
    assert_file_contains "$MF_PRESENTER_OWNER_OBSERVER_SOURCE" \
        "$scene_layer_match_fragment" \
        "157 Scene-layer evidence boundary is incomplete: $scene_layer_match_fragment"
done
assert_method_sequence "$MF_PRESENTER_OWNER_OBSERVER_SOURCE" \
    'handleMainTransitionPrepareV162:' \
    'exactHomePrepare' \
    'recordSceneLayerTargetMatchV157ForPresenter:' \
    'dispatch_async(dispatch_get_main_queue()' \
    'dispatch_after(dispatch_time(' \
    "157 must sample synchronously, next-turn, then at bounded delays"
assert_method_excludes "$MF_PRESENTER_OWNER_OBSERVER_SOURCE" \
    'recordSceneLayerTargetMatchV157ForPresenter:' '"activate"' \
    "157 matcher evidence method must not activate a presenter"
assert_method_excludes "$MF_PRESENTER_OWNER_OBSERVER_SOURCE" \
    'recordSceneLayerTargetMatchV157ForPresenter:' '"deactivate"' \
    "157 matcher evidence method must not deactivate a presenter"
assert_method_excludes "$MF_PRESENTER_OWNER_OBSERVER_SOURCE" \
    'recordSceneLayerTargetMatchV157ForPresenter:' \
    'modifyPresentationContext:' \
    "157 matcher evidence method must not modify a presenter"
if sed -n '/for (NSUInteger index = 0; index < hostLayers.count/,/@synchronized (self)/p' \
        "$MF_PRESENTER_OWNER_OBSERVER_SOURCE" | \
        grep -Fq 'MFSceneOwnerHandoffMatchLayerTargetV157'; then
    fail "157 must never pass CALayerHost correlation objects to matchesLayer:"
fi
assert_file_excludes "$MF_PRESENTER_OWNER_OBSERVER_SOURCE" \
    'stage=layer-target-match-v156' \
    "157 must retire the invalid CALayerHost matcher stage"
assert_file_excludes "$MF_PRESENTER_OWNER_OBSERVER_SOURCE" \
    'MFSceneOwnerHandoffSendVoidExactV155' \
    "157 must keep the 155 active-send helper removed"
assert_file_excludes "$MF_PRESENTER_OWNER_OBSERVER_SOURCE" \
    'handleMainTransitionPrepareV155:' \
    "163 must delete the superseded 155 active experiment from production source"
assert_file_contains "$MF_ENVIRONMENT_HEADER" \
    'MFSystemMainTransitionPrepareDidObserveNotification' \
    "157 must reuse the exact-Prepare observation boundary"
assert_file_sequence "$MF_ENVIRONMENT_SOURCE" \
    '@"fromEnvironmentMode"' \
    'MFSystemMainTransitionPrepareDidObserveNotification' \
    'MFSystemAppSwitcherPublishState(' \
    'transitionIdentifier,' \
    "157 Prepare observation must remain independent of AppSwitcher changed-state publication"
for active_handoff_fragment in \
    'stage=active-owner-handoff-v162' \
    'stage=prepare-time-target-v162' \
    'attemptActiveOwnerHandoffV162ForTransitionID:' \
    'earlyContextId' \
    'currentContextId' \
    'contextGenerationChanged' \
    'eligibleLayerCount' \
    'earlyMatcherTrueCount' \
    'selectedBy' \
    'single-current-layer' \
    'early-target-match' \
    'freshMatcherTrueCount == 1' \
    'freshMatchedLayer == currentLayer' \
    'MFSceneOwnerHandoffCreateRetainedLayerTargetV153(' \
    'MFSceneOwnerHandoffCreateInactiveLayerPresenterV154(' \
    'freshTargetInstalled' \
    'earlyPresenterInvalidated' \
    '@"meiflow-pre-release-layer-prepare-%u-%lu"' \
    'freshIdentifierCanonical' \
    'freshIdentifierDistinct' \
    'viewTraversalSkippedByIdentifier=0' \
    'exactIdentity' \
    'uniqueSceneLayerTarget' \
    'sourceHosts.count > 0' \
    'sameNativeBounds' \
    'remaining >= 12.0' \
    'MFSceneOwnerHandoffSendVoidExactV162(' \
    'phase=activate-result' \
    'phase=owner-assignment' \
    'freshOwnerAssignment' \
    'previousPresenter == nil' \
    'newPresenter == retainedPresenter' \
    '@"assign-presenter"' \
    'ownerObject != sourceOwner' \
    'observedScene == expectedScene' \
    'ownerScene == expectedScene' \
    'newRemote && newContext' \
    'activeSceneProtectionLeaseTokenV162' \
    'MFSceneExecutionLease' \
    'MFScenePresentationLease' \
    'MFSceneSurfaceHandoff' \
    'publishHandoff:' \
    'sceneProtectionActive' \
    'phase=scene-protection-began' \
    'phase=source-owner-release-observed' \
    '@"post-activate-0.25"' \
    '@"post-activate-1.00"' \
    '@"post-activate-3.00"' \
    '@"post-activate-10.00"' \
    '@"owner-assignment-timeout"' \
    '@"source-context-host-missing"' \
    '@"source-owner-release-timeout"' \
    'cleanupActiveOwnerV162ForGeneration:' \
    '"deactivate"' \
    'modifyPresentationContextInvoked=0' \
    'hostRevealed=0'
do
    assert_file_contains "$MF_PRESENTER_OWNER_OBSERVER_SOURCE" \
        "$active_handoff_fragment" \
        "163 prepare-time target/owner/execution boundary is incomplete: $active_handoff_fragment"
done
for lease_fragment in \
    'beginProtectingSceneObject:' \
    'stopProtectingSceneLeaseToken:' \
    'sceneIdentifier' \
    'invalidateWithReason:'
do
    assert_file_contains "$MF_SCENE_EXECUTION_LEASE_SOURCE" \
        "$lease_fragment" \
        "163 execution lease boundary is incomplete: $lease_fragment"
done
for lease_fragment in \
    'presentationView' \
    '"deactivate"' \
    '"invalidate"' \
    'strcmp(types, "v16@0:8")'
do
    assert_file_contains "$MF_SCENE_PRESENTATION_LEASE_SOURCE" \
        "$lease_fragment" \
        "163 presentation lease boundary is incomplete: $lease_fragment"
done
assert_file_sequence "$MF_SCENE_HANDOFF_SOURCE" \
    'closeWithReason:' \
    'invalidateWithReason:' \
    'NSError *presentationError' \
    'invalidateWithError:' \
    "163 close must end execution protection before presenter teardown"
assert_file_contains "$MF_SCENE_HANDOFF_REGISTRY_SOURCE" \
    'claimHandoffForScene:' \
    "163 handoff registry must expose exact-Scene one-shot claiming"
assert_file_contains "$MF_SCENE_HANDOFF_REGISTRY_SOURCE" \
    'hasPendingClaimForScene:' \
    "163 handoff registry must expose consumer-first admission"
assert_method_sequence "$MF_PRESENTER_OWNER_OBSERVER_SOURCE" \
    'attemptActiveOwnerHandoffV162ForTransitionID:' \
    'hasPendingClaimForScene:sourceScene' \
    'reason=no-exact-scene-consumer' \
    'return;' \
    'MFSceneOwnerHandoffCreateRetainedLayerTargetV153(' \
    "163 must reject ordinary Home transitions before target creation"
assert_file_contains "$MF_SCENE_SURFACE_CONTAINER_SOURCE" \
    'presentationView.center = CGPointMake(' \
    "163 Surface container must center the native presentation without a transform"
assert_file_excludes "$MF_SCENE_SURFACE_CONTAINER_SOURCE" \
    'presentationView.transform =' \
    "163 Surface container must never overwrite the native presentation transform"
assert_file_contains "$MF_SCENE_SURFACE_CONTAINER_SOURCE" \
    'MFSceneSurfaceTransformIsExactQuarterTurn' \
    "165 orientation normalization must admit only an exact quarter turn"
assert_file_contains "$MF_SCENE_SURFACE_CONTAINER_SOURCE" \
    'CGAffineTransformInvert(self.presentationTransform)' \
    "165 must derive normalization from the observed transform, not a guessed direction"
assert_file_contains "$MF_SCENE_SURFACE_CONTAINER_SOURCE" \
    '[normalizationView addSubview:presentationView]' \
    "165 must normalize through an outer wrapper without mutating the system View"
assert_file_contains "$MF_SCENE_HANDOFF_SESSION_SOURCE" \
    'surfaceContainer.orientationNormalizationSupported' \
    "165 session readiness must fail closed on an unsupported presentation transform"
assert_file_contains "$MF_SCENE_HANDOFF_PROVIDER_SOURCE" \
    'claimHandoffForScene:self.expectedScene' \
    "163 handoff provider must wait only for the exact expected Scene"
assert_file_contains "$MF_SCENE_HANDOFF_PROVIDER_SOURCE" \
    'legacyFallback=0' \
    "163 handoff provider must not fall back to the legacy presenter route"
assert_file_contains "$MF_SCENE_HANDOFF_SESSION_SOURCE" \
    'MFSceneSurfaceContainerView' \
    "163 hosted session must expose the transform-preserving Surface container"
assert_file_excludes "$MF_PROVIDER" \
    'prepareTransitionHandoffSessionForRequest:' \
    "the legacy iOS17 provider must not own the 163 transition handoff"
assert_file_contains "$MF_SERVICE_SOURCE" \
    'MFSmallWindowSurfaceLeaseAcquireTarget(' \
    "Service must record target acquisition before source release"
assert_file_contains "$MF_SERVICE_SOURCE" \
    'MFSmallWindowSurfaceLeaseCanStageTarget(' \
    "Service open admission must use the SurfaceLease staging contract"
assert_file_excludes "$MF_SERVICE_SOURCE" \
    'BOOL surfaceTransferPrepared =' \
    "Service must not collapse source-less staging into Prepared-only admission"
assert_file_contains "$MF_SERVICE_SOURCE" \
    'MFSmallWindowSurfaceTransferPhaseTargetAcquired' \
    "Service must admit source release only after target acquisition"
assert_file_contains "$MF_SCENE_HANDOFF_SOURCE" \
    'observeSourceOwnerReleaseForScene:' \
    "165 Handoff must own exact source-owner release state"
assert_file_contains "$MF_PRESENTER_OWNER_OBSERVER_SOURCE" \
    'businessHandoffNotified' \
    "165 owner-setter evidence must notify the claimed business Handoff"
assert_method_sequence "$MF_SERVICE_SOURCE" \
    'pollBootstrapUnderlayRestorationForBundleIdentifier:' \
    'activeSession.sourceOwnerReleaseObserved' \
    'sourceReleaseAuthority = makeBeforeBreak' \
    '@"exact-handoff-owner-setter"' \
    'MFSmallWindowSurfaceLeaseReleaseSource(' \
    "165 make-before-break release must use exact Handoff authority"
assert_method_sequence "$MF_SERVICE_SOURCE" \
    'pollBootstrapUnderlayRestorationForBundleIdentifier:' \
    'if (!makeBeforeBreak)' \
    'MFSmallWindowSurfaceLeaseReleaseSource(' \
    'MFSmallWindowSurfaceLeaseCancelTransfer(' \
    'bootstrap-underlay-owner-release-timeout' \
    "165 timeout must not fake source release on make-before-break"
assert_file_contains "$MF_SURFACE_LEASE_SOURCE" \
    'MFSmallWindowSurfaceCommitDispositionWaitForSourceRelease' \
    "164 SurfaceLease must classify the make-before-break wait"
assert_method_sequence "$MF_SERVICE_SOURCE" \
    'waitForSurfaceForCoordinator:' \
    'MFSmallWindowSurfaceLeaseCommitDisposition(' \
    'MFSmallWindowSurfaceCommitDispositionWaitForSourceRelease' \
    'floating-surface-awaiting-source-release' \
    'MFSmallWindowSurfaceLeaseCommitTarget(' \
    "164 must wait for source release before committing the ready Surface"
assert_method_sequence "$MF_PRESENTER_OWNER_OBSERVER_SOURCE" \
    'hasClaimedActiveSceneSurfaceHandoffV164ForScene:' \
    'activeSceneSurfaceHandoffV163' \
    'handoff.claimed' \
    '!handoff.closed' \
    'handoff.presentationLease.scene == scene' \
    "164 claimed-handoff guard must match exact Scene ownership"
assert_method_contains "$MF_PRESENTER_OWNER_OBSERVER_SOURCE" \
    'maybeCreateRetainedLayerTargetV153ForObservation:' \
    'hasClaimedActiveSceneSurfaceHandoffV164ForScene:' \
    "164 target seeding must not replace a claimed Handoff"
assert_method_contains "$MF_PRESENTER_OWNER_OBSERVER_SOURCE" \
    'maybeCreateInactiveLayerPresenterV154ForObservation:' \
    'business-session-owns-exact-scene-handoff' \
    "164 inactive Presenter seeding must not clean a claimed Handoff"
assert_method_sequence "$MF_PRESENTER_OWNER_OBSERVER_SOURCE" \
    'attemptActiveOwnerHandoffV162ForTransitionID:' \
    'earlyMatcherTrueCount' \
    'currentContextId' \
    'MFSceneOwnerHandoffCreateRetainedLayerTargetV153(' \
    'freshMatcherTrueCount == 1' \
    'MFSceneOwnerHandoffCreateInactiveLayerPresenterV154(' \
    'gatePassed = stateCurrent' \
    'freshTargetInstalled' \
    'activeOwnerAttemptedGenerationV162 = freshGeneration' \
    'MFSceneOwnerHandoffSendVoidExactV162(' \
    'phase=activate-result' \
    "161 must install one prepare-time fresh target before one activate"
if [ "$(sed -n '/^- (void)attemptActiveOwnerHandoffV162ForTransitionID:/,/^- (void)observeActiveOwnerSetterV162:/p' \
        "$MF_PRESENTER_OWNER_OBSERVER_SOURCE" | grep -Fc '"activate",')" -ne 1 ]; then
    fail "161 must send activate from exactly one audited call site"
fi
assert_method_sequence "$MF_PRESENTER_OWNER_OBSERVER_SOURCE" \
    'sampleActiveOwnerV162WithPhase:' \
    '@"post-activate-0.25"' \
    '!currentOwner || !sceneProtectionActive' \
    '!remote || !contextPresent' \
    'cleanupActiveOwnerV162ForGeneration:' \
    '@"source-context-host-missing"' \
    "161 must fail closed by +0.25s without target owner and source Context Host"
assert_method_sequence "$MF_PRESENTER_OWNER_OBSERVER_SOURCE" \
    'sampleActiveOwnerV162WithPhase:' \
    '@"post-activate-3.00"' \
    '!sourceOwnerReleased' \
    'cleanupActiveOwnerV162ForGeneration:' \
    '@"source-owner-release-timeout"' \
    "161 must require the full-screen source owner to release after target overlap is live"
assert_method_sequence "$MF_PRESENTER_OWNER_OBSERVER_SOURCE" \
    'cleanupActiveOwnerV162ForGeneration:' \
    'stopProtectingSceneLeaseToken:' \
    'MFSceneOwnerHandoffSendVoidExactV162(' \
    '"deactivate"' \
    'MFSceneOwnerHandoffInvalidateInactivePresenterV154(' \
    'phase=cleanup' \
    "160 cleanup must end Scene protection before deactivating and invalidating the presenter"
if sed -n '/^- (void)attemptActiveOwnerHandoffV162ForTransitionID:/,/^- (void)cleanupActiveOwnerV162ForGeneration:/p' \
        "$MF_PRESENTER_OWNER_OBSERVER_SOURCE" | \
        grep -Fq 'modifyPresentationContext:'; then
    fail "161 active overlap must not call modifyPresentationContext:"
fi
assert_method_excludes "$MF_PRESENTER_OWNER_OBSERVER_SOURCE" \
    'observeActiveOwnerSetterV162:' '@"replace-presenter"' \
    "161 must keep the verified fresh assignment and not restore replace-presenter fallback"
assert_method_excludes "$MF_PRESENTER_OWNER_OBSERVER_SOURCE" \
    'attemptActiveOwnerHandoffV162ForTransitionID:' \
    '@"meiflow-prepare-layer-' \
    "162 must remove the unrecognized fresh identifier prefix"
assert_method_excludes "$MF_PRESENTER_OWNER_OBSERVER_SOURCE" \
    'observeActiveOwnerSetterV162:' 'NSClassFromString(@"FBUpdateSceneTransaction")' \
    "161 must isolate TaskBridge protection without adding the heavier Scene update transaction"
assert_method_excludes "$MF_PRESENTER_OWNER_OBSERVER_SOURCE" \
    'observeActiveOwnerSetterV162:' 'attachHostView:' \
    "161 must not attach or reveal a business shell"
for forbidden_151_invocation in \
    'NSSelectorFromString(@"setHostTransformer:")' \
    'NSSelectorFromString(@"modifyLayerPresentationOverrideContextForLayerTarget:block:")' \
    'NSSelectorFromString(@"createPresenterForLayerTarget:identifier:")' \
    'NSSelectorFromString(@"createPresenterForLayerTarget:identifier:priority:")'
do
    assert_file_excludes "$MF_PROVIDER" "$forbidden_151_invocation" \
        "151 must remain getter/metadata-only: $forbidden_151_invocation"
done
assert_method_sequence "$MF_PROVIDER" \
    'finishReadyScene:' \
    'stage=presentation-route-decision-v149' \
    'MFSceneSessionLogPresentationManagerHandoffABIV148(' \
    'MFSceneSessionCreatePresenterHostView(' \
    '&presentationManager' \
    "150 must route the exact Scene into one system PresentationManager transaction"
# 2026-11-25 audit F17: the rejected Controller route and its ABI log are gone
# (they were kept as uncalled definitions since 150).
if grep -Fq 'MFSceneSessionCreateControllerOwnedHostView' "$MF_PROVIDER"; then
    fail "the rejected Controller helper must stay removed"
fi
if grep -Fq 'MFSceneSessionLogSceneViewControllerABIV147' "$MF_PROVIDER"; then
    fail "the rejected Controller ABI path must stay removed"
fi
assert_file_excludes "$MF_PROVIDER" \
    'useNativeCrossOrientationManager' \
    "150 must remove the misleading cross-orientation Controller route name"
if sed -n '/static void MFSceneSessionLogPresentationContextV149(/,/static BOOL MFSceneSessionGeometrySnapshotMatchesFrame(/p' \
        "$MF_PROVIDER" | grep -Fq 'MFSceneSessionSetInteger'; then
    fail "149 context evidence helper must not invoke any geometry or orientation setter"
fi

# Service may act only on the exact shadow previous presenter and exact
# Scene/Handle/process
# identity of one typed Floating/Idle owner.  A route or bundle-name match alone
# is not sufficient owner evidence.
for observer_gate in \
    shadowAuthorityCandidate \
    shadowContinuityValidBefore \
    shadowSceneObjectsExact \
    shadowTargetIntegrityValid \
    shadowInvocationContinuitySafe \
    setterRanOnMainThread
do
    assert_method_contains "$MF_SERVICE_SOURCE" \
        "handleScenePresenterOwnerObservation:" \
        "observation[@\"$observer_gate\"]" \
        "Service takeover admission must consume observer gate: $observer_gate"
done
assert_method_contains "$MF_SERVICE_SOURCE" \
    "handleScenePresenterOwnerObservation:" \
    '@"setter-shadow-faked-getter-evidence"' \
    "Service must reject any setter event that pretends to be getter evidence"
assert_file_contains "$MF_COMPOSITION_SOURCE" \
    'presenter-owner-observer stage=installed diagnostics=' \
    "Presenter-owner ABI/install state must be visible in production logs"
assert_method_contains "$MF_SERVICE_SOURCE" \
    "handleScenePresenterOwnerObservation:" \
    'stage=takeover-admission-rejected reasons=' \
    "Rejected presenter-owner evidence must expose a bounded reason code"
for exact_takeover_fragment in \
    'sessionPresenter == oldPresenter' \
    'presenterScene == sessionScene' \
    'ownerScene == sessionScene' \
    'shadowPreviousScene == sessionScene' \
    'MFSmallWindowValidateIdentity(expectedIdentity, observedIdentity)' \
    'identityResult.valid' \
    'MFSmallWindowSurfaceLeaseIsValid([context surfaceLeasePointer])' \
    'MFSmallWindowSurfaceOwnerMeiFlowFloating' \
    'MFSmallWindowSurfaceTransferPhaseIdle' \
    'validateFloatingContractForWorker:worker'
do
    assert_method_contains "$MF_SERVICE_SOURCE" \
        "handleScenePresenterOwnerObservation:" "$exact_takeover_fragment" \
        "External takeover exact-source gate is missing: $exact_takeover_fragment"
done
assert_method_sequence "$MF_SERVICE_SOURCE" \
    "handleScenePresenterOwnerObservation:" \
    "BOOL authoritativeOwnerLoss = exactObjectGraph && floatingRole &&" \
    "BOOL sourceContractValid =" \
    "allowAuthoritativeSurfaceLoss:setterShadowMode" \
    "[self beginExternalPresenterTakeoverForWorker:worker" \
    "Setter shadow must require a settled typed source and only admit authoritative post-setter surface loss"
assert_method_contains "$MF_SERVICE_SOURCE" \
    "handleScenePresenterOwnerObservation:" \
    "requireSettled:setterShadowMode" \
    "Setter shadow must retain the settled Registry/context contract"

# Admission is revalidated inside the mutating method. The exact old, new and
# post-setter current presenters must still belong to the same Scene and exact
# session/request/lease identity; a late or ABA observation mutates nothing.
for takeover_revalidation_fragment in \
    'observedOldPresenter == expectedPresenter' \
    'observedPreviousScene == expectedScene' \
    'observedOldPresenter != observedNewPresenter' \
    'observedScene == expectedScene' \
    'observedOwnerScene == nil || observedOwnerScene == expectedScene' \
    'record.sceneToken isEqualToString:expectedSceneToken' \
    'record.handleToken isEqualToString:expectedHandleToken' \
    'record.processToken isEqualToString:expectedProcessToken' \
    'expectedRequest.bundleIdentifier isEqualToString:bundleIdentifier' \
    'context.surfaceLeaseBundleIdentifier isEqualToString:' \
    'external-presenter-takeover-revalidation-rejected' \
    'sourceContractValid' \
    'failClosedWithoutMutation'
do
    assert_method_contains "$MF_SERVICE_SOURCE" \
        "beginExternalPresenterTakeoverForWorker:" \
        "$takeover_revalidation_fragment" \
        "External takeover mutation gate is missing: $takeover_revalidation_fragment"
done

# The capability is consumed only after every source gate and immediately
# before the first record/router mutation. Replay or a later setter is rejected
# without touching presentation state.
assert_method_sequence "$MF_SERVICE_SOURCE" \
    "beginExternalPresenterTakeoverForWorker:" \
    "BOOL sourceContractValid =" \
    "allowAuthoritativeSurfaceLoss:setterShadowMode" \
    "consumeAuthoritativeShadowObservation:observation" \
    "record.transitionInFlight = YES;" \
    "Setter capability must be consumed after validation and before mutation"
assert_method_contains "$MF_SERVICE_SOURCE" \
    "beginExternalPresenterTakeoverForWorker:" \
    '@"setter-shadow-aba-revalidation-rejected"' \
    "Capability replay or ABA must still fail without mutation"

for authoritative_surface_loss_fragment in \
    'allowAuthoritativeSurfaceLoss' \
    'BOOL authoritativeSurfaceLossAccepted = requireSettled &&' \
    'allowAuthoritativeSurfaceLoss && structuralBindingValid &&' \
    '!liveSurfaceBindingValid;' \
    '(liveSurfaceBindingValid ||' \
    'authoritativeSurfaceLossAccepted)' \
    '@"authoritativeSurfaceLossAccepted"'
do
    assert_method_contains "$MF_SERVICE_SOURCE" \
        "validateFloatingContractForWorker:" \
        "$authoritative_surface_loss_fragment" \
        "Authoritative owner loss must preserve structural binding gates while allowing the old live surface to be gone: $authoritative_surface_loss_fragment"
done

# Once the exact floating presenter has lost priority, Mini input publication is
# withdrawn before the shell/provider cleanup.  The new private owner is still
# unclassified here, so the fail-closed path must never fabricate WorkspaceFull.
assert_method_sequence "$MF_SERVICE_SOURCE" \
    "beginExternalPresenterTakeoverForWorker:" \
    "[[MFSceneTaskLifecycleBridge sharedBridge]" \
    '@"external-presenter-takeover-detaching"' \
    "[presenter relinquishMiniSystemInputOwnership];" \
    "[coordinator closeAfterWorkspaceCommitWithCompletion:" \
    "External takeover must withdraw Mini input immediately before committed cleanup"
assert_method_sequence "$MF_COORDINATOR_SOURCE" \
    "closeAfterWorkspaceCommitWithCompletion:" \
    "dispatch_block_t transfer=^{" \
    "[session relinquishFloatingPresenterAfterWorkspaceCommitWithCompletion:finishRelease];" \
    "[sourcePresenter detachHostViewForRequest:request];" \
    "self.hostViewPresented=NO;self.hostView=nil;" \
    "[sourcePresenter performWorkspaceVisualTransfer:transfer];" \
    "351 must release native presentation before detaching in one synchronous visual transfer; host bookkeeping is clear before the API returns"
assert_method_sequence "$MF_SERVICE_SOURCE" \
    "beginExternalPresenterTakeoverForWorker:" \
    "[coordinator closeAfterWorkspaceCommitWithCompletion:" \
    "presenter.presentationMode ==" \
    "presenter.inputContract == MFSmallWindowShellInputContractNone;" \
    'external-presenter-synchronous-detach-verified' \
    "Service must verify Detached/None immediately after Coordinator returns"
assert_method_region_excludes "$MF_SERVICE_SOURCE" \
    "beginExternalPresenterTakeoverForWorker:" \
    "[presenter relinquishMiniSystemInputOwnership];" \
    "[coordinator closeAfterWorkspaceCommitWithCompletion:" \
    "[presenter detachHostViewForRequest:expectedRequest];" \
    "Service must not pre-detach behind Coordinator's host bookkeeping"
assert_method_sequence "$MF_SERVICE_SOURCE" \
    "beginExternalPresenterTakeoverForWorker:" \
    "if (!shellDetachedVerified) {" \
    "emergencyDetachAttempted = YES;" \
    "[presenter detachHostViewForRequest:expectedRequest];" \
    "shellDetachedVerified =" \
    "Service may retry detach only when the synchronous Coordinator boundary was not observed"
assert_method_contains "$MF_SERVICE_SOURCE" \
    "beginExternalPresenterTakeoverForWorker:" \
    "MFSmallWindowSurfaceOwnerNone" \
    "Unknown external owner must fail closed with no claimed surface owner"
assert_method_contains "$MF_SERVICE_SOURCE" \
    "beginExternalPresenterTakeoverForWorker:" \
    '@"workspaceClassificationPerformed": @NO' \
    "Unknown external owner must remain explicitly unclassified"
assert_method_contains "$MF_SERVICE_SOURCE" \
    "beginExternalPresenterTakeoverForWorker:" \
    '@"workspaceFullClaimed": @NO' \
    "Unknown external owner must explicitly decline WorkspaceFull"
assert_method_excludes "$MF_SERVICE_SOURCE" \
    "beginExternalPresenterTakeoverForWorker:" \
    "MFSmallWindowSurfaceOwnerWorkspaceFull" \
    "Unknown external owner must never fabricate a WorkspaceFull SurfaceLease"
assert_method_excludes "$MF_SERVICE_SOURCE" \
    "beginExternalPresenterTakeoverForWorker:" \
    "workspaceFullRetained = YES" \
    "Unknown external owner must never fabricate retained WorkspaceFull state"

# Every delayed callback family that can touch a floating shell/owner is
# invalidated before cleanup. Completion may terminalize only while the exact
# invalidated generations are still current.
for takeover_generation_fragment in \
    'advanceCallbackGeneration' \
    'context.surfaceLeaseGeneration += 1;' \
    'context.surfaceReadinessGeneration += 1;' \
    'context.surfaceTimelineGeneration += 1;' \
    'context.ownerResolutionGeneration += 1;' \
    'context.underlayHandoffGeneration += 1;' \
    'context.workspaceOpenGeneration += 1;' \
    'context.workspaceHandoffGeneration += 1;' \
    'context.closeOwnerGeneration += 1;' \
    'context.callbackGeneration == takeoverCallbackGeneration' \
    'context.surfaceLeaseGeneration ==' \
    'context.workspaceOpenGeneration ==' \
    'context.closeOwnerGeneration == takeoverCloseOwnerGeneration'
do
    assert_method_contains "$MF_SERVICE_SOURCE" \
        "beginExternalPresenterTakeoverForWorker:" \
        "$takeover_generation_fragment" \
        "External takeover does not invalidate/bind generation: $takeover_generation_fragment"
done

# External cleanup may run beside an unrelated bundle's serialized router
# transaction.  Remove this worker mapping before its terminal callback, and
# finish a router only when this takeover itself acquired the exact bundle lock.
assert_method_sequence "$MF_SERVICE_SOURCE" \
    "beginExternalPresenterTakeoverForWorker:" \
    "BOOL routerWasIdle = !self.admissionController.transitionInFlight;" \
    "BOOL preemptsSameBundleRouter = self.admissionController.transitionInFlight" \
    "NSUInteger ownedRouterGeneration = 0;" \
    "if (routerWasIdle || preemptsSameBundleRouter) {" \
    "self.admissionController.transitionBundleIdentifier = bundleIdentifier;" \
    "self.admissionController.transitionGeneration += 1;" \
    "self.admissionController.transitionRequiresGeneration = YES;" \
    "ownedRouterGeneration = self.admissionController.transitionGeneration;" \
    "record.transitionInFlight = YES;" \
    "An external takeover must not overwrite another bundle's router owner"
assert_method_sequence "$MF_SERVICE_SOURCE" \
    "beginExternalPresenterTakeoverForWorker:" \
    "[self.routingComponent.sessionRegistry removeRecord:record" \
    "record.coordinator = nil;" \
    "record.presenter = nil;" \
    "[self.routingComponent detachWorkerForBundleIdentifier:bundleIdentifier];" \
    "External takeover must terminally sever Registry coordinator/presenter ownership"
assert_method_sequence "$MF_SERVICE_SOURCE" \
    "beginExternalPresenterTakeoverForWorker:" \
    "[self.routingComponent.sessionRegistry removeRecord:record" \
    "[self.routingComponent detachWorkerForBundleIdentifier:bundleIdentifier];" \
    '@"external-prioritized-presenter-takeover-detached"' \
    "if (ownedRouterGeneration > 0 &&" \
    "External takeover must remove its record and worker before terminal delivery"
assert_method_sequence "$MF_SERVICE_SOURCE" \
    "beginExternalPresenterTakeoverForWorker:" \
    '@"external-prioritized-presenter-takeover-detached"' \
    "if (ownedRouterGeneration > 0 &&" \
    "self.admissionController.transitionGeneration == ownedRouterGeneration)" \
    "expectedGeneration:" \
    "External takeover may release only its exact router generation"
assert_method_contains "$MF_SERVICE_SOURCE" \
    "beginExternalPresenterTakeoverForWorker:" \
    "[self.admissionController.transitionBundleIdentifier isEqualToString:" \
    "External takeover may finish only its exact router bundle"
assert_method_excludes "$MF_SERVICE_SOURCE" \
    "beginExternalPresenterTakeoverForWorker:" \
    "self.admissionController.transitionBundleIdentifier ?: bundleIdentifier" \
    "External takeover must not fall back to another bundle's router owner"

# Close binds Scene, Handle and process once before the private system
# background transaction; completion may never rewrite the expectation.
assert_method_sequence "$MF_SERVICE_SOURCE" \
    "beginKeepAliveCloseForCoordinator:" \
    "NSString *expectedProcessToken =" \
    "[coordinator closePreservingApplicationTaskWithCompletion:" \
    "BOOL retainedIdentityExact =" \
    "if (exactIdentity && (systemBackgroundCommitted || workspaceRetained))" \
    "Keepalive close must carry one immutable process identity through the system background commit"
assert_method_excludes "$MF_SERVICE_SOURCE" \
    "beginKeepAliveCloseForCoordinator:" \
    "pollKeepAliveCloseForSession:" \
    "Keepalive close must not delegate completion to a recurring owner poll"
assert_method_region_excludes "$MF_BUNDLE_SESSION_SOURCE" \
    "closeActiveWindowWithReason:" \
    "self.context.ownerResolutionInFlight = NO;" \
    "MFSmallWindowCoordinator *coordinator = self.context.coordinator;" \
    "self.context.activeHostRevealed = NO;" \
    "Close admission must not erase the live-host fact before keepalive rollback validation"

# A private Workspace open is not allowed to hold the global router forever,
# and a hot-existing Scene may not change identity between owner resolution
# and the stable floating commit.
assert_method_contains "$MF_SERVICE_SOURCE" \
    "restoreFullscreenAfterFloatingOpenFailureForBundleIdentifier:" \
    'workspace-open-call-deadline-exceeded' \
    "Rollback Workspace open must have a generation-bound deadline"
assert_method_contains "$MF_SERVICE_SOURCE" \
    "waitForSurfaceForCoordinator:" \
    'floating-owner-identity-drift-rejected' \
    "Floating commit must reject Scene/Handle/process identity drift"
assert_method_contains "$MF_SERVICE_SOURCE" \
    "handleSceneHandle:" \
    "exactObjectPairDestroyed" \
    "Scene destruction must match the Scene and Handle as one pair"
assert_method_contains "$MF_SERVICE_SOURCE" \
    "closeNativeRoutingState:" \
    'current[@"context"]' \
    "Native return close must retain exact context identity in addition to token validation"

# Void transaction callbacks cannot report rejection.  Restore a typed stable
# geometry before yielding control so a rejected request cannot leave a
# draggable pseudo-state on screen.
assert_method_sequence "$MF_PRESENTER_SOURCE" "handleSystemMiniGesture:" \
    "if (intent == MFSystemMiniGestureIntentClose)" \
    "self.shellView.center = MFSmallWindowViewPointForPhysicalPoint(self.overlayWindow.rootViewController.view,self.compactDragStartCenter);" \
    "[self emitInteractionEvent:self.lastInteraction details:@{" \
    "self.closeRequestHandler();" \
    "Mini close must snap to its valid anchor before the void callback"
assert_method_sequence "$MF_PRESENTER_SOURCE" "handleSystemMiniGesture:" \
    "if ((hideLeft || hideRight)" \
    "self.compactCenter = [self compactCenterForLeft:hideLeft" \
    "self.shellView.center = self.compactCenter;" \
    "self.hideAtEdgeRequestHandler();" \
    "Mini edge-hide must snap to its valid anchor before the void callback"
assert_method_sequence "$MF_PRESENTER_SOURCE" "handleSystemMiniGesture:" \
    "if (intent == MFSystemMiniGestureIntentRestoreLightweight)" \
    "self.compactCenter = [self compactCenterForLeft:self.compactOnLeft" \
    "self.shellView.center = self.compactCenter;" \
    "self.restoreRequestHandler();" \
    "Mini tap must restore Lightweight only after the legal Mini snap"

assert_method_sequence "$MF_PRESENTER_SOURCE" "handleSystemMiniGesture:" \
    "self.compactDragStartCenter.x + translation.x" \
    "self.compactDragStartCenter.y + translation.y" \
    "preferredPhysicalY:releasedCenter.y" \
    "[self persistGeometry];" \
    "Mini drag must follow both axes and persist the snapped vertical position"
assert_file_excludes "$MF_MINI_RECOGNIZER_SOURCE" \
    "MIN(0.0, self.displayTranslation.y * 0.28)" \
    "Mini recognizer must not compress or reject downward movement"
assert_method_sequence "$MF_PRESENTER_SOURCE" "handleEdgeHiddenDrag:" \
    "if (committed && self.restoreMinimizedRequestHandler != nil)" \
    "self.edgeHiddenControl.center = MFSmallWindowViewPointForPhysicalPoint(self.overlayWindow.rootViewController.view,self.edgeHiddenDragStartCenter);" \
    "self.lastInteraction = @\"edge-hidden-inward-drag-restore-mini\";" \
    "self.restoreMinimizedRequestHandler();" \
    "EdgeHidden restore must snap the capsule before the void callback"

# White-bar close commits its visual result synchronously. Background failure
# is terminal and may not restore an empty Shell or publish retained provenance.
assert_method_sequence "$MF_SERVICE_SOURCE" \
    "beginKeepAliveCloseForCoordinator:" \
    '@"closed-system-background-failed-after-visual-detach"' \
    '@"visualShellDetachedSynchronously": @YES' \
    '@"retainedProvenancePublished": @NO' \
    'terminal:YES];' \
    "Background failure after visual close must fail closed without a black Shell"
assert_method_sequence "$MF_COORDINATOR_SOURCE" \
    "closePreservingApplicationTaskWithCompletion:" \
    "[self.presenter detachHostViewForRequest:request];" \
    "self.hostViewPresented = NO;" \
    "self.activeRequest = nil;" \
    "[session preserveApplicationTaskWithCompletion:" \
    "Visual close must detach before the asynchronous background transaction"

# Keepalive selection is owned by the actual floating state and SurfaceLease,
# not by a whitelist of close reasons.  Router reasons may choose which record
# to close, but may not choose whether that record's App task survives.
assert_method_sequence "$MF_BUNDLE_SESSION_SOURCE" "closeActiveWindowWithReason:" \
    "BOOL floatingPresentationState =" \
    "BOOL keepApplicationTask =" \
    "coordinator.activeSession != nil" \
    "MFSmallWindowSurfaceLeaseIsValid(" \
    "Keepalive selection must start from floating state and a valid lease"
assert_method_sequence "$MF_BUNDLE_SESSION_SOURCE" "closeActiveWindowWithReason:" \
    "BOOL keepApplicationTask =" \
    "MFSmallWindowSurfaceTransferPhaseIdle" \
    "MFSmallWindowSurfaceOwnerMeiFlowFloating" \
    "if (keepApplicationTask)" \
    "Keepalive selection must require the exact idle Floating lease"
assert_method_region_excludes "$MF_BUNDLE_SESSION_SOURCE" \
    "closeActiveWindowWithReason:" "BOOL keepApplicationTask =" \
    "if (keepApplicationTask)" '[reason isEqualToString:' \
    "Keepalive policy must not depend on a reason whitelist"
assert_method_sequence "$MF_BUNDLE_SESSION_SOURCE" "closeActiveWindowWithReason:" \
    "if (keepApplicationTask)" \
    "id<MFHostedSceneSession> session = coordinator.activeSession;" \
    "[self beginKeepAliveCloseForCoordinator:coordinator" \
    "return;" \
    "A valid Floating owner must use the keepalive close path"

# Every exact source-contract rejection is an invariant breach.  Merely
# logging and returning would leave an interactive pseudo-state alive; route
# all such branches through the serialized close owner.  The generic gate also
# covers new rejection events added later.
assert_every_source_rejection_requests_close "$MF_SERVICE_SOURCE"
assert_method_sequence "$MF_SERVICE_SOURCE" "exchangeInteractiveRecord:" \
    '@"role-exchange-source-contract-rejected"' \
    "[self requestCloseWorker:interactiveWorker" \
    "[self requestCloseWorker:mountedWorker" \
    "return NO;" \
    "Role-exchange source rejection must fail-close both role owners"

# Keep Presenter geometry wired to the same role geometry exercised by the C
# test. The generic 0.34 value is fallback-only; portrait-display landscape
# targets publish their dedicated role scale through presentationGeometry.
assert_file_contains "$MF_PRESENTER_SOURCE" \
    'MF_SMALL_WINDOW_LIGHTWEIGHT_MINIMUM_SCALE;' \
    "Presenter must use the 0.70 Lightweight lower bound"
assert_file_contains "$MF_PRESENTER_SOURCE" 'MF_SMALL_WINDOW_MINI_SCALE;' \
    "Presenter must retain the generic 0.34 Mini fallback"
assert_file_contains "$MF_PRESENTER_SOURCE" \
    'self.presentationGeometry.miniRoleScale' \
    "Live Shell must consume the aspect-aware Mini role scale"

# GESTURE-1744-01: foreground App inactive can briefly invalidate its bridge
# before SpringBoard commits Home.  The system-wide corner recognizer must
# refresh its SpringBoard-owned orientation both at that commit and again at
# touch-down, while routing the result through every existing safety gate.
assert_file_contains "$MF_LAUNCHER_HEADER" \
    'refreshOrientationForReason:(NSString *)reason;' \
    "Launcher must expose the SpringBoard-owned orientation refresh boundary"
assert_method_sequence "$MF_LAUNCHER_SOURCE" \
    "ensureGlobalGestureRecognizersInstalled" \
    'pan.eligibilityHandler = ^BOOL{' \
    'refreshOrientationForReason:@"global-corner-touch-down"' \
    'MFSystemOverlayBlocksLauncherInput(' \
    'MFSmallWindowLauncherPortraitCornerGestureAllowed(' \
    "Corner touch-down must self-heal then reject system occlusion before policy gates"

# FULLSCREEN-MINI-01 (rewritten in 0.8.8-409 at the user's request): Full ->
# Mini is a product input with its own settings switch,
# FullscreenShrinkGestureEnabledV2, default on, and it also follows the
# master SmallWindowEnabled switch. Both are read when a touch lands, so a
# switched-off gesture never joins the competition with the system Home
# gesture. The recognizer stays installed with its conservative Home
# pass-through classifier and its route. The old diagnostic key
# FullscreenShrinkGestureEnabled (default off) silently disabled the input
# and must not come back.
assert_method_contains "$MF_LAUNCHER_SOURCE" \
    "eligibleFullscreenShrinkBundleIdentifier" \
    'MFSmallWindowPreferenceBool(@"FullscreenShrinkGestureEnabledV2", YES)' \
    "Fullscreen -> Mini must follow its own default-on switch"
assert_method_contains "$MF_LAUNCHER_SOURCE" \
    "eligibleFullscreenShrinkBundleIdentifier" \
    'MFSmallWindowPreferenceBool(@"SmallWindowEnabled", YES)' \
    "Fullscreen -> Mini must stop with the master small-window switch"
assert_file_excludes "$MF_LAUNCHER_SOURCE" \
    'FullscreenShrinkGestureEnabled"' \
    "The retired default-off diagnostic key must not gate Fullscreen -> Mini"
assert_file_excludes "$MF_PREFERENCES_ROOT" \
    '<string>FullscreenShrinkGestureEnabled</string>' \
    "Preferences must not bring back the retired diagnostic key"
assert_method_contains "$MF_LAUNCHER_SOURCE" \
    "start" '[self ensureFullscreenShrinkGestureRecognizerInstalled];' \
    "Launcher startup must install the Fullscreen -> Mini recognizer"
assert_method_contains "$MF_LAUNCHER_SOURCE" \
    "eligibleFullscreenShrinkBundleIdentifier" \
    'MFResolveFrontmostApplication(&bundleIdentifier, NULL);' \
    "Fixed Fullscreen -> Mini must still resolve the live frontmost App"
assert_method_contains "$MF_LAUNCHER_SOURCE" \
    "handleFullscreenShrinkGesture:" \
    'self.fullscreenShrinkProgressHandler(gesture);' \
    "Committed Fullscreen -> Mini input must retain the production route"
assert_file_contains "$MF_FULLSCREEN_SHRINK_RECOGNIZER_SOURCE" \
    '@"featureMode": @"provider-gated"' \
    "Fullscreen -> Mini diagnostics must say the target provider gates the input"
assert_file_contains "$MF_FULLSCREEN_SHRINK_RECOGNIZER_SOURCE" \
    '@"ordinaryHomePassThroughCount"' \
    "Fixed recognizer must retain ordinary Home pass-through evidence"
assert_file_contains "$MF_PREFERENCES_ROOT" \
    '开发者：张小生' \
    "Preferences footer must identify the developer"
assert_file_contains "$MF_PREFERENCES_ROOT" \
    '版本：1.0.3' \
    "Preferences footer must show the product version"
assert_method_sequence "$MF_CORNER_RECOGNIZER_SOURCE" \
    "gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer" \
    'CGPoint point = [self displayPointForTouch:touch];' \
    'if (!left && !right)' \
    'self.eligibilityHandler != nil && !self.eligibilityHandler()' \
    'self.displayBounds = bounds;' \
    "Live eligibility must run only after a physical bottom-corner hit"
assert_method_sequence "$MF_CORNER_RECOGNIZER_SOURCE" \
    "gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer" \
    'self.latchedSide = left' \
    'self.trackingGestureActive = YES;' \
    '[self acquireSystemGestureDisableAssertion];' \
    '[self emitEvent:@"global-corner-touch-latched"' \
    "Corner hit must latch and begin tracking before acquiring assertion"
for launcher_gate in \
    'MFSmallWindowPreferenceBool(@"SmallWindowEnabled", YES)' \
    'MFSmallWindowPreferenceBool(@"EdgeGestureEnabled", YES)' \
    'self.hiddenForActiveWindow' \
    'self.fanMenuVisible' \
    '[self isSpringBoardLocked]'
do
    assert_method_contains "$MF_LAUNCHER_SOURCE" \
        "ensureGlobalGestureRecognizersInstalled" "$launcher_gate" \
        "Live orientation refresh must retain launcher gate: $launcher_gate"
done
assert_method_contains "$MF_LAUNCHER_SOURCE" \
    "ensureGlobalGestureRecognizersInstalled" \
    '@"global-corner-touch-rejected-summary"' \
    "Corner rejection must emit a bounded summary that survives unified-log truncation"
for rejection_summary_field in \
    '@"rejectGate"' \
    '@"frontmostBundleIdentifier"' \
    '@"bridgeBundleIdentifier"' \
    '@"bridgeFresh"' \
    '@"overlayRoute"' \
    '@"overlayClass"' \
    '@"inputSuppressedForTransition"'
do
    assert_method_contains "$MF_LAUNCHER_SOURCE" \
        "ensureGlobalGestureRecognizersInstalled" \
        "$rejection_summary_field" \
        "Corner rejection summary is missing scalar evidence: $rejection_summary_field"
done
assert_method_sequence "$MF_LAUNCHER_SOURCE" \
    "ensureGlobalGestureRecognizersInstalled" \
    'NSString *rejectGate = @"unknown";' \
    '@"global-corner-touch-rejected-summary"' \
    'eventDetails = [augmented copy];' \
    '[self emitInteractionEvent:event details:eventDetails];' \
    "Compact rejection evidence must be emitted before the full diagnostic event"
assert_method_sequence "$MF_COMPOSITION_SOURCE" "installForService:" \
    'taskBridge.frontDisplayDidChangeObserver = ^(id frontDisplay)' \
    'handleFrontDisplayDidChangeAtRoot:' \
    'taskBridge.sceneDidDestroyObserver = ^(id sceneHandle, id scene)' \
    '[taskBridge installLifecycleHooks];' \
    "The composition root must hand the front-display event to the service before installing the hooks"
assert_method_sequence "$MF_SERVICE_SOURCE" "handleFrontDisplayDidChangeAtRoot:" \
    'MFOpenTimelineMark(@"front-display");' \
    'refreshOrientationForReason:' \
    '@"front-display-did-change"' \
    'MFOpenTimelineMark(@"front-display:launcher");' \
    "Workspace front-display commit must refresh launcher orientation"
for orientation_abi_fragment in \
    '@"activeInterfaceOrientation"' \
    '@"_frontMostAppOrientation"' \
    '@"_interfaceOrientation"' \
    'method_getNumberOfArguments(method) == 2' \
    'strchr("qQlLiI", returnType[0]) != NULL' \
    'orientation == UIInterfaceOrientationPortrait' \
    'orientation == UIInterfaceOrientationPortraitUpsideDown' \
    'orientation == UIInterfaceOrientationLandscapeLeft' \
    'orientation == UIInterfaceOrientationLandscapeRight' \
    'else if (landscape != resolvedLandscape)' \
    'conflictingSamples = YES;' \
    'if (hasResolvedSample && !conflictingSamples)'
do
    assert_file_contains "$MF_ENVIRONMENT_SOURCE" \
        "$orientation_abi_fragment" \
        "Main-display orientation ABI boundary is missing: $orientation_abi_fragment"
done
assert_file_contains "$MF_LAUNCHER_SOURCE" \
    'systemOrientationDetails[@"conflictingSamples"]' \
    "Launcher must preserve conflicting system-orientation evidence"
assert_file_contains "$MF_LAUNCHER_SOURCE" \
    'MFSmallWindowLauncherOrientationEvidenceConflict' \
    "System getter conflict must reach the launcher policy"

# STARTUP-GEOMETRY-01: cold artwork and the final Interactive shell share the
# exact global geometry contract. The existing representation is aligned
# after the real native host arrives and only then crossfaded away.
assert_method_contains "$MF_PRESENTER_SOURCE" "attachHostView:" \
    'MFSmallWindowCalculateLightweightGeometry(' \
    "Presenter attach must use the shared Lightweight geometry"
assert_method_contains "$MF_PRESENTER_SOURCE" "attachHostView:" \
    'self.currentScale = lightweightGeometry.scale;' \
    "Presenter scale must come from the shared Lightweight geometry"
assert_file_contains "$MF_ENVIRONMENT_SOURCE" \
    'MFSmallWindowGlobalGeometryPreferenceCGFloat(' \
    "global geometry must own one legacy-aware read boundary"
assert_file_contains "$MF_ENVIRONMENT_SOURCE" \
    '@"SmallWindowGeometry.Global.%@"' \
    "all Apps must share one explicit global geometry namespace"
assert_method_contains "$MF_PRESENTER_SOURCE" "persistLightweightGeometry" \
    'MFSetSmallWindowGlobalGeometryPreferenceCGFloat(' \
    "Presenter edits must persist into the global geometry source"
assert_method_contains "$MF_PRESENTER_SOURCE" "persistMiniAnchor" \
    '@"MiniCenterYRatio"' \
    "Standard Mini and Edge must persist their shared global height"
assert_method_contains "$MF_PRESENTER_SOURCE" "persistMiniAnchor" \
    '@"LandscapeMiniCenterYRatio"' \
    "Portrait-display landscape Mini must persist an independent height"
assert_method_contains "$MF_PRESENTER_SOURCE" "persistMiniAnchor" \
    '@"MiniOnLeft"' \
    "Mini and Edge must persist their shared global side"
assert_method_excludes "$MF_PRESENTER_SOURCE" "persistLightweightGeometry" \
    'MiniOnLeft' \
    "A lightweight window must not rewrite the Mini position"
assert_method_excludes "$MF_PRESENTER_SOURCE" "persistMiniAnchor" \
    '@"CenterXRatio"' \
    "A Mini must not rewrite the lightweight position"
assert_method_sequence "$MF_PRESENTER_SOURCE" "persistGeometry" \
    "if (self.edgeHidden) return;" \
    "if (self.compact) {" \
    "[self persistMiniAnchor];" \
    "[self persistLightweightGeometry];" \
    "A window stores only the position of the form it is in"
assert_method_contains "$MF_PRESENTER_SOURCE" "minimizeHostViewForRequest:" \
    "[self reloadGlobalMiniAnchor];" \
    "Entering Mini must read the position every App shares"
assert_method_contains "$MF_PRESENTER_SOURCE" "restoreMinimizedHostViewForRequest:" \
    "[self reloadGlobalMiniAnchor];" \
    "A window restored from the edge must go to the shared Mini position"
assert_method_contains "$MF_PRESENTER_SOURCE" "attachHostView:" \
    'MFSmallWindowGlobalGeometryPreferenceCGFloat(' \
    "every App attach must consume the global geometry source"
assert_method_sequence "$MF_PRESENTER_SOURCE" \
    "restoreLightweightHostViewForRequest:" \
    "self.compact = NO;" \
    "[self reloadGlobalLightweightGeometry];" \
    "CGPoint restoredCenter =" \
    "[self animateLiveToCenter:restoredCenter" \
    "Mounted to Interactive role exchange must reload the latest global geometry"
assert_file_contains "$MF_PRESENTER_SOURCE" \
    '@"geometryStorageScope": @"global"' \
    "Presenter diagnostics must identify global geometry ownership"
assert_file_excludes "$MF_SERVICE_SOURCE" \
    '@"SmallWindowCenterXRatio"' \
    "Startup must not read the retired global X-center preference"
assert_file_excludes "$MF_SERVICE_SOURCE" \
    '@"SmallWindowCenterYRatio"' \
    "Startup must not read the retired global Y-center preference"
assert_file_contains "$MF_PRESENTATION_GEOMETRY_SOURCE" \
    'MF_SMALL_WINDOW_LIGHTWEIGHT_INDICATOR_TOP_SPACING +' \
    "Shared shell height must own the Lightweight chrome components"

# FLYME-FAN-01: More is a fixed inner pivot. Up to five Apps occupy the
# physical-corner-centered reference arc in the same top-to-bottom order as
# Added. App artwork is circular while the magnetic hit target stays separate.
assert_file_contains "$MF_LAUNCHER_SOURCE" \
    'MFLauncherAppIconSize = 40.0;' \
    "Flyme quick-app visuals must use the compact 40-point size"
assert_file_contains "$MF_LAUNCHER_SOURCE" \
    'MFLauncherFanHitExpansion = 12.0;' \
    "Flyme quick apps must retain a separate expanded hit target"
assert_method_contains "$MF_LAUNCHER_SOURCE" \
    "applicationButtonForBundleIdentifier:" \
    'button.layer.cornerRadius = size * 0.5;' \
    "Quick-app button must be circular"
assert_method_contains "$MF_LAUNCHER_SOURCE" \
    "applicationButtonForBundleIdentifier:" \
    'button.imageView.layer.cornerRadius = size * 0.5;' \
    "Quick-app artwork must be circular"
assert_method_contains "$MF_LAUNCHER_SOURCE" "moreButtonWithSize:" \
    'button.layer.cornerRadius = size * 0.5;' \
    "More must use the same circular visual language"
assert_file_excludes "$MF_LAUNCHER_SOURCE" 'size * 0.225' \
    "Flyme fan must not retain the old square app-icon corner radius"
assert_file_contains "$MF_GEOMETRY_HEADER" \
    'Item zero is the fixed same-side More pivot' \
    "More must be documented as the independent fixed pivot"
assert_file_contains "$MF_GEOMETRY_HEADER" \
    'persisted App 1 is always' \
    "Fan geometry must preserve Added order from the upper endpoint"
assert_file_contains "$MF_GEOMETRY_HEADER" \
    'Visuals may overlap the Dock' \
    "Fan geometry must not reintroduce safe-area Dock avoidance"
assert_file_contains "$MF_GEOMETRY_HEADER" \
    'same physical' \
    "Fan lower endpoint must preserve the App-1 side-margin symmetry"
assert_file_contains "$MF_LAUNCHER_SOURCE" \
    'physical-corner-reference-arc-fixed-inner-more-added-order-top-to-bottom' \
    "Launcher diagnostics must publish the measured arc and Added-order contract"
assert_file_contains "$MF_LAUNCHER_HEADER" \
    'MFSmallWindowLauncherWindowLevelForState' \
    "Launcher window-level policy must expose the Dock-overlap tier"
assert_file_contains "$MF_LAUNCHER_HEADER" \
    'dockLevel + 0.01' \
    "Portrait fan must remain strictly above the verified Dock tier"
assert_file_contains "$MF_LAUNCHER_SOURCE" \
    '@"SBFloatingDockWindow"' \
    "Portrait fan must probe the verified live FloatingDock window"
assert_method_sequence "$MF_LAUNCHER_SOURCE" \
    "reconcileLauncherWindowLevelForReason:" \
    'MFLauncherVisibleFloatingDockWindowLevel(&visibleDockLevel)' \
    'MFSmallWindowLauncherWindowLevelForState(' \
    'self.window.windowLevel = targetLevel;' \
    '@"visibleFloatingDockWindowLevel"' \
    "Fan level must resolve live Dock evidence before applying and reporting it"
assert_method_sequence "$MF_LAUNCHER_SOURCE" "showFanMenuForLeftSide:" \
    'NSMutableArray<NSString *> *identifiers' \
    'NSMakeRange(0,MIN((NSUInteger)5,quickItems.count))'  \
    '[identifiers enumerateObjectsUsingBlock:^(' \
    '(unsigned long)index,' \
    "Launcher must map persisted Added order directly to App1...App5 geometry indexes"
assert_method_sequence "$MF_LAUNCHER_SOURCE" "fanButtonAtPoint:" \
    'CGRectContainsPoint(hitFrame, point)' \
    'CGFloat deltaX = point.x - CGRectGetMidX(button.frame);' \
    'if (distanceSquared < nearestDistanceSquared)' \
    'return nearest;' \
    "Overlapping magnetic hit frames must resolve to one nearest visual center"

echo "MFSmallWindowHardBoundarySourceTests passed"
