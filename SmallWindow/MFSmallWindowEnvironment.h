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

// Verified target-device bands are Fullscreen App=1 and Switcher=5.  Keep
// every MeiFlow stable tier just below Switcher while remaining above App.
// The helper is pure so the complete tier ordering is regression-testable on
// macOS without linking SpringBoard/UIKit runtime code.
NS_INLINE CGFloat MFSmallWindowStablePresentationBaseForVerifiedLevels(
    CGFloat fullscreenApplicationWindowLevel,
    CGFloat switcherWindowLevel
) {
    const CGFloat systemShellClearance = 0.10;
    CGFloat candidate = switcherWindowLevel - systemShellClearance;
    return MAX(candidate,
               fullscreenApplicationWindowLevel + systemShellClearance);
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
// Stable MeiFlow presentation windows remain above fullscreen Apps and below
// Switcher, CoverSheet, Control Center, and LockScreen system shells.
FOUNDATION_EXPORT CGFloat MFSmallWindowStablePresentationBaseWindowLevel(void);
// Cold-start artwork sits immediately above its Interactive shell during the
// crossfade, while remaining below Mounted and system overlay windows.
FOUNDATION_EXPORT CGFloat MFSmallWindowStartupRepresentationWindowLevel(void);
// Read-only live probe for the Switcher, CoverSheet, and Control Center window
// classes verified on the target SpringBoard. It does not mutate Coordinator,
// Registry, geometry, or input publication state.
FOUNDATION_EXPORT BOOL MFSystemOverlayOccludesStablePresentations(
    NSDictionary<NSString *, id> * _Nullable * _Nullable details
);
FOUNDATION_EXPORT void MFSmallWindowSynchronizePreferences(void);
FOUNDATION_EXPORT BOOL MFSmallWindowPreferenceBool(NSString *key,
                                                   BOOL defaultValue);
FOUNDATION_EXPORT CGFloat MFSmallWindowPreferenceCGFloat(NSString *key,
                                                         CGFloat defaultValue);
FOUNDATION_EXPORT NSString *MFSmallWindowPreferenceString(
    NSString *key,
    NSString *defaultValue
);
FOUNDATION_EXPORT void MFSetSmallWindowPreferenceCGFloat(NSString *key,
                                                         CGFloat value);
FOUNDATION_EXPORT UIImage * _Nullable MFMeiFlowBrandImage(void);
FOUNDATION_EXPORT UIImage * _Nullable MFApplicationIconImage(
    NSString *bundleIdentifier
);
FOUNDATION_EXPORT BOOL MFSystemWorkspaceOpenContractAvailable(void);
FOUNDATION_EXPORT BOOL MFOpenApplicationWithSystemWorkspace(
    NSString *bundleIdentifier
);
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
FOUNDATION_EXPORT NSDictionary<NSString *, id> *
MFApplicationSceneLifecycleSnapshot(id _Nullable scene);
FOUNDATION_EXPORT id _Nullable MFMainDisplayIdentity(void);
FOUNDATION_EXPORT BOOL MFRegisterSystemGlobalGestureRecognizer(
    UIGestureRecognizer *gestureRecognizer,
    NSDictionary<NSString *, id> * _Nullable * _Nullable details
);
FOUNDATION_EXPORT NSString *MFFrontmostApplicationBundleIdentifier(void);

NS_ASSUME_NONNULL_END
