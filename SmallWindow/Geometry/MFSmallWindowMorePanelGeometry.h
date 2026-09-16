#ifndef MF_SMALL_WINDOW_MORE_PANEL_GEOMETRY_H
#define MF_SMALL_WINDOW_MORE_PANEL_GEOMETRY_H
#include "MFSmallWindowLightweightGeometry.h"
typedef struct {
    bool valid;
    double scale;
    MFSmallWindowGeometryRect frame;
} MFSmallWindowMorePanelGeometry;
// The panel has its own logical canvas; an App's aspect ratio is unrelated.
MFSmallWindowMorePanelGeometry MFSmallWindowFitMorePanelCanvas(
    MFSmallWindowGeometrySize canvas, MFSmallWindowGeometryRect available, double preferredX);
#endif
