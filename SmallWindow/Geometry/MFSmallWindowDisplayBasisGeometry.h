#ifndef MF_SMALL_WINDOW_DISPLAY_BASIS_GEOMETRY_H
#define MF_SMALL_WINDOW_DISPLAY_BASIS_GEOMETRY_H

#include <stdbool.h>

typedef struct {
    double x;
    double y;
} MFSmallWindowDisplayPoint;

typedef struct {
    bool valid;
    double a;
    double b;
    double c;
    double d;
    double determinant;
    double orthogonalityError;
} MFSmallWindowDisplayBasisGeometry;

// Resolves the linear transform from physical-display axes into one overlay
// view's local axes. Callers obtain the three points with UIKit coordinate
// conversion; this function validates and normalizes the resulting basis.
MFSmallWindowDisplayBasisGeometry MFSmallWindowCalculateDisplayBasisGeometry(
    MFSmallWindowDisplayPoint localOrigin,
    MFSmallWindowDisplayPoint localDisplayX,
    MFSmallWindowDisplayPoint localDisplayY
);

#endif
