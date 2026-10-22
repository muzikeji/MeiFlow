// SpringBoard adaptation for the small window (audit D2, 2026-10-22): the
// private-API reads and calls that every SmallWindow layer may use — main
// window scene and presentation window level, workspace open and return to
// Home, application scene identity and lifecycle snapshots, main-display
// orientation, system gesture registration, icons. It depends on Runtime and
// Geometry only. The overlay evidence and the preferences are separate units.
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
