#ifndef MF_SMALL_WINDOW_INTERACTION_GEOMETRY_H
#define MF_SMALL_WINDOW_INTERACTION_GEOMETRY_H

#include <stdbool.h>

// Lightweight and Mini are different product modes, not two points on one
// continuous resize range. Keep a visible hard gap so persisted Lightweight
// geometry can never masquerade as a Mini affordance.
#define MF_SMALL_WINDOW_LIGHTWEIGHT_MINIMUM_SCALE 0.70
#define MF_SMALL_WINDOW_MINI_SCALE 0.34

typedef struct {
    double x;
    double y;
} MFSmallWindowInteractionPoint;

typedef struct {
    double x;
    double y;
    double width;
    double height;
} MFSmallWindowInteractionRect;

typedef struct {
    MFSmallWindowInteractionRect top;
    MFSmallWindowInteractionRect bottom;
    MFSmallWindowInteractionRect bottomLeftResize;
    MFSmallWindowInteractionRect bottomRightResize;
} MFSmallWindowInteractionRegions;

typedef struct {
    MFSmallWindowInteractionRect visualFrame;
    MFSmallWindowInteractionRect hitFrame;
} MFFlymeLauncherItemLayout;

typedef enum {
    MFSmallWindowBottomActionNone = 0,
    MFSmallWindowBottomActionFullscreen = 1,
    MFSmallWindowBottomActionMini = 2
} MFSmallWindowBottomAction;

typedef enum {
    MFSmallWindowMiniReleaseActionSettleLeft = 0,
    MFSmallWindowMiniReleaseActionSettleRight = 1,
    MFSmallWindowMiniReleaseActionDockLeft = 2,
    MFSmallWindowMiniReleaseActionDockRight = 3,
    MFSmallWindowMiniReleaseActionHideLeft = 4,
    MFSmallWindowMiniReleaseActionHideRight = 5,
    MFSmallWindowMiniReleaseActionClose = 6
} MFSmallWindowMiniReleaseAction;

bool MFSmallWindowPointIsInBottomCornerRadius(
    MFSmallWindowInteractionPoint point,
    double screenWidth,
    double screenHeight,
    bool leftSide,
    double radius,
    bool rectangular
);

MFSmallWindowBottomAction MFSmallWindowBottomActionForRelease(
    double translationX,
    double translationY,
    double velocityY
);

// Once a white-bar gesture crosses a vertical mode boundary, that first
// intent remains selected until the gesture finishes. Returning the finger
// toward the origin must not silently convert a committed transition into a
// snap-back.
MFSmallWindowBottomAction MFSmallWindowStickyBottomIntentForTranslation(
    MFSmallWindowBottomAction currentIntent,
    double translationX,
    double translationY,
    double threshold
);

// Generic directed-distance latch used by gestures such as the edge capsule:
// after the requested distance is crossed, later retreat cannot clear intent.
bool MFSmallWindowStickyIntentAfterCrossing(
    bool currentIntent,
    double directedDistance,
    double threshold
);

typedef enum {
    MFSmallWindowMiniGestureIntentNone = 0,
    MFSmallWindowMiniGestureIntentClose = 1,
    MFSmallWindowMiniGestureIntentHideLeft = 2,
    MFSmallWindowMiniGestureIntentHideRight = 3,
    MFSmallWindowMiniGestureIntentDockLeft = 4,
    MFSmallWindowMiniGestureIntentDockRight = 5
} MFSmallWindowMiniGestureIntent;

// Mini follows the finger visually, but the first action boundary crossed is
// sticky for the lifetime of that pan. This prevents a valid close/hide/dock
// gesture from snapping back merely because release decelerates or retreats.
MFSmallWindowMiniGestureIntent MFSmallWindowStickyMiniIntentForGesture(
    MFSmallWindowMiniGestureIntent currentIntent,
    bool startedOnLeft,
    MFSmallWindowInteractionPoint translation,
    MFSmallWindowInteractionPoint currentCenter,
    MFSmallWindowInteractionRect screenBounds,
    double miniHalfWidth
);

MFSmallWindowMiniReleaseAction MFSmallWindowMiniReleaseActionForIntent(
    MFSmallWindowMiniGestureIntent intent,
    bool startedOnLeft
);

// Projects a bottom-corner drag onto the shell's diagonal so width and height
// always scale together. The opposite top corner remains the caller's anchor.
double MFSmallWindowScaleForDiagonalResize(
    bool draggingLeftCorner,
    MFSmallWindowInteractionPoint translation,
    double shellWidth,
    double shellHeight,
    double startScale,
    double minimumScale,
    double maximumScale
);

// Mini may follow the finger during a gesture but has no free resting
// position. A release either closes upward, hides outward, switches across
// the display midpoint, or returns to its original top corner.
MFSmallWindowMiniReleaseAction MFSmallWindowMiniReleaseActionForGesture(
    bool startedOnLeft,
    MFSmallWindowInteractionPoint translation,
    MFSmallWindowInteractionPoint velocity,
    MFSmallWindowInteractionPoint releasedCenter,
    MFSmallWindowInteractionRect screenBounds,
    double miniHalfWidth
);

MFSmallWindowInteractionRegions MFSmallWindowInteractionRegionsForVisualFrame(
    MFSmallWindowInteractionRect visualFrame,
    MFSmallWindowInteractionRect screenBounds,
    double edgeDepth,
    double horizontalInset,
    double outsideExpansion
);

// Returns the visual and hit-test frames for one item in the portrait Flyme
// launcher. Item zero is the fixed same-side More pivot inside the reference
// curve. Up to five quick Apps occupy a physical-corner-centered arc:
// persisted App 1 is always the upper endpoint, and the remaining Added order
// proceeds downward. The left-bottom layout is the exact horizontal mirror of
// the measured right reference. The lower endpoint keeps the same physical
// visual margin as App 1 keeps from its side edge. Visuals may overlap the Dock
// but stay on the physical display; magnetic hit frames clip to that display.
MFFlymeLauncherItemLayout MFFlymeLauncherItemLayoutForIndex(
    MFSmallWindowInteractionRect screenBounds,
    MFSmallWindowInteractionRect safeBounds,
    bool leftSide,
    unsigned long itemIndex,
    unsigned long itemCount,
    double itemExtent,
    double hitExpansion
);

// Compatibility helper for callers that only need the visual frame.
MFSmallWindowInteractionRect MFFlymeLauncherItemFrame(
    MFSmallWindowInteractionRect screenBounds,
    MFSmallWindowInteractionRect safeBounds,
    bool leftSide,
    unsigned long itemIndex,
    unsigned long itemCount,
    double itemExtent
);

#endif
