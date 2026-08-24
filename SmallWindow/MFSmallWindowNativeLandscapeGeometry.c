#include "MFSmallWindowNativeLandscapeGeometry.h"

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

    double xScale = sceneBounds.width / 393.0;
    double yScale = sceneBounds.height / 852.0;
    double uniformScale = fmin(xScale, yScale);
    double shellWidth = fmin(380.0 * xScale,
        sceneBounds.width - 12.0 * xScale);
    double shellHeight = 215.0 * uniformScale;
    double chromeHeight =
        (MF_SMALL_WINDOW_LIGHTWEIGHT_INDICATOR_TOP_SPACING +
         MF_SMALL_WINDOW_LIGHTWEIGHT_INDICATOR_HEIGHT +
         MF_SMALL_WINDOW_LIGHTWEIGHT_INDICATOR_BOTTOM_SPACING) *
        uniformScale;
    double contentHeight = shellHeight - chromeHeight;
    double centerX = sceneBounds.x + sceneBounds.width * 0.5;
    double requestedCenterY = sceneBounds.y + 380.0 * yScale;
    double minimumCenterY = sceneBounds.y + safeInsets.top +
        shellHeight * 0.5 + 8.0 * uniformScale;
    double maximumCenterY = sceneBounds.y + sceneBounds.height -
        safeInsets.bottom - shellHeight * 0.5 - 8.0 * uniformScale;
    double centerY = fmin(fmax(requestedCenterY, minimumCenterY),
                          maximumCenterY);
    if (!isfinite(shellWidth) || !isfinite(shellHeight) ||
        !isfinite(contentHeight) || shellWidth < 2.0 ||
        contentHeight < 2.0 || maximumCenterY < minimumCenterY) {
        return result;
    }

    result.valid = true;
    result.scale = 1.0;
    result.shellCenterX = centerX;
    result.shellCenterY = centerY;
    result.contentSize = (MFSmallWindowGeometrySize){
        shellWidth, contentHeight
    };
    result.shellSize = (MFSmallWindowGeometrySize){
        shellWidth, shellHeight
    };
    result.shellVisualFrame = (MFSmallWindowGeometryRect){
        centerX - shellWidth * 0.5,
        centerY - shellHeight * 0.5,
        shellWidth,
        shellHeight
    };
    result.contentVisualFrame = (MFSmallWindowGeometryRect){
        result.shellVisualFrame.x,
        result.shellVisualFrame.y,
        shellWidth,
        contentHeight
    };
    return result;
}
