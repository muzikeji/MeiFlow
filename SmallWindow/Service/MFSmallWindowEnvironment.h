#import <Foundation/Foundation.h>
#if __has_include(<UIKit/UIKit.h>)
#import <UIKit/UIKit.h>
#else
@class UIImage;
@class UIGestureRecognizer;
@class UIWindowScene;
#endif

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSUInteger, MFFrontmostApplicationResolutionState) {
    MFFrontmostApplicationResolutionStateUnresolved = 0,
    MFFrontmostApplicationResolutionStateHome,
    MFFrontmostApplicationResolutionStateApplication
};

typedef NS_ENUM(NSUInteger, MFMainDisplayOrientationResolutionState) {
    MFMainDisplayOrientationResolutionStateUnresolved = 0,
    MFMainDisplayOrientationResolutionStatePortrait,
    MFMainDisplayOrientationResolutionStateLandscape
};

typedef NS_ENUM(NSUInteger, MFApplicationSceneHandlesResolutionState) {
    MFApplicationSceneHandlesResolutionStateUnavailable = 0,
    MFApplicationSceneHandlesResolutionStateGetterSucceededNil,
    MFApplicationSceneHandlesResolutionStateEnumerable
};

typedef NS_ENUM(NSUInteger, MFSmallWindowOwnerResolutionDisposition) {
    MFSmallWindowOwnerResolutionDispositionReject = 0,
    MFSmallWindowOwnerResolutionDispositionRetry,
    MFSmallWindowOwnerResolutionDispositionProviderPending,
    MFSmallWindowOwnerResolutionDispositionWorkspaceFull,
    MFSmallWindowOwnerResolutionDispositionSceneAbsent,
    MFSmallWindowOwnerResolutionDispositionExistingNotForeground
};

typedef NS_ENUM(NSUInteger, MFSystemSwitcherTargetEnvironmentMode) {
    MFSystemSwitcherTargetEnvironmentModeUnrecognized = 0,
    MFSystemSwitcherTargetEnvironmentModeAppSwitcher,
    MFSystemSwitcherTargetEnvironmentModeApplication,
    MFSystemSwitcherTargetEnvironmentModeHomeScreen
};

// Pure admission policy shared by Service and the macOS regression test. It
// never treats a non-nil/unavailable handle set as absence, and the only nil
// route admitted to Provider is an exact getter success after bounded stable
// samples.
NS_INLINE MFSmallWindowOwnerResolutionDisposition
MFSmallWindowClassifyOwnerResolution(
    MFFrontmostApplicationResolutionState frontmostState,
    BOOL frontmostIsTarget,
    MFApplicationSceneHandlesResolutionState handlesState,
    BOOL exactNilGetterSample,
    NSUInteger attempt,
    NSUInteger maximumRetries,
    NSUInteger stableFrontmostSampleCount,
    BOOL enumerationComplete,
    NSUInteger targetHandleCount,
    BOOL targetSceneForeground,
    BOOL targetSceneSafelyNotForeground
) {
    if (frontmostState ==
            MFFrontmostApplicationResolutionStateUnresolved ||
        handlesState ==
            MFApplicationSceneHandlesResolutionStateUnavailable) {
        return MFSmallWindowOwnerResolutionDispositionReject;
    }
    if (exactNilGetterSample && attempt < maximumRetries) {
        return MFSmallWindowOwnerResolutionDispositionRetry;
    }
    if (handlesState ==
            MFApplicationSceneHandlesResolutionStateGetterSucceededNil) {
        BOOL stableBoundedNil = exactNilGetterSample &&
            attempt == maximumRetries && !frontmostIsTarget &&
            stableFrontmostSampleCount == attempt + 1;
        return stableBoundedNil ?
            MFSmallWindowOwnerResolutionDispositionProviderPending :
            MFSmallWindowOwnerResolutionDispositionReject;
    }
    if (!enumerationComplete || targetHandleCount > 1) {
        return MFSmallWindowOwnerResolutionDispositionReject;
    }
    if (targetSceneForeground &&
        (frontmostIsTarget || frontmostState ==
            MFFrontmostApplicationResolutionStateHome)) {
        return MFSmallWindowOwnerResolutionDispositionWorkspaceFull;
    }
    if (!frontmostIsTarget && targetHandleCount == 0) {
        return MFSmallWindowOwnerResolutionDispositionSceneAbsent;
    }
    if (!frontmostIsTarget && targetHandleCount == 1 &&
        targetSceneSafelyNotForeground) {
        return
            MFSmallWindowOwnerResolutionDispositionExistingNotForeground;
    }
    return MFSmallWindowOwnerResolutionDispositionReject;
}

// Pure policy used by the system-global Mini recognizer. System overlays are
// occluding only when a verified overlay window is actually visible above the
// MeiFlow stable-presentation layer. Occlusion never changes presentation
// state; it only rejects a new Mini touch while the overlay is present.
NS_INLINE BOOL MFSmallWindowClassifySystemOverlayOcclusion(
    BOOL recognizedSystemOverlay,
    BOOL hidden,
    CGFloat alpha,
    CGFloat windowLevel,
    CGFloat stablePresentationBaseWindowLevel
) {
    return recognizedSystemOverlay && !hidden && alpha > 0.01 &&
        windowLevel > stablePresentationBaseWindowLevel;
}

// A retained/visible SBMainSwitcherWindow is not semantic evidence that
// AppSwitcher is active: SpringBoard keeps that window alive during ordinary
// App launches. Only an exact MainTransition Prepare target updates this
// semantic authority. Service combines that authority with the exact
// window's application-key state before visual suppression; neither input is
// sufficient alone. Unknown input preserves the prior state so a malformed
// private-ABI event cannot invent a transition.
NS_INLINE BOOL MFSystemSwitcherActiveAfterPrepare(
    BOOL currentActive,
    BOOL exactEventClass,
    BOOL mainTransition,
    BOOL preparePhase,
    BOOL transitionIdentifierPresent,
    MFSystemSwitcherTargetEnvironmentMode targetMode,
    BOOL * _Nullable classified
) {
    BOOL validTarget = targetMode ==
            MFSystemSwitcherTargetEnvironmentModeAppSwitcher ||
        targetMode == MFSystemSwitcherTargetEnvironmentModeApplication ||
        targetMode == MFSystemSwitcherTargetEnvironmentModeHomeScreen;
    BOOL valid = exactEventClass && mainTransition && preparePhase &&
        transitionIdentifierPresent && validTarget;
    if (classified != NULL) {
        *classified = valid;
    }
    return valid ?
        targetMode == MFSystemSwitcherTargetEnvironmentModeAppSwitcher :
        currentActive;
}

// SBMainSwitcherWindow also becomes application key during ordinary
// Home/App and App/App workspace transitions. It may suppress MeiFlow only
// when the exact transition authority simultaneously proves AppSwitcher is
// the semantic destination. This prevents the B-002 visual gate from hiding
// shells and Launcher controls behind an ordinary fullscreen App.
NS_INLINE BOOL MFSmallWindowSwitcherVisualOcclusionAllowed(
    BOOL authorityResolved,
    BOOL authorityActive,
    BOOL exactApplicationKeyVisualEvidence
) {
    return authorityResolved && authorityActive &&
        exactApplicationKeyVisualEvidence;
}

FOUNDATION_EXPORT NSNotificationName const
    MFSystemAppSwitcherActiveStateDidChangeNotification;
// Emitted for every exact SBTransitionSwitcherModifierEvent MainTransition
// Prepare, even when the AppSwitcher active bit itself did not change. This is
// an observation boundary only; consumers must independently gate any
// mutation against the exact source Scene/presenter.
FOUNDATION_EXPORT NSNotificationName const
    MFSystemMainTransitionPrepareDidObserveNotification;

FOUNDATION_EXPORT NSString *MFFrontmostApplicationResolutionStateName(
    MFFrontmostApplicationResolutionState state
);
FOUNDATION_EXPORT NSString *MFMainDisplayOrientationResolutionStateName(
    MFMainDisplayOrientationResolutionState state
);
FOUNDATION_EXPORT NSString *MFApplicationSceneHandlesResolutionStateName(
    MFApplicationSceneHandlesResolutionState state
);

FOUNDATION_EXPORT UIWindowScene * _Nullable MFMainSpringBoardWindowScene(void);
// Stable MeiFlow presentation windows occupy a narrow tier above fullscreen
// Apps and FloatingDock, and below CoverSheet, Control Center, and LockScreen
// system shells. AppSwitcher uses an orthogonal visual-occlusion gate because
// its transparent regions can reveal a lower-level window.
FOUNDATION_EXPORT CGFloat MFSmallWindowStablePresentationBaseWindowLevel(void);
// Cold-start artwork sits immediately above its Interactive shell during the
// crossfade, while remaining below Mounted and system overlay windows.
// TaskBridge installs the exact SBTransitionSwitcherModifierEvent description
// observer and publishes its ABI contract here. Only a classified
// app-switcher Prepare is positive occlusion evidence; an unavailable observer
// remains diagnostic and must not permanently block every portrait gesture.
FOUNDATION_EXPORT void MFSystemAppSwitcherSetTransitionObserverContract(
    BOOL installed,
    NSString *methodTypes,
    NSString *route
);
FOUNDATION_EXPORT void MFSystemAppSwitcherObserveTransitionDescription(
    NSString *description
);
// Called only after Service has verified that the exact
// SBMainSwitcherWindow became hidden. Hidden is valid negative evidence; a
// visible/key window is diagnostic identity only.
FOUNDATION_EXPORT void MFSystemAppSwitcherObserveSwitcherWindowHidden(void);
FOUNDATION_EXPORT BOOL MFSystemAppSwitcherIsActive(
    BOOL * _Nullable resolved,
    NSDictionary<NSString *, id> * _Nullable * _Nullable details
);
// Read-only live probe for authoritative Switcher state plus the verified
// CoverSheet and Control Center windows. It does not mutate Coordinator,
// Registry, geometry, or input publication state.
FOUNDATION_EXPORT BOOL MFSystemOverlayOccludesStablePresentations(
    NSDictionary<NSString *, id> * _Nullable * _Nullable details
);
// Launcher input is stricter than ordinary App input while the device is
// locked, but an explicitly authenticated unlock must not wait for the
// outgoing SBCoverSheetWindow animation shell to become hidden. Control
// Center, AppSwitcher, unresolved lock state, and every unknown overlay remain
// fail-closed. The visual window-level contract is unchanged.
FOUNDATION_EXPORT BOOL MFSystemOverlayBlocksLauncherInput(
    BOOL explicitlyUnlocked,
    NSDictionary<NSString *, id> * _Nullable * _Nullable details
);
// An initial unlocked sample does not arm the outgoing-CoverSheet exception;
// only an observed locked -> unlocked edge does.
FOUNDATION_EXPORT void MFSystemOverlayObserveLockState(BOOL unlocked);
FOUNDATION_EXPORT void MFSystemOverlayObserveCoverSheetHidden(void);
FOUNDATION_EXPORT void MFSmallWindowSynchronizePreferences(void);
FOUNDATION_EXPORT BOOL MFSmallWindowPreferenceBool(NSString *key,
                                                   BOOL defaultValue);
FOUNDATION_EXPORT CGFloat MFSmallWindowPreferenceCGFloat(NSString *key,
                                                         CGFloat defaultValue);
FOUNDATION_EXPORT void MFSetSmallWindowPreferenceCGFloat(NSString *key,
                                                         CGFloat value);
// All floating Apps share one geometry source. When the global component has
// not been written yet, the first attached App may seed it from its legacy
// per-bundle component so upgrades do not jump before the user's next edit.
FOUNDATION_EXPORT NSString *MFSmallWindowGlobalGeometryPreferenceKey(
    NSString *component
);
FOUNDATION_EXPORT CGFloat MFSmallWindowGlobalGeometryPreferenceCGFloat(
    NSString *component,
    NSString *legacyBundleIdentifier,
    CGFloat defaultValue
);
FOUNDATION_EXPORT void MFSetSmallWindowGlobalGeometryPreferenceCGFloat(
    NSString *component,
    CGFloat value
);
// Commit a related placement and its migration marker as one preference batch.
FOUNDATION_EXPORT BOOL MFSetSmallWindowGlobalGeometryPreferenceValues(
    NSDictionary<NSString *, NSNumber *> *values
);
FOUNDATION_EXPORT UIImage * _Nullable MFApplicationIconImage(
    NSString *bundleIdentifier
);
FOUNDATION_EXPORT BOOL MFSystemWorkspaceOpenContractAvailable(void);
FOUNDATION_EXPORT BOOL MFOpenApplicationWithSystemWorkspace(
    NSString *bundleIdentifier
);
FOUNDATION_EXPORT BOOL MFReturnToHomeScreenForLiveHandoff(
    NSDictionary<NSString *, id> * _Nullable * _Nullable details);
// `animated` lets SpringBoard's switcher carry the App to Home the way its
// own gesture would, including the display's turn back to portrait.
FOUNDATION_EXPORT BOOL MFReturnToHomeScreenForLiveHandoffAnimated(
    BOOL animated, NSDictionary<NSString *, id> * _Nullable * _Nullable details);
FOUNDATION_EXPORT BOOL MFReturnToHomeScreenWithCompletion(
    void (^ _Nullable completion)(void),
    NSDictionary<NSString *, id> * _Nullable * _Nullable details
);
FOUNDATION_EXPORT BOOL MFResolveUniqueApplicationSceneIdentity(
    NSString *bundleIdentifier,
    id _Nullable * _Nullable scene,
    id _Nullable * _Nullable sceneHandle,
    id _Nullable * _Nullable clientProcess,
    NSDictionary<NSString *, id> * _Nullable * _Nullable details
);
FOUNDATION_EXPORT MFFrontmostApplicationResolutionState
MFResolveFrontmostApplication(
    NSString * _Nullable * _Nullable bundleIdentifier,
    NSDictionary<NSString *, id> * _Nullable * _Nullable details
);
// Reads SpringBoard-owned main-display orientation evidence. Every private
// selector is type-checked before invocation; conflicting valid sources fail
// closed instead of guessing portrait or landscape.
FOUNDATION_EXPORT MFMainDisplayOrientationResolutionState
MFResolveMainDisplayOrientation(
    NSDictionary<NSString *, id> * _Nullable * _Nullable details
);
// Resolves the concrete main-display interface orientation. Unlike the
// portrait/landscape-family resolver above, this fails closed when otherwise
// valid sources disagree about left versus right (or upright versus upside
// down). The exact value is required before translating physical screen edges
// into a SpringBoard-owned overlay coordinate space.
FOUNDATION_EXPORT BOOL MFResolveMainDisplayInterfaceOrientation(
    NSInteger * _Nullable orientation,
    NSDictionary<NSString *, id> * _Nullable * _Nullable details
);
// The last landscape orientation the resolver above returned (3 or 4), or 0.
// SpringBoard's UIDevice orientation is not maintained; this is what the main
// display was last turned to, which a landscape App returns to.
FOUNDATION_EXPORT NSInteger MFLastLandscapeMainDisplayInterfaceOrientation(void);
// Called with every resolved main-display orientation (the launcher refreshes
// on each front-display change).
FOUNDATION_EXPORT void MFNoteMainDisplayInterfaceOrientation(NSInteger orientation);
FOUNDATION_EXPORT NSDictionary<NSString *, id> *
MFApplicationSceneLifecycleSnapshot(id _Nullable scene);
FOUNDATION_EXPORT id _Nullable MFMainDisplayIdentity(void);
FOUNDATION_EXPORT BOOL MFRegisterSystemGlobalGestureRecognizer(
    UIGestureRecognizer *gestureRecognizer,
    NSDictionary<NSString *, id> * _Nullable * _Nullable details
);
FOUNDATION_EXPORT NSString *MFFrontmostApplicationBundleIdentifier(void);

NS_ASSUME_NONNULL_END
