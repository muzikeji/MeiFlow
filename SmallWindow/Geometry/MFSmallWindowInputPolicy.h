#ifndef MF_SMALL_WINDOW_INPUT_POLICY_H
#define MF_SMALL_WINDOW_INPUT_POLICY_H
#define MF_SMALL_WINDOW_WHITE_BAR_TAP_MAXIMUM_MOVEMENT 12.0
// Two taps closer than this (seconds) and 18 pt form a pair (white bar, and
// outside the window behind "双击窗外关闭小窗", 1.0.4-001).
#define MF_SMALL_WINDOW_TAP_PAIR_MAXIMUM_INTERVAL 0.4
#include "MFSmallWindowGeometryTypes.h"
#include <stdbool.h>
typedef enum {
    MFSmallWindowInputRegionExcluded = 0,
    MFSmallWindowInputRegionWhiteBar,
    MFSmallWindowInputRegionBackground,
    MFSmallWindowInputRegionChrome
} MFSmallWindowInputRegion;
MFSmallWindowInputRegion MFSmallWindowClassifyInput(
    MFSmallWindowGeometryPoint point, MFSmallWindowGeometryRect backgroundBounds,
    MFSmallWindowGeometryRect shellFrame, MFSmallWindowGeometryRect contentFrame,
    MFSmallWindowGeometryRect whiteBarFrame, bool otherControlOwnsPoint);
bool MFSmallWindowWhiteBarTapPairMatches(double firstEndedAt, double nextBeganAt,
    MFSmallWindowGeometryPoint firstPoint, MFSmallWindowGeometryPoint nextPoint,
    bool sameTargetAndGeneration);

// Project a screen/Scene-space vector onto the white bar's outward normal.
// Result x is tangential, result y is outward, matching the existing intent policy.
MFSmallWindowGeometryPoint MFSmallWindowWhiteBarProjectVector(
    MFSmallWindowGeometryPoint vector, MFSmallWindowGeometryPoint outwardNormal);

#endif
