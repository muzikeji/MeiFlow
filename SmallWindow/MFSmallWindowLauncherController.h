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

// Offsets are relative to the shared stable-presentation base, not Alert.
// Launcher normally stays behind every MeiFlow shell. It is promoted only
// while one of its own visible controls is accepting input, and even then
// remains below Switcher/CoverSheet/Control Center/LockScreen. Keeping this
// pure policy in the Foundation-only header makes the z-order contract
// executable without constructing UIKit windows in the host-side test suite.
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
    // Relative topology: baseline -1.0 < Interactive 0.0 < startup 0.01 <
    // Mounted 0.02 < temporary launcher interaction 0.04. While AppSwitcher
    // is visible, the shared base is derived from its live UIWindow level so
    // even the temporary launcher tier remains strictly below that window.
    return !blocked && interactionVisible ? 0.04 : -1.0;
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
