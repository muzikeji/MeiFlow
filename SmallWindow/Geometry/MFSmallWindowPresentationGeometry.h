#ifndef MF_SMALL_WINDOW_PRESENTATION_GEOMETRY_H
#define MF_SMALL_WINDOW_PRESENTATION_GEOMETRY_H

#include "MFSmallWindowGeometryTypes.h"
// Motion is the time half of the presentation contract.
#include "MFSmallWindowMotion.h"

typedef struct {
    bool valid;
    bool displayLandscape;
    bool targetLandscape;
    MFSmallWindowGeometryRect displayBounds;
    MFSmallWindowGeometryRect physicalSafeBounds;
    MFSmallWindowGeometrySize nativeContentSize;
    MFSmallWindowGeometryRect availableSlotFrame;
    MFSmallWindowGeometryRect pandaRailFrame;
    MFSmallWindowGeometryRect launcherRailFrame;
    MFSmallWindowGeometryRect quickDockRailFrame;
    MFSmallWindowGeometryRect contentVisualFrame;
    MFSmallWindowGeometryRect shellVisualFrame;
    MFSmallWindowGeometrySize contentSize;
    MFSmallWindowGeometrySize shellSize;
    MFSmallWindowGeometryPoint lightweightCenter;
    MFSmallWindowGeometryPoint miniLeftCenter;
    MFSmallWindowGeometryPoint miniRightCenter;
    double nativeToCardScale;
    double lightweightRoleScale;
    double miniRoleScale;
    // Chrome thickness: right only for portrait content in a landscape display.
    double chromeHeight;
    // Effective portrait-reference avatar size on the physical landscape rail.
    // Used by both placement and rendering so visible spacing has one definition.
    double landscapeDockAvatarDiameter;
    double landscapeDockVisibleGap;
} MFSmallWindowPresentationGeometry;

// Upgrade only saved positions matching the old default slot. Hand-dragged
// positions and already migrated profiles remain authoritative.
typedef struct {
    bool valid;
    bool migratedLegacyDefault;
    double centerX;
    double previousVisibleGap;
    double visibleGap;
} MFSmallWindowLandscapeRestoredPlacement;

MFSmallWindowLandscapeRestoredPlacement MFSmallWindowResolveLandscapeRestoredPlacement(
    MFSmallWindowPresentationGeometry geometry,
    double savedCenterXRatio,
    double roleScale,
    double horizontalGapRevision
);

typedef struct {
    bool displayBasisStable;
    bool geometryValid;
    bool presentationCanvasReady;
    bool displayLandscape;
    bool targetConstrained;
    bool targetLandscape;
    bool landscapeWorkspaceActive;
    bool portraitLandscapeCardActive;
    bool deferredReflowPending;
} MFSmallWindowDisplayWorkspaceContractState;

// One aspect-fit geometry engine for every combination of physical display and
// target Scene aspect. Display aspect selects only the product slot/rails;
// nativeContentSize exclusively controls App content aspect. The result never
// crops or non-uniformly scales the system presentation view.
#include <math.h>
// 460 (B34): the root-view-to-display mapping of the last committed landscape
// layout compared with the current one. A rotation that completes after an
// early reflow turns identity into 180° and must relayout; sub-point noise
// from the coordinate conversion is not a change.
static inline bool MFSmallWindowRotationBasisAgrees(double a1, double b1, double c1, double d1,
                                                    double a2, double b2, double c2, double d2) {
    if (!isfinite(a1) || !isfinite(b1) || !isfinite(c1) || !isfinite(d1) ||
        !isfinite(a2) || !isfinite(b2) || !isfinite(c2) || !isfinite(d2)) return false;
    return fabs(a1 - a2) <= 0.01 && fabs(b1 - b2) <= 0.01 && fabs(c1 - c2) <= 0.01 && fabs(d1 - d2) <= 0.01;
}
static inline bool MFSmallWindowUsesRightSideChrome(bool displayLandscape, bool targetLandscape) {
    return displayLandscape && !targetLandscape;
}

MFSmallWindowPresentationGeometry MFSmallWindowCalculatePresentationGeometry(
    MFSmallWindowGeometryRect displayBounds,
    MFSmallWindowGeometryRect physicalSafeBounds,
    MFSmallWindowGeometrySize nativeContentSize,
    double requestedLightweightScale,
    double centerXRatio,
    double centerYRatio,
    double miniCenterYRatio
);

bool MFSmallWindowDisplayWorkspaceContractSatisfied(
    MFSmallWindowDisplayWorkspaceContractState state
);

bool MFSmallWindowShouldReplayDeferredDisplayWorkspaceReflow(
    bool transitionWasActive,
    bool transitionIsActive,
    bool deferredReflowPending
);

bool MFSmallWindowShouldAwaitStableDisplayBasisBeforeBootstrapCommit(
    bool bootstrapHandoffActive,
    bool displayBasisStable
);

// Direct cold startup can receive SpringBoard's native placeholder before the
// interface-orientation API becomes authoritative.  This admits only the
// visual shell's provisional landscape layout; Scene/input readiness remains
// governed by the normal stable-display contracts.
bool MFSmallWindowShouldUseProvisionalColdLandscapeWorkspace(
    bool directColdStartup,
    bool displayBasisStable,
    bool displayLandscape,
    bool displayCoordinateMappingReady,
    bool landscapeGeometryValid
);

#endif
