#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_TWEAK="$MF_PROJECT_DIR/Tweak.xm"
MF_NOTIFICATION="$MF_PROJECT_DIR/Notification/MFNotificationSmallWindowController.m"
MF_LOCK_STATE="$MF_PROJECT_DIR/Runtime/MFSystemLockState.m"
MF_SERVICE=$(mktemp /private/tmp/mf-small-window-notification-keyboard.XXXXXX)
MF_REACQUIRE_REGION=$(mktemp /private/tmp/mf-keyboard-reacquire-region.XXXXXX)
trap 'rm -f "$MF_SERVICE" "$MF_REACQUIRE_REGION"' EXIT HUP INT TERM
# Audit D14: the service text the pins read is the admission controller (the
# Router slice), the service, and the internal header both share.
sh "$MF_TEST_DIR/materialize_service_text.sh" > "$MF_SERVICE"
MF_BRIDGE="$MF_PROJECT_DIR/Runtime/MFInterprocessBridgeCore.m"
MF_KEYBOARD_STATE_BRIDGE="$MF_PROJECT_DIR/Runtime/MFKeyboardStateBridge.m"
MF_KEYBOARD_CLIENT="$MF_PROJECT_DIR/Runtime/MFKeyboardClientRuntime.m"
MF_PRESENTER="$MF_PROJECT_DIR/SmallWindow/Presentation/MFSmallWindowShellPresenter.m"
MF_CARRIER="$MF_PROJECT_DIR/SmallWindow/Presentation/MFKeyboardCarrierController.m"
MF_CARRIER_HEADER="$MF_PROJECT_DIR/SmallWindow/Presentation/MFKeyboardCarrierController.h"
MF_MINI_GESTURE="$MF_PROJECT_DIR/SmallWindow/Interaction/MFSystemMiniGestureRecognizer.m"
MF_INTERACTION_GEOMETRY="$MF_PROJECT_DIR/SmallWindow/Geometry/MFSmallWindowInteractionGeometry.h"
MF_INTERACTION_GEOMETRY_SOURCE="$MF_PROJECT_DIR/SmallWindow/Geometry/MFSmallWindowInteractionGeometry.c"
MF_MAKEFILE="$MF_PROJECT_DIR/Makefile"
MF_PREFS="$MF_PROJECT_DIR/prefs/Resources/Root.plist"

for required in \
    '%hook SBNotificationBannerDestination' \
    'shouldTransitionToStage:(NSInteger)stage' \
    'completionBlock(NO)' \
    '%hook UITextEffectsWindow' \
    '%hook UIWindowScene' \
    '%hook _UIRemoteKeyboards' \
    'MFKeyboardClientRuntime' \
    'keyboardScreenReferenceSizeUsingOriginal:' \
    'observeReferenceBoundsForScene:' \
    'intersectionHeightForRemoteKeyboards:' \
    'intersectionHeightForWindowScene:(UIWindowScene *)windowScene' \
    '%hook _UIKeyboardLayerHostView' \
    'registerKeyboardLayerHostViewCandidate:(UIView *)self' \
    '%init(MFSpringBoardKeyboardCarrierHooks)'; do
    if ! grep -Fq "$required" "$MF_TWEAK"; then
        echo "missing notification/keyboard hook contract: $required" >&2
        exit 1
    fi
done

for required in \
    'MFKeyboardClientObjectGetter(scene, @"_scene")' \
    'UIInterfaceOrientationIsLandscape(windowScene.interfaceOrientation)' \
    'route=screen-reference' \
    'route=intersection-target' \
    'MFKeyboardClientTargetsAnotherContext' \
    'route=intersection-non-target' \
    'UIKeyboardDidChangeFrameNotification' \
    'UIKeyboardDidShowNotification' \
    'MFKeyboardDismissalRequestedNotification' \
    'MFKeyboardClientHandleDismissal' \
    'route=dismiss' \
    '[window endEditing:YES]' \
    'exactTarget=1'; do
    if ! grep -Fq "$required" "$MF_KEYBOARD_CLIENT"; then
        echo "missing keyboard client runtime contract: $required" >&2
        exit 1
    fi
done

for required in 'ownsPriorityInteractionAtScreenPoint:' \
    'handleSystemTopDragState:' \
    'MFKeyboardCarrierPointInRect(' \
    'window.interactionRegions.top' \
    'MFKeyboardCarrierSystemPanGestureRecognizer' \
    'MFRegisterSystemGlobalGestureRecognizer(' \
    'system-display-keyboard-top' \
    '@"topInteractionOwner": @"_UISystemGestureManager-main-display"' \
    '@"systemTopDragRegistered"'; do
    if ! grep -Fq "$required" "$MF_CARRIER" &&
       ! grep -Fq "$required" "$MF_CARRIER_HEADER"; then
        echo "missing keyboard priority interaction contract: $required" >&2
        exit 1
    fi
done

MF_CARRIER_START=$(sed -n '/- (void)start {/,/- (BOOL)ensureSystemTopDragRegistration/p' \
    "$MF_CARRIER")
if printf '%s\n' "$MF_CARRIER_START" |
        grep -Fq '[self ensureSystemTopDragRegistration]'; then
    echo "dylib initialization must not resolve the main-display Scene manager" >&2
    exit 1
fi
MF_CARRIER_RECONCILE=$(sed -n '/- (void)reconcileForReason:/,/CGRect screenKeyboardFrame/p' \
    "$MF_CARRIER")
if ! printf '%s\n' "$MF_CARRIER_RECONCILE" |
        grep -Fq '[self ensureSystemTopDragRegistration]'; then
    echo "system keyboard gesture registration must be deferred to carrier reconcile" >&2
    exit 1
fi

for forbidden in 'MFKeyboardPriorityInteractionView' \
    'keyboardPriorityDragGesture' 'handleKeyboardPriorityDrag:' \
    'shell-overlap-proxy' 'handleCarrierTopDrag:' \
    'keyboardPriorityInteractionView'; do
    if grep -Fq -- "$forbidden" "$MF_PRESENTER" ||
       grep -Fq -- "$forbidden" "$MF_CARRIER"; then
        echo "keyboard top drag must have one display-level owner, not shell/carrier window proxies: $forbidden" >&2
        exit 1
    fi
done

if grep -Fq 'topDragGesture' "$MF_CARRIER"; then
    echo "carrier-window top pan must be removed in favor of the display recognizer" >&2
    exit 1
fi

if ! grep -Fq 'ownsPriorityInteractionAtScreenPoint:screenPoint' \
        "$MF_PRESENTER"; then
    echo "ordinary shell gestures must still yield the exact keyboard top region" >&2
    exit 1
fi

for required in 'keyboard-system-top-priority' \
    'ownsPriorityInteractionAtScreenPoint:point' \
    'mini-system-input-touch-yielded'; do
    if ! grep -Fq "$required" "$MF_MINI_GESTURE"; then
        echo "Mini global input must yield to the keyboard display recognizer: $required" >&2
        exit 1
    fi
done

if grep -Fq 'ownsPriorityInteractionAtScreenPoint:' \
        "$MF_PROJECT_DIR/SmallWindow/Presentation/MFPassThroughWindow.m"; then
    echo "failed UIWindow hit-test priority path must remain removed" >&2
    exit 1
fi

MF_INTERSECTION_HOOK=$(sed -n \
    '/intersectionHeightForWindowScene:/,/^}/p' "$MF_TWEAK")
if ! printf '%s\n' "$MF_INTERSECTION_HOOK" |
        grep -Fq 'intersectionHeightForRemoteKeyboards:self'; then
    echo "Logos keyboard hook must delegate foreign-context policy" >&2
    exit 1
fi

MF_DISMISS_HANDLER=$(sed -n \
    '/MFKeyboardClientHandleDismissal(/,/^}/p' "$MF_KEYBOARD_CLIENT")
for required in 'state[@"active"] boolValue' \
    'MFKeyboardDismissalAcceptedCandidate(notification.userInfo' \
    'MFKeyboardClientSceneIdentifier((UIWindowScene *)scene)' \
    '[window endEditing:YES]' \
    'exactTarget=1'; do
    if ! printf '%s\n' "$MF_DISMISS_HANDLER" | grep -Fq "$required"; then
        echo "keyboard dismissal must remain exact bundle/Scene and gesture-requested: $required" >&2
        exit 1
    fi
done

MF_NON_TARGET_HELPER=$(sed -n \
    '/MFKeyboardClientTargetsAnotherContext(/,/^}/p' "$MF_KEYBOARD_CLIENT")
if ! printf '%s\n' "$MF_NON_TARGET_HELPER" |
        grep -Fq 'targetBundle' ||
   ! printf '%s\n' "$MF_NON_TARGET_HELPER" |
        grep -Fq 'targetScene' ||
   printf '%s\n' "$MF_NON_TARGET_HELPER" |
        grep -Eq 'com\.tencent|com\.ss\.|Aweme|mqq'; then
    echo "foreign keyboard avoidance suppression must be global bundle/Scene policy without App special cases" >&2
    exit 1
fi

if ! grep -Fq 'double height = fmin(maximumHeight,' \
        "$MF_INTERACTION_GEOMETRY_SOURCE" ||
   grep -Fq 'fmin(reportedKeyboardFrame.height, maximumHeight)' \
        "$MF_INTERACTION_GEOMETRY_SOURCE"; then
    echo "all Apps must share the fixed keyboard carrier visual height" >&2
    exit 1
fi

MF_NORMALIZED_SOURCE=$(sed -n \
    '/MFKeyboardCarrierNormalizedSourceFrame(/,/^}/p' \
    "$MF_INTERACTION_GEOMETRY_SOURCE")
if ! printf '%s\n' "$MF_NORMALIZED_SOURCE" |
        grep -Fq 'double normalizedHeight = fmin(' ||
   ! printf '%s\n' "$MF_NORMALIZED_SOURCE" |
        grep -Fq 'sourceWindowBounds.height' ||
   ! printf '%s\n' "$MF_NORMALIZED_SOURCE" |
        grep -Fq 'fmax(visibleFrame.height, referenceHeight)'; then
    echo "all Apps must preserve a taller keyboard frame while filling the shorter native crop" >&2
    exit 1
fi

for forbidden in \
    'registerKeyboardLayerHostViewForExternalization' \
    'externalizeRegisteredKeyboardLayerHostWithFrame:' \
    'keyboardLayerHostOriginalSuperview'; do
    if grep -Fq "$forbidden" "$MF_TWEAK" ||
       grep -Fq "$forbidden" "$MF_PRESENTER"; then
        echo "legacy Presenter-owned keyboard host path must remain removed: $forbidden" >&2
        exit 1
    fi
done

MF_HOST_LAYOUT_HOOK=$(sed -n \
    '/- (void)layoutSubviews {/,/^}/p' "$MF_TWEAK")
if printf '%s\n' "$MF_HOST_LAYOUT_HOOK" |
        grep -Eq 'addSubview:|insertSubview:|removeFromSuperview|\.frame[[:space:]]*=|\.bounds[[:space:]]*=|\.center[[:space:]]*='; then
    echo "keyboard host layout hook must only register after %orig" >&2
    exit 1
fi

for required in \
    'MFKeyboardCarrierController.m' \
    'initWithWindowScene:windowScene' \
    'MFKeyboardCarrierWindowLevel = 45.0' \
    '- (BOOL)canBecomeKeyWindow' \
    '- (UIView *)hitTest:' \
    'interactiveKeyboardFrame' \
    'dispatch_async(dispatch_get_main_queue()' \
    'hostView.bounds = self.originalBounds' \
    'MFKeyboardCarrierDefaultVisualFrame(' \
    'MFKeyboardCarrierNormalizedSourceFrame(' \
    'rawSourceKeyboardFrame' \
    'normalizedSourceKeyboardFrame' \
    'MF_KEYBOARD_CARRIER_REFERENCE_BOTTOM_INSET 12.0' \
    'carrierViewportView' \
    'viewportView.clipsToBounds = YES' \
    'keyboardFrameInHost' \
    'MFKeyboardCarrierNativeKeyboardFrame(' \
    'mountedNativeKeyboardFrame' \
    'alignMountedHostInViewport' \
    'MFKeyboardCarrierFrameIsPresentationReady(' \
    'keyboard-frame-transient' \
    'rebaseMountedGeometryForScreenKeyboardFrame:' \
    'hostFitScale' \
    'MFSmallWindowInteractionRegionsForVisualFrame(' \
    'self.currentScale' \
    'MFKeyboardCarrierSystemPanGestureRecognizer' \
    'handleCarrierCornerResize:' \
    'bottomLeftResizeHorizontal' \
    'bottomRightResizeHorizontal' \
    'viewportTransformForScale:' \
    'MFKeyboardCarrierMinimumScale' \
    'MFKeyboardCarrierMaximumScale' \
    'restoreMountedHostForReason:' \
    'state-frame-not-exact' \
    'host-superview-constraints-present' \
    'system-reclaimed-host' \
    'scheduleSystemReclaimedHostReacquire:' \
    'system-reclaimed-reacquire' \
    'MFKeyboardCarrierFallbackReacquireDelay = 0.35' \
    'attempt == 0 ? 0.0' \
    '@"immediate-next-main"' \
    'consecutiveSystemReclaimCount' \
    'reacquire-suppressed reason=consecutive-system-reclaim-limit' \
    'scheduleSystemReclaimStabilityResetForHost:' \
    'MFKeyboardCarrierCornerRadius = 18.0' \
    'viewportView.layer.cornerRadius = MFKeyboardCarrierCornerRadius' \
    'viewportView.layer.cornerCurve = kCACornerCurveContinuous' \
    'newTransparentInteractionGuide' \
    'KeyboardCarrierGeometry.Global.Valid' \
    'KeyboardCarrierGeometry.Global.CenterXRatio' \
    'KeyboardCarrierGeometry.Global.CenterYRatio' \
    'KeyboardCarrierGeometry.Global.Scale' \
    'applyPersistedCarrierGeometryToViewport:' \
    'persistCarrierGeometry' \
    'globalGeometryRestored=' \
    'MFSystemLockStateDidChangeNotification' \
    'appShellMoved=0' \
    'inlineLayoutMutation=0'; do
    if ! grep -Fq -- "$required" "$MF_CARRIER" &&
       ! grep -Fq -- "$required" "$MF_MAKEFILE" &&
       ! grep -Fq -- "$required" "$MF_INTERACTION_GEOMETRY"; then
        echo "missing independent keyboard carrier boundary: $required" >&2
        exit 1
    fi
done

MF_MOUNTED_RECONCILE=$(sed -n \
    '/if (self.mountedHostView != nil) {/,/UIView \*hostView = self.candidateHostView;/p' \
    "$MF_CARRIER")
if ! printf '%s\n' "$MF_MOUNTED_RECONCILE" |
        grep -Fq 'rebaseMountedGeometryForScreenKeyboardFrame:' ||
   ! printf '%s\n' "$MF_MOUNTED_RECONCILE" |
        grep -Fq 'scheduleSystemReclaimedHostReacquire:'; then
    echo "mounted keyboard carrier must rebase frames and immediately reacquire a system-reclaimed host with bounded fallback" >&2
    exit 1
fi

sed -n \
    '/scheduleSystemReclaimedHostReacquireAttempt:/,/scheduleSystemReclaimedHostReacquire:(UIView \*)hostView/p' \
    "$MF_CARRIER" > "$MF_REACQUIRE_REGION"
if ! grep -Fq 'dispatch_async(dispatch_get_main_queue(), attemptBlock);' \
        "$MF_REACQUIRE_REGION" ||
   ! grep -Fq 'dispatch_after(dispatch_time(DISPATCH_TIME_NOW,' \
        "$MF_REACQUIRE_REGION"; then
    echo "keyboard host reacquire must use next-main first and delayed fallback only after it fails" >&2
    exit 1
fi

MF_CARRIER_CHROME_INSTALL=$(sed -n \
    '/installCarrierInteractionChrome/,/teardownCarrierInteractionChrome/p' \
    "$MF_CARRIER")
if printf '%s\n' "$MF_CARRIER_CHROME_INSTALL" |
        grep -Eq 'topInteractionView\.userInteractionEnabled = YES|topInteractionView addGestureRecognizer'; then
    echo "carrier-window top guide must be diagnostic only; display recognizer owns movement" >&2
    exit 1
fi

MF_CARRIER_TOP_DRAG=$(sed -n \
    '/applyCarrierTopDragState:/,/handleCarrierCornerResize:/p' "$MF_CARRIER")
MF_CARRIER_RESIZE=$(sed -n \
    '/handleCarrierCornerResize:/,/gestureRecognizerShouldBegin:/p' "$MF_CARRIER")
if ! printf '%s\n' "$MF_CARRIER_TOP_DRAG" |
        grep -Fq '[self persistCarrierGeometry];' ||
   ! printf '%s\n' "$MF_CARRIER_RESIZE" |
        grep -Fq '[self persistCarrierGeometry];'; then
    echo "keyboard move and resize must commit one global geometry" >&2
    exit 1
fi


MF_CARRIER_INTERACTION_CHROME=$(sed -n \
    '/newTransparentInteractionGuide/,/teardownCarrierInteractionChrome/p' \
    "$MF_CARRIER")
if printf '%s\n' "$MF_CARRIER_INTERACTION_CHROME" |
        grep -Eq 'systemBlueColor|systemOrangeColor|borderWidth = 1\.0'; then
    echo "keyboard interaction chrome must remain touchable but visually transparent" >&2
    exit 1
fi

MF_SHELL_INTERACTION_CHROME=$(sed -n \
    '/UIView \*topInteractionView = \[UIView new\];/,/topInteractionView.userInteractionEnabled = YES;/p' \
    "$MF_PRESENTER")
if ! printf '%s\n' "$MF_SHELL_INTERACTION_CHROME" |
        grep -Fq 'interactionView.backgroundColor = UIColor.clearColor;' ||
   printf '%s\n' "$MF_SHELL_INTERACTION_CHROME" |
        grep -Eq 'systemBlueColor|systemOrangeColor|borderWidth = 1\.0'; then
    echo "small-window interaction chrome must preserve transparent hit surfaces without debug colors" >&2
    exit 1
fi

for forbidden in \
    'makeKeyAndVisible' \
    'makeKeyWindow' \
    'hostView.frame = screenKeyboardFrame' \
    'hostView.frame = keyboardFrame' \
    'keyboardAppearance' \
    'UIKeyboardAppearanceDark' \
    'MFSmallWindowShellPresenter'; do
    if grep -Fq "$forbidden" "$MF_CARRIER" ||
       grep -Fq "$forbidden" "$MF_TWEAK"; then
        echo "keyboard carrier must remain non-key and independent: $forbidden" >&2
        exit 1
    fi
done

for forbidden in \
    'handleKeyboardFrameNotification:' \
    'keyboardAvoidanceOffset' \
    'small-window keyboard-avoidance'; do
    if grep -Fq "$forbidden" "$MF_PRESENTER"; then
        echo "App small-window keyboard avoidance must remain removed: $forbidden" >&2
        exit 1
    fi
done

if grep -Fq '%hook NCNotificationViewController' "$MF_TWEAK" ||
   grep -Fq 'UIPanGestureRecognizer' "$MF_NOTIFICATION" ||
   grep -Fq 'MFNotificationDownSwipeRuntimeEnabled' "$MF_NOTIFICATION"; then
    echo "legacy notification-view gesture path must remain removed" >&2
    exit 1
fi

for required in \
    'NotificationDownSwipeEnabledV2", YES' \
    'MFSystemLockStateResolutionUnresolved' \
    'MFResolveSystemLockState(NULL)' \
    'lockState != MFSystemLockStateResolutionUnlocked' \
    'reason=lock-state-unresolved' \
    'failClosed=1' \
    'openNotificationBundleIdentifierIfAdmissible:sectionIdentifier' \
    'conversationIdentifier:conversationIdentifier' \
    'systemActionExecuted=0' \
    'MFNotificationConversationReferenceResolve(requestPresenter, sectionIdentifier)' \
    'candidateValuesLogged=0' \
    'exactConversationRouted=0'; do
    if ! grep -Fq "$required" "$MF_NOTIFICATION"; then
        echo "missing notification admission boundary: $required" >&2
        exit 1
    fi
done
# The challenge itself is built by the shared lookup (424).
MF_NOTIFICATION_LOOKUP="$(dirname "$MF_NOTIFICATION")/MFNotificationConversationLookup.m"
for required in \
    'MFNotificationIdentityChallengeDiagnostic(' \
    'registerNotificationIdentityChallengeForBundleIdentifier:'; do
    if ! grep -Fq "$required" "$MF_NOTIFICATION_LOOKUP"; then
        echo "missing notification lookup boundary: $required" >&2
        exit 1
    fi
done

for required in \
    'MFSystemLockStateResolutionUnresolved' \
    'contract-unavailable-reject' \
    'invocation-exception-reject'; do
    if ! grep -Fq "$required" "$MF_LOCK_STATE"; then
        echo "shared lock-state boundary is missing fail-closed contract: $required" >&2
        exit 1
    fi
done
if grep -Eq '(unavailable|exception)-allow' "$MF_LOCK_STATE"; then
    echo "shared unknown or exceptional lock state must not fail open" >&2
    exit 1
fi

if grep -Fq 'enqueueActivationForOpaqueSessionHandle' "$MF_NOTIFICATION"; then
    echo "notification hook must not activate WeChat before stable owner commit" >&2
    exit 1
fi

for required in \
    'openNotificationBundleIdentifierIfAdmissible:' \
    'MFSmallWindowConversationHandleExists(normalized,' \
    'conversationIdentifier:admittedConversationIdentifier' \
    'MFSmallWindowRequestSourceNotificationAction' \
    'MFSmallWindowInstalledApplicationForBundleIdentifier' \
    'pendingNotificationConversationIdentifier' \
    'latestSpringBoardSnapshotForBundleIdentifier:' \
    'snapshot[@"rebindComplete"]' \
    'enqueueNotificationActivationForBundleIdentifier:' \
    'notification-conversation event=activation-enqueued' \
    'exactConversationRouted=%d' \
    'current && acknowledged && success' \
    'systemActionExecuted=0' \
    'reconcileKeyboardExternalizationStateForReason:' \
    '@"KeyboardExternalizationEnabled", NO' \
    'MFSmallWindowSessionPresentationLightweight' \
    'sceneIdentifierValue' \
    'publishExternalizationState'; do
    if ! grep -Fq "$required" "$MF_SERVICE"; then
        echo "missing service notification/keyboard boundary: $required" >&2
        exit 1
    fi
done


MF_NEW_COMMIT_REGION=$(sed -n \
    '/floating-stable-contract-committed/,/worker.context.workspaceFullRetainedSession/p' \
    "$MF_SERVICE")
if ! printf '%s\n' "$MF_NEW_COMMIT_REGION" |
        grep -Fq 'attemptNotificationConversationActivationForWorker:'; then
    echo "new WeChat notification activation must follow the settled floating contract" >&2
    exit 1
fi

MF_EXISTING_COMMIT_REGION=$(sed -n \
    '/session-registry-focused-existing/,/reason:@"focused-existing"/p' \
    "$MF_SERVICE")
if ! printf '%s\n' "$MF_EXISTING_COMMIT_REGION" |
        grep -Fq 'stageNotificationConversationIdentifier:'; then
    echo "existing WeChat notification activation must follow the stable focus commit" >&2
    exit 1
fi

for required in \
    'MFInterprocessAcceptedKeyboardExternalizationStateCandidate' \
    'MFBridgeFetchKeyboardStateMessageID' \
    'MFBridgePublishKeyboardFrameMessageID' \
    'serverIdentifier' \
    'startKeyboardExternalizationClientForBundleIdentifier'; do
    if ! grep -Fq "$required" "$MF_BRIDGE"; then
        echo "missing keyboard bridge identity contract: $required" >&2
        exit 1
    fi
done

if ! grep -Fq 'postNotificationName:' "$MF_BRIDGE" ||
   ! grep -Fq 'MFInterprocessKeyboardExternalizationStateDidChangeNotification' \
        "$MF_BRIDGE"; then
    echo "SpringBoard keyboard state must wake the independent carrier locally" >&2
    exit 1
fi

if ! grep -Fq 'setSystemSwitcherVisuallyOccluded:occluded' "$MF_SERVICE" ||
   ! grep -Fq 'MFKeyboardCarrierController sharedController' "$MF_SERVICE"; then
    echo "keyboard carrier must fail closed behind AppSwitcher" >&2
    exit 1
fi

if ! grep -Fq '<string>通知下拉打开对应 App 小窗</string>' "$MF_PREFS" ||
   ! sed -n '/<string>NotificationDownSwipeEnabledV2<\/string>/,+4p' "$MF_PREFS" |
        grep -Fq '<true/>'; then
    echo "notification down-swipe preference must be generic and default-on" >&2
    exit 1
fi

if ! grep -Fq '<string>悬浮键盘</string>' "$MF_PREFS" ||
   ! sed -n '/<string>KeyboardExternalizationEnabled<\/string>/,+4p' "$MF_PREFS" |
        grep -Fq '<false/>'; then
    echo "keyboard externalization preference must be visible and default-off" >&2
    exit 1
fi

echo "MFNotificationKeyboardBoundarySourceTests passed"
