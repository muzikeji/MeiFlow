#include "MFSmallWindowDisplayBasisPolicy.h"
#include <math.h>

MFSmallWindowDisplayBasisPolicyResult MFResolveSmallWindowDisplayBasisPolicy(
    double width,
    double height,
    int interfaceOrientation
) {
    MFSmallWindowDisplayBasisPolicyResult result = {0};
    if (!isfinite(width) || !isfinite(height) || width <= 0.0 ||
        height <= 0.0 || fabs(width - height) <= 0.5) {
        return result;
    }
    result.aspect = width > height ?
        MFSmallWindowDisplayAspectLandscape :
        MFSmallWindowDisplayAspectPortrait;
    result.orientationKnown = interfaceOrientation >= 1 &&
        interfaceOrientation <= 4;
    if (!result.orientationKnown) {
        return result;
    }
    bool orientationLandscape = interfaceOrientation == 3 ||
        interfaceOrientation == 4;
    result.aspectMatches = orientationLandscape ==
        (result.aspect == MFSmallWindowDisplayAspectLandscape);
    result.valid = result.aspectMatches;
    return result;
}
