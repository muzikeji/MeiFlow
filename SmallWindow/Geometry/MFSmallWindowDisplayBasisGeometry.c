#include "MFSmallWindowDisplayBasisGeometry.h"

#include <math.h>

MFSmallWindowDisplayBasisGeometry MFSmallWindowCalculateDisplayBasisGeometry(
    MFSmallWindowDisplayPoint localOrigin,
    MFSmallWindowDisplayPoint localDisplayX,
    MFSmallWindowDisplayPoint localDisplayY
) {
    MFSmallWindowDisplayBasisGeometry result = {0};
    double xx = localDisplayX.x - localOrigin.x;
    double xy = localDisplayX.y - localOrigin.y;
    double yx = localDisplayY.x - localOrigin.x;
    double yy = localDisplayY.y - localOrigin.y;
    double xLength = hypot(xx, xy);
    double yLength = hypot(yx, yy);
    if (!isfinite(xLength) || !isfinite(yLength) ||
        xLength <= 0.0001 || yLength <= 0.0001) {
        return result;
    }
    xx /= xLength;
    xy /= xLength;
    yx /= yLength;
    yy /= yLength;
    double dot = xx * yx + xy * yy;
    double determinant = xx * yy - xy * yx;
    if (!isfinite(dot) || !isfinite(determinant) ||
        fabs(dot) > 0.02 || fabs(fabs(determinant) - 1.0) > 0.02) {
        return result;
    }
    result.valid = true;
    result.a = xx;
    result.b = xy;
    result.c = yx;
    result.d = yy;
    result.determinant = determinant;
    result.orthogonalityError = fabs(dot);
    return result;
}
