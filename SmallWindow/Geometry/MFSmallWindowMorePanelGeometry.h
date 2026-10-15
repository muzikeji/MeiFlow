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
// The tabs header stays pinned over the top of the list. Jumping to a section
// from the index rail puts its header just below that bar, not under it.
double MFSmallWindowMoreIndexScrollTargetY(
    double headerY, double pinnedHeaderHeight, double minimumY, double maximumY);
// The section the reader sees first: the last header (ascending `headerYs`) at
// or above `probeY`, the first point below the pinned bar; -1 above them all.
long MFSmallWindowMoreIndexSectionAtProbe(
    const double *headerYs, long count, double probeY);
#endif
