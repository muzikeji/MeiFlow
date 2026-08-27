#ifndef MF_SMALL_WINDOW_ORIENTATION_GEOMETRY_H
#define MF_SMALL_WINDOW_ORIENTATION_GEOMETRY_H

#include <stdbool.h>

typedef enum {
    MFSmallWindowOrientationAspectUnresolved = 0,
    MFSmallWindowOrientationAspectPortrait,
    MFSmallWindowOrientationAspectLandscape
} MFSmallWindowOrientationAspect;

typedef struct {
    double width;
    double height;
} MFSmallWindowOrientationSize;

MFSmallWindowOrientationAspect MFSmallWindowOrientationAspectForSupport(
    bool supportsPortrait,
    bool supportsLandscape
);

MFSmallWindowOrientationSize MFSmallWindowOrientationSizeForAspect(
    MFSmallWindowOrientationSize fixedSize,
    MFSmallWindowOrientationAspect aspect
);

bool MFSmallWindowOrientationAspectMatchesSize(
    MFSmallWindowOrientationAspect aspect,
    MFSmallWindowOrientationSize size
);

#endif
