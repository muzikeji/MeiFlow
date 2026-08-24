#ifndef MF_SMALL_WINDOW_NATIVE_LANDSCAPE_GEOMETRY_H
#define MF_SMALL_WINDOW_NATIVE_LANDSCAPE_GEOMETRY_H

#include "MFSmallWindowLightweightGeometry.h"

// Product geometry for a landscape-only target hosted while the physical
// display remains portrait. The 393x852 reference is measured from the user's
// accepted red-frame design: approximately 380x215pt centered near y=380pt.
MFSmallWindowLightweightGeometry
MFSmallWindowCalculatePortraitLandscapeCardGeometry(
    MFSmallWindowGeometryRect sceneBounds,
    MFSmallWindowGeometryInsets safeInsets
);

#endif
