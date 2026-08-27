#ifndef MF_SMALL_WINDOW_PRESENTATION_GEOMETRY_H
#define MF_SMALL_WINDOW_PRESENTATION_GEOMETRY_H

#include "MFSmallWindowGeometryTypes.h"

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
    double chromeHeight;
} MFSmallWindowPresentationGeometry;

// One aspect-fit geometry engine for every combination of physical display and
// target Scene aspect. Display aspect selects only the product slot/rails;
// nativeContentSize exclusively controls App content aspect. The result never
// crops or non-uniformly scales the system presentation view.
MFSmallWindowPresentationGeometry MFSmallWindowCalculatePresentationGeometry(
    MFSmallWindowGeometryRect displayBounds,
    MFSmallWindowGeometryRect physicalSafeBounds,
    MFSmallWindowGeometrySize nativeContentSize,
    double requestedLightweightScale,
    double centerXRatio,
    double centerYRatio,
    double miniCenterYRatio
);

#endif
