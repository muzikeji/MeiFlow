#ifndef MF_FULLSCREEN_SHRINK_GESTURE_GEOMETRY_H
#define MF_FULLSCREEN_SHRINK_GESTURE_GEOMETRY_H

#include <stdbool.h>

typedef struct {
    double x;
    double y;
} MFFullscreenShrinkPoint;

typedef struct {
    double width;
    double height;
} MFFullscreenShrinkDisplay;

typedef enum {
    MFFullscreenShrinkIntentPending = 0,
    MFFullscreenShrinkIntentRejected = 1,
    MFFullscreenShrinkIntentCommitLeft = 2,
    MFFullscreenShrinkIntentCommitRight = 3
} MFFullscreenShrinkIntent;

// The direct Fullscreen -> Mini gesture deliberately excludes the physical
// bottom corners. Those corners belong to the independent Flyme app launcher.
// A candidate begins only in the portrait Home-indicator band between them.
bool MFFullscreenShrinkStartIsEligible(
    MFFullscreenShrinkPoint start,
    MFFullscreenShrinkDisplay display,
    double bottomBandHeight,
    double excludedCornerRadius
);

// This classifier is intentionally conservative. A normal vertical Home
// swipe remains Pending for its entire path. Only an unambiguous diagonal
// trajectory into the left/right target region commits; malformed, downward,
// or strongly horizontal paths reject early.
MFFullscreenShrinkIntent MFFullscreenShrinkIntentForMotion(
    MFFullscreenShrinkPoint start,
    MFFullscreenShrinkPoint current,
    MFFullscreenShrinkDisplay display
);

#endif
