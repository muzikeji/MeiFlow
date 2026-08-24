#ifndef MF_SMALL_WINDOW_LANDSCAPE_WORKSPACE_GEOMETRY_H
#define MF_SMALL_WINDOW_LANDSCAPE_WORKSPACE_GEOMETRY_H

#include <stdbool.h>

#include "MFSmallWindowLightweightGeometry.h"

typedef struct {
    bool valid;
    double contentScale;
    MFSmallWindowGeometryRect pandaRailFrame;
    MFSmallWindowGeometryRect launcherRailFrame;
    MFSmallWindowGeometryRect shellSlotFrame;
    MFSmallWindowGeometryRect contentVisualFrame;
    MFSmallWindowGeometryRect shellVisualFrame;
    MFSmallWindowGeometrySize contentSize;
    MFSmallWindowGeometrySize shellSize;
} MFSmallWindowLandscapeWorkspaceGeometry;

// Physical landscape workspace measured from the accepted 852x393 product
// reference. The rail and shell slot scale with the display, while App content
// always preserves its native aspect inside the shell slot.
MFSmallWindowLandscapeWorkspaceGeometry
MFSmallWindowCalculateLandscapeWorkspaceGeometry(
    MFSmallWindowGeometryRect displayBounds,
    MFSmallWindowGeometrySize nativeContentSize
);

#endif
