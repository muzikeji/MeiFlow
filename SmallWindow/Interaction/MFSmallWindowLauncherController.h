#import <Foundation/Foundation.h>

#import "MFSmallWindowRequest.h"

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSUInteger, MFSmallWindowLauncherMiniAnchorSide) {
    MFSmallWindowLauncherMiniAnchorSideLeft = 0,
    MFSmallWindowLauncherMiniAnchorSideRight
};

typedef NS_ENUM(NSUInteger, MFSmallWindowLauncherOrientationEvidence) {
    MFSmallWindowLauncherOrientationEvidenceUnresolved = 0,
    MFSmallWindowLauncherOrientationEvidencePortrait,
    MFSmallWindowLauncherOrientationEvidenceLandscape,
    MFSmallWindowLauncherOrientationEvidenceConflict
};

typedef NS_ENUM(NSUInteger, MFSmallWindowLauncherFrontmostState) {
    MFSmallWindowLauncherFrontmostStateUnresolved = 0,
    MFSmallWindowLauncherFrontmostStateHome,
    MFSmallWindowLauncherFrontmostStateApplication
};

typedef struct {
    BOOL resolved;
    BOOL landscape;
} MFSmallWindowLauncherOrientationDecision;

static inline MFSmallWindowLauncherOrientationDecision
MFSmallWindowLauncherOrientationDecisionForEvidence(
    MFSmallWindowLauncherOrientationEvidence systemEvidence,
    MFSmallWindowLauncherFrontmostState frontmostState,
    BOOL bridgeResolved,
    BOOL bridgeLandscape
) {
    MFSmallWindowLauncherOrientationDecision decision = { NO, NO };
    // iPhone Home is the authoritative portrait owner. During App -> Home the
    // orientation accessors can trail the front-display commit by one frame.
    if (frontmostState == MFSmallWindowLauncherFrontmostStateHome) {
        decision.resolved = YES;
        return decision;
    }
    if (systemEvidence ==
            MFSmallWindowLauncherOrientationEvidenceConflict) {
        return decision;
    }
    if (systemEvidence ==
            MFSmallWindowLauncherOrientationEvidencePortrait ||
        systemEvidence ==
            MFSmallWindowLauncherOrientationEvidenceLandscape) {
        decision.resolved = YES;
        decision.landscape = systemEvidence ==
            MFSmallWindowLauncherOrientationEvidenceLandscape;
        return decision;
    }
    if (frontmostState ==
            MFSmallWindowLauncherFrontmostStateApplication &&
        bridgeResolved) {
        decision.resolved = YES;
        decision.landscape = bridgeLandscape;
    }
    return decision;
}

static inline BOOL MFSmallWindowLauncherPortraitCornerGestureAllowed(
    MFSmallWindowLauncherOrientationDecision decision,
    BOOL smallWindowEnabled,
    BOOL edgeGestureEnabled,
    BOOL hiddenForActiveWindow,
    BOOL fanMenuVisible,
    BOOL appPanelVisible,
    BOOL locked
) {
    return decision.resolved && !decision.landscape &&
        smallWindowEnabled && edgeGestureEnabled &&
        !hiddenForActiveWindow && !fanMenuVisible && !appPanelVisible &&
        !locked;
}

typedef struct {
    BOOL fanVisible;
    BOOL fanDismissalInFlight;
    BOOL morePanelVisible;
    BOOL pandaVisible;
    BOOL landscapeRailVisible;
    BOOL systemOccluded;
    BOOL locked;
    BOOL hiddenForActiveWindow;
} MFSmallWindowLauncherVisualWindowState;

static inline BOOL MFSmallWindowLauncherVisualWindowShouldBeVisible(
    MFSmallWindowLauncherVisualWindowState state
) {
    BOOL blocked = state.systemOccluded || state.locked ||
        state.hiddenForActiveWindow;
    BOOL ownsVisual = state.fanVisible || state.fanDismissalInFlight ||
        state.morePanelVisible || state.pandaVisible ||
        state.landscapeRailVisible;
    return !blocked && ownsVisual;
}

typedef struct {
    NSUInteger generation;
    NSUInteger activeGeneration;
} MFSmallWindowLauncherFanDismissalState;

static inline NSUInteger MFSmallWindowLauncherFanDismissalNextGeneration(
    MFSmallWindowLauncherFanDismissalState *state
) {
    state->generation += 1;
    if (state->generation == 0) {
        state->generation = 1;
    }
    return state->generation;
}

static inline NSUInteger MFSmallWindowLauncherFanDismissalBegin(
    MFSmallWindowLauncherFanDismissalState *state,
    BOOL hasButtons,
    BOOL animated
) {
    if (!hasButtons) {
        return 0;
    }
    NSUInteger generation = MFSmallWindowLauncherFanDismissalNextGeneration(
        state);
    state->activeGeneration = animated ? generation : 0;
    return animated ? generation : 0;
}

static inline void MFSmallWindowLauncherFanDismissalInvalidate(
    MFSmallWindowLauncherFanDismissalState *state
) {
    MFSmallWindowLauncherFanDismissalNextGeneration(state);
    state->activeGeneration = 0;
}

static inline BOOL MFSmallWindowLauncherFanDismissalComplete(
    MFSmallWindowLauncherFanDismissalState *state,
    NSUInteger generation
) {
    if (generation == 0 || state->activeGeneration != generation) {
        return NO;
    }
    state->activeGeneration = 0;
    return YES;
}

static inline BOOL MFSmallWindowLauncherFanDismissalIsInFlight(
    MFSmallWindowLauncherFanDismissalState state
) {
    return state.activeGeneration != 0;
}

typedef void (^MFSmallWindowLaunchHandler)(
    NSString *bundleIdentifier,
    MFSmallWindowRequestSource source,
    MFSmallWindowLauncherMiniAnchorSide anchorSide,
    BOOL anchorSideValid
);
typedef void (^MFSmallWindowLauncherInteractionHandler)(
    NSString *event,
    NSDictionary<NSString *, id> *details
);


// The persistent shells and visible Launcher controls share one narrow
// MeiFlow tier above the verified FloatingDock level. Launcher baseline stays
// below that tier because its window is transparent; visible controls receive
// a small in-tier offset so an existing shell cannot cover their buttons.
// Keeping this policy pure makes the z-order contract host-testable.
typedef NS_OPTIONS(NSUInteger, MFSmallWindowLauncherWindowLevelState) {
    MFSmallWindowLauncherWindowLevelStateNone = 0,
    MFSmallWindowLauncherWindowLevelStatePortraitFan = 1 << 0,
    MFSmallWindowLauncherWindowLevelStateAppPanel = 1 << 1,
    MFSmallWindowLauncherWindowLevelStateLandscapePanda = 1 << 2,
    MFSmallWindowLauncherWindowLevelStateInteractionBlocked = 1 << 3
};

static inline double MFSmallWindowLauncherWindowLevelOffsetForState(
    MFSmallWindowLauncherWindowLevelState state
) {
    MFSmallWindowLauncherWindowLevelState interactiveStates =
        MFSmallWindowLauncherWindowLevelStatePortraitFan |
        MFSmallWindowLauncherWindowLevelStateAppPanel |
        MFSmallWindowLauncherWindowLevelStateLandscapePanda;
    BOOL blocked = (state &
        MFSmallWindowLauncherWindowLevelStateInteractionBlocked) != 0;
    BOOL interactionVisible = (state & interactiveStates) != 0;
    // Relative topology inside the shared above-Dock tier: transparent
    // baseline -1.0 < Interactive 0.0 < startup 0.01 < Mounted 0.02 < visible
    // Launcher interaction 0.04. AppSwitcher is handled by an orthogonal
    // semantic alpha/input gate rather than numeric ordering.
    return !blocked && interactionVisible ? 0.04 : -1.0;
}

static inline double MFSmallWindowLauncherWindowLevelForState(
    MFSmallWindowLauncherWindowLevelState state,
    double stablePresentationBaseWindowLevel,
    BOOL visibleDockLevelAvailable,
    double visibleDockWindowLevel
) {
    BOOL blocked = (state &
        MFSmallWindowLauncherWindowLevelStateInteractionBlocked) != 0;
    if (blocked) {
        return stablePresentationBaseWindowLevel - 1.0;
    }
    if ((state & MFSmallWindowLauncherWindowLevelStatePortraitFan) != 0) {
        // 25 is the verified active SBFloatingDockWindow tier on the target.
        // Keep the floor even if the Dock raises its assertion after fan-open;
        // a live higher value, when present, remains authoritative.
        double dockLevel = visibleDockLevelAvailable
            ? visibleDockWindowLevel : 25.0;
        if (dockLevel < 25.0) {
            dockLevel = 25.0;
        }
        double sharedTemporaryLevel =
            stablePresentationBaseWindowLevel + 0.04;
        double aboveDockLevel = dockLevel + 0.01;
        return sharedTemporaryLevel > aboveDockLevel
            ? sharedTemporaryLevel : aboveDockLevel;
    }
    return stablePresentationBaseWindowLevel +
        MFSmallWindowLauncherWindowLevelOffsetForState(state);
}

@class MFFullscreenShrinkGestureRecognizer;
@interface MFSmallWindowLauncherController : NSObject
@property (nonatomic, copy, nullable) void (^fullscreenShrinkProgressHandler)(MFFullscreenShrinkGestureRecognizer *gesture);
// Before the Home gesture is cancelled for a committed shrink intent. YES
// defers that cancellation to the takeover's live hand-over.
@property (nonatomic, copy, nullable) BOOL (^fullscreenShrinkIntentWillCommitHandler)(MFFullscreenShrinkGestureRecognizer *gesture);
// Runs on every touch of a latched candidate before its intent commits.
@property (nonatomic, copy, nullable) void (^fullscreenShrinkCandidateSampleHandler)(MFFullscreenShrinkGestureRecognizer *gesture);

@property (nonatomic, copy, nullable) MFSmallWindowLaunchHandler launchHandler;
@property (nonatomic, copy, nullable) void (^appSelectionExpansionHandler)(BOOL expanded);
@property (nonatomic, assign, readonly) BOOL appSelectionExpanded;
@property (nonatomic, copy, nullable) MFSmallWindowLauncherInteractionHandler
    interactionEventHandler;


- (void)start;
- (void)reloadPreferences;
- (NSArray<NSValue *> *)globalManagementInputRects;
- (void)refreshOrientationForReason:(NSString *)reason;
- (void)setHiddenForActiveWindow:(BOOL)hidden;
- (void)setLandscapeQuickSessionDockVisible:(BOOL)visible;
// Tracks a backend owner transaction for diagnostics and non-launch actions.
// App-launch gestures remain responsive and submit a latest-wins intent to the
// root router, which defers Scene mutation until the transaction is safe.
- (void)setInputSuppressedForTransition:(BOOL)suppressed;
/// Orthogonal visual/input occlusion for AppSwitcher. This never dismisses the
/// More page or changes its catalog/edit/scroll state.
- (void)setSystemSwitcherVisuallyOccluded:(BOOL)occluded
                                   reason:(NSString *)reason;
- (NSDictionary<NSString *, id> *)diagnosticSnapshot;

@end

NS_ASSUME_NONNULL_END
