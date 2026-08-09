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
    BOOL inputSuppressedForTransition,
    BOOL fanMenuVisible,
    BOOL appPanelVisible,
    BOOL locked
) {
    return decision.resolved && !decision.landscape &&
        smallWindowEnabled && edgeGestureEnabled &&
        !hiddenForActiveWindow && !inputSuppressedForTransition &&
        !fanMenuVisible && !appPanelVisible && !locked;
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
typedef void (^MFSmallWindowFullscreenShrinkHandler)(
    NSString *bundleIdentifier,
    MFSmallWindowLauncherMiniAnchorSide side
);

// The launcher normally stays behind every MeiFlow shell. It is promoted only
// while one of its own visible controls is accepting input. Keeping this pure
// policy in the Foundation-only header makes the z-order contract executable
// without constructing UIKit windows in the host-side test suite.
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
    // Shells occupy Alert-1.0 through Alert-0.99 and the short-lived startup
    // cover occupies Alert-0.5. Alert-0.25 is above MeiFlow-owned content but
    // remains below the system Alert level; it is never used persistently.
    return !blocked && interactionVisible ? -0.25 : -2.0;
}

@interface MFSmallWindowLauncherController : NSObject

@property (nonatomic, copy, nullable) MFSmallWindowLaunchHandler launchHandler;
@property (nonatomic, copy, nullable) MFSmallWindowLauncherInteractionHandler
    interactionEventHandler;
// Experimental and preference-gated off by default until delayed ownership of
// the native Home gesture has passed the explicit on-device regression gate.
@property (nonatomic, copy, nullable) MFSmallWindowFullscreenShrinkHandler
    fullscreenShrinkHandler;

- (void)start;
- (void)reloadPreferences;
- (void)refreshOrientationForReason:(NSString *)reason;
- (void)setHiddenForActiveWindow:(BOOL)hidden;
// Keeps the launcher visible while an owner-transfer transaction is running,
// but prevents a second gesture/orb commit from replacing that transaction.
- (void)setInputSuppressedForTransition:(BOOL)suppressed;
- (NSDictionary<NSString *, id> *)diagnosticSnapshot;

@end

NS_ASSUME_NONNULL_END
