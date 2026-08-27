#ifndef MF_SMALL_WINDOW_LIGHTWEIGHT_GEOMETRY_H
#define MF_SMALL_WINDOW_LIGHTWEIGHT_GEOMETRY_H

#include <stdbool.h>
#include "MFSmallWindowGeometryTypes.h"
#include "MFSmallWindowInteractionGeometry.h"
#include "MFSmallWindowPresentationMetrics.h"

typedef struct {
    bool valid;
    double scale;
    double shellCenterX;
    double shellCenterY;
    MFSmallWindowGeometrySize contentSize;
    MFSmallWindowGeometrySize shellSize;
    MFSmallWindowGeometryRect shellVisualFrame;
    MFSmallWindowGeometryRect contentVisualFrame;
} MFSmallWindowLightweightGeometry;

// This is the single pure geometry contract for both the cold-start
// representation and the final Lightweight shell. `nativeContentSize` is the
// unscaled system presentation view size. The bottom indicator occupies the
// remaining transparent shell height below `contentSize`.
MFSmallWindowLightweightGeometry MFSmallWindowCalculateLightweightGeometry(
    MFSmallWindowGeometryRect sceneBounds,
    MFSmallWindowGeometryInsets safeInsets,
    MFSmallWindowGeometrySize nativeContentSize,
    double requestedScale,
    double centerXRatio,
    double centerYRatio
);

double MFSmallWindowGeometryRectMaximumDelta(
    MFSmallWindowGeometryRect first,
    MFSmallWindowGeometryRect second
);

#endif
