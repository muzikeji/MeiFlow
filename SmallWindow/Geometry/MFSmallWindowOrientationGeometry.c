#include "MFSmallWindowOrientationGeometry.h"

#include <math.h>

MFSmallWindowOrientationAspect MFSmallWindowOrientationAspectForSupport(
    bool supportsPortrait,
    bool supportsLandscape
) {
    if (supportsPortrait == supportsLandscape) {
        return MFSmallWindowOrientationAspectUnresolved;
    }
    return supportsLandscape ? MFSmallWindowOrientationAspectLandscape :
        MFSmallWindowOrientationAspectPortrait;
}

MFSmallWindowOrientationSize MFSmallWindowOrientationSizeForAspect(
    MFSmallWindowOrientationSize fixedSize,
    MFSmallWindowOrientationAspect aspect
) {
    MFSmallWindowOrientationSize result = {0};
    if (!isfinite(fixedSize.width) || !isfinite(fixedSize.height) ||
        fixedSize.width <= 0.0 || fixedSize.height <= 0.0 ||
        aspect == MFSmallWindowOrientationAspectUnresolved) {
        return result;
    }
    double shorter = fmin(fixedSize.width, fixedSize.height);
    double longer = fmax(fixedSize.width, fixedSize.height);
    result.width = aspect == MFSmallWindowOrientationAspectLandscape ?
        longer : shorter;
    result.height = aspect == MFSmallWindowOrientationAspectLandscape ?
        shorter : longer;
    return result;
}

bool MFSmallWindowOrientationAspectMatchesSize(
    MFSmallWindowOrientationAspect aspect,
    MFSmallWindowOrientationSize size
) {
    if (!isfinite(size.width) || !isfinite(size.height) ||
        size.width <= 0.0 || size.height <= 0.0 ||
        aspect == MFSmallWindowOrientationAspectUnresolved ||
        fabs(size.width - size.height) < 0.5) {
        return false;
    }
    return aspect == MFSmallWindowOrientationAspectLandscape ?
        size.width > size.height : size.height > size.width;
}
