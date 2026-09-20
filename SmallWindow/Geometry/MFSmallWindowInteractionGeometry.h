#ifndef MF_SMALL_WINDOW_INTERACTION_GEOMETRY_H
#define MF_SMALL_WINDOW_INTERACTION_GEOMETRY_H

#include <stdbool.h>

// Lightweight and Mini are different product modes, not two points on one
// continuous resize range. Keep a visible hard gap so persisted Lightweight
// geometry can never masquerade as a Mini affordance.
#define MF_SMALL_WINDOW_LIGHTWEIGHT_MINIMUM_SCALE 0.70
#define MF_SMALL_WINDOW_MINI_SCALE 0.34

// Interaction chrome is authored in the surface's local coordinate space and
// multiplied by the current presentation scale. The top move band keeps 20pt
// above the visual edge and 20pt below it at scale 1.0. Each resize corner is
// an L made from two arms that follow the side and content-bottom edges instead
// of consuming a full rectangle.
#define MF_SMALL_WINDOW_TOP_MOVE_DEPTH 40.0
#define MF_SMALL_WINDOW_TOP_MOVE_OUTSIDE_DEPTH 20.0
#define MF_SMALL_WINDOW_BOTTOM_ACTION_DEPTH 52.0
#define MF_SMALL_WINDOW_BOTTOM_ACTION_OUTSIDE_DEPTH 8.0
#define MF_SMALL_WINDOW_CORNER_RESIZE_EXTENT 64.0
#define MF_SMALL_WINDOW_CORNER_RESIZE_ARM_THICKNESS 20.0

// The keyboard carrier's initial viewport is calibrated from the confirmed
// 393x852 portrait reference image. Values scale with the physical screen so
// the keyboard remains fully on-screen on other portrait devices.
#define MF_KEYBOARD_CARRIER_REFERENCE_SCREEN_WIDTH 393.0
#define MF_KEYBOARD_CARRIER_REFERENCE_SCREEN_HEIGHT 852.0
#define MF_KEYBOARD_CARRIER_REFERENCE_HORIZONTAL_INSET 17.0
#define MF_KEYBOARD_CARRIER_REFERENCE_HEIGHT 254.2536047
#define MF_KEYBOARD_CARRIER_REFERENCE_BOTTOM_INSET 12.0
#define MF_KEYBOARD_CARRIER_REFERENCE_NATIVE_HEIGHT 278.3333333
#define MF_KEYBOARD_CARRIER_MINIMUM_PRESENTATION_HEIGHT 96.0
#define MF_KEYBOARD_CARRIER_MINIMUM_PRESENTATION_WIDTH_RATIO 0.50
#define MF_KEYBOARD_CARRIER_MAXIMUM_BOTTOM_GAP 2.0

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
    MFSmallWindowInteractionRect bottomLeftResizeVertical;
    MFSmallWindowInteractionRect bottomLeftResizeHorizontal;
    MFSmallWindowInteractionRect bottomRightResizeVertical;
    MFSmallWindowInteractionRect bottomRightResizeHorizontal;
} MFSmallWindowInteractionRegions;

typedef struct {
    MFSmallWindowInteractionRect visualFrame;
    MFSmallWindowInteractionRect hitFrame;
} MFSmallWindowLauncherItemLayout;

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
    bool startedAtTopAnchor,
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

// Mini follows the finger in both axes and settles on the nearest horizontal
// edge while retaining its clamped height. Upward close remains available only
// when the gesture began from the exact top anchor; outward hide stays sticky.
MFSmallWindowMiniReleaseAction MFSmallWindowMiniReleaseActionForGesture(
    bool startedOnLeft,
    bool startedAtTopAnchor,
    MFSmallWindowInteractionPoint translation,
    MFSmallWindowInteractionPoint velocity,
    MFSmallWindowInteractionPoint releasedCenter,
    MFSmallWindowInteractionRect screenBounds,
    double miniHalfWidth
);

MFSmallWindowInteractionRegions MFSmallWindowInteractionRegionsForVisualFrame(
    MFSmallWindowInteractionRect visualFrame,
    MFSmallWindowInteractionRect screenBounds,
    double presentationScale
);

// The shell may contain chrome below App content. Keep the top and bottom-bar
// contracts on visualFrame, but anchor both corner L regions to cornerFrame.
MFSmallWindowInteractionRegions MFSmallWindowInteractionRegionsForVisualFrames(
    MFSmallWindowInteractionRect visualFrame,
    MFSmallWindowInteractionRect cornerFrame,
    MFSmallWindowInteractionRect screenBounds,
    double presentationScale
);

MFSmallWindowInteractionRect MFKeyboardCarrierDefaultVisualFrame(
    MFSmallWindowInteractionRect screenBounds,
    MFSmallWindowInteractionRect reportedKeyboardFrame
);

// UIKit first publishes a bottom accessory/safe-area strip while InputUI is
// still creating the real keyboard. Do not externalize that transient strip;
// wait for a bottom-anchored presentation frame large enough to carry keys.
bool MFKeyboardCarrierFrameIsPresentationReady(
    MFSmallWindowInteractionRect screenBounds,
    MFSmallWindowInteractionRect reportedKeyboardFrame
);

// Some Apps publish only their logical intersection while the shared system
// keyboard host still renders the full portrait keyboard. Expand short source
// crops to the confirmed iOS 17.1.1 system-keyboard baseline, anchored to the
// physical bottom, so every App exposes the same native host slice to the
// carrier. App-specific accessory height must not change the product keyboard.
MFSmallWindowInteractionRect MFKeyboardCarrierNormalizedSourceFrame(
    MFSmallWindowInteractionRect sourceWindowBounds,
    MFSmallWindowInteractionRect reportedSourceKeyboardFrame
);

// Maps a keyboard rectangle from its source window into the untransformed
// keyboard-host bounds. The carrier must not inherit an App small-window
// transform when it externalizes the system keyboard host.
MFSmallWindowInteractionRect MFKeyboardCarrierNativeKeyboardFrame(
    MFSmallWindowInteractionRect sourceWindowBounds,
    MFSmallWindowInteractionRect sourceKeyboardFrame,
    MFSmallWindowInteractionRect hostBounds
);

// Returns the visual and hit-test frames for one item in the portrait Flyme
// launcher. Item zero is the fixed same-side More pivot inside the reference
// curve. Up to five quick Apps occupy a physical-corner-centered arc:
// persisted App 1 is always the upper endpoint, and the remaining Added order
// proceeds downward. The left-bottom layout is the exact horizontal mirror of
// the measured right reference. The lower endpoint keeps the same physical
// visual margin as App 1 keeps from its side edge. Visuals may overlap the Dock
// but stay on the physical display; magnetic hit frames clip to that display.
MFSmallWindowLauncherItemLayout MFSmallWindowLauncherItemLayoutForIndex(
    MFSmallWindowInteractionRect screenBounds,
    MFSmallWindowInteractionRect safeBounds,
    bool leftSide,
    unsigned long itemIndex,
    unsigned long itemCount,
    double itemExtent,
    double hitExpansion
);

// Compatibility helper for callers that only need the visual frame.
MFSmallWindowInteractionRect MFSmallWindowLauncherItemFrame(
    MFSmallWindowInteractionRect screenBounds,
    MFSmallWindowInteractionRect safeBounds,
    bool leftSide,
    unsigned long itemIndex,
    unsigned long itemCount,
    double itemExtent
);

// Native keyboard crop uses the client reference; placement uses the physical display.
MFSmallWindowInteractionRect MFKeyboardCarrierVisualFrameForReference(
    MFSmallWindowInteractionRect displayBounds,
    MFSmallWindowInteractionRect referenceBounds,
    MFSmallWindowInteractionRect keyboardFrame);

#endif
