#include "MFSmallWindowNativeLandscapeGeometry.h"
#include "MFSmallWindowPresentationGeometry.h"

#include <math.h>

MFSmallWindowLightweightGeometry
MFSmallWindowCalculatePortraitLandscapeCardGeometry(
    MFSmallWindowGeometryRect sceneBounds,
    MFSmallWindowGeometryInsets safeInsets
) {
    MFSmallWindowLightweightGeometry result = {0};
    if (!isfinite(sceneBounds.x) || !isfinite(sceneBounds.y) ||
        !isfinite(sceneBounds.width) || !isfinite(sceneBounds.height) ||
        sceneBounds.width <= 0.0 || sceneBounds.height <= 0.0 ||
        sceneBounds.width >= sceneBounds.height) {
        return result;
    }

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
            (MFSmallWindowGeometrySize){852.0, 393.0},
            1.0,
            0.5,
            0.5,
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
