#ifndef MF_SMALL_WINDOW_LIGHTWEIGHT_GEOMETRY_H
#define MF_SMALL_WINDOW_LIGHTWEIGHT_GEOMETRY_H

#include <stdbool.h>
#include "MFSmallWindowInteractionGeometry.h"

#define MF_SMALL_WINDOW_LIGHTWEIGHT_MAXIMUM_SCALE 1.12
#define MF_SMALL_WINDOW_LIGHTWEIGHT_INDICATOR_TOP_SPACING 10.0
#define MF_SMALL_WINDOW_LIGHTWEIGHT_INDICATOR_HEIGHT 4.0
#define MF_SMALL_WINDOW_LIGHTWEIGHT_INDICATOR_BOTTOM_SPACING 10.0

typedef struct {
    double x;
    double y;
    double width;
    double height;
} MFSmallWindowGeometryRect;

typedef struct {
    double width;
    double height;
} MFSmallWindowGeometrySize;

typedef struct {
    double top;
    double left;
    double bottom;
    double right;
} MFSmallWindowGeometryInsets;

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
