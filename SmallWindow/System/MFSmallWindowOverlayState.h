// System overlay evidence for the small window (audit D2, 2026-10-22):
// AppSwitcher transition authority, CoverSheet / Control Center occlusion,
// the lock-state edge that arms the authenticated-unlock grace. Observed
// facts only; nothing here mutates presentation state.
#import <Foundation/Foundation.h>
#if __has_include(<UIKit/UIKit.h>)
#import <UIKit/UIKit.h>
#else
@class UIImage;
@class UIGestureRecognizer;
@class UIWindowScene;
#endif

#import "MFSmallWindowSystemAdaptation.h"

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSUInteger, MFSystemSwitcherTargetEnvironmentMode) {
    MFSystemSwitcherTargetEnvironmentModeUnrecognized = 0,
    MFSystemSwitcherTargetEnvironmentModeAppSwitcher,
    MFSystemSwitcherTargetEnvironmentModeApplication,
    MFSystemSwitcherTargetEnvironmentModeHomeScreen
};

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

NS_ASSUME_NONNULL_END
