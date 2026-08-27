#include "MFSmallWindowLightweightGeometry.h"
#include "MFSmallWindowPresentationGeometry.h"

#include <math.h>

static double MFGeometryMaximum(double first, double second) {
    return first > second ? first : second;
}

MFSmallWindowLightweightGeometry MFSmallWindowCalculateLightweightGeometry(
    MFSmallWindowGeometryRect sceneBounds,
    MFSmallWindowGeometryInsets safeInsets,
    MFSmallWindowGeometrySize nativeContentSize,
    double requestedScale,
    double centerXRatio,
    double centerYRatio
) {
    MFSmallWindowLightweightGeometry result = {0};
    MFSmallWindowGeometryRect safeBounds = {
        sceneBounds.x + safeInsets.left,
        sceneBounds.y + safeInsets.top,
        sceneBounds.width - safeInsets.left - safeInsets.right,
        sceneBounds.height - safeInsets.top - safeInsets.bottom
    };
    MFSmallWindowPresentationGeometry geometry =
        MFSmallWindowCalculatePresentationGeometry(
            sceneBounds,
            safeBounds,
            nativeContentSize,
            requestedScale,
            centerXRatio,
            centerYRatio,
            -1.0);
    if (!geometry.valid) {
        return result;
    }
    result.valid = true;
    result.scale = geometry.lightweightRoleScale;
    result.shellCenterX = geometry.lightweightCenter.x;
    result.shellCenterY = geometry.lightweightCenter.y;
    result.contentSize = geometry.contentSize;
    result.shellSize = geometry.shellSize;
    result.shellVisualFrame = geometry.shellVisualFrame;
    result.contentVisualFrame = geometry.contentVisualFrame;
    return result;
}

double MFSmallWindowGeometryRectMaximumDelta(
    MFSmallWindowGeometryRect first,
    MFSmallWindowGeometryRect second
) {
    double maximum = fabs(first.x - second.x);
    maximum = MFGeometryMaximum(maximum, fabs(first.y - second.y));
    maximum = MFGeometryMaximum(maximum, fabs(first.width - second.width));
    maximum = MFGeometryMaximum(maximum, fabs(first.height - second.height));
    return maximum;
}
