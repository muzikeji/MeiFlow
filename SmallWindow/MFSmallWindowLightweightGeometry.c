#include "MFSmallWindowLightweightGeometry.h"

#include <math.h>

static double MFGeometryClamp(double value, double minimum, double maximum) {
    return fmin(fmax(value, minimum), maximum);
}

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
    if (!isfinite(sceneBounds.x) || !isfinite(sceneBounds.y) ||
        !isfinite(sceneBounds.width) || !isfinite(sceneBounds.height) ||
        !isfinite(nativeContentSize.width) ||
        !isfinite(nativeContentSize.height) ||
        sceneBounds.width <= 0.0 || sceneBounds.height <= 0.0 ||
        nativeContentSize.width <= 0.0 || nativeContentSize.height <= 0.0) {
        return result;
    }

    const double minimumScale =
        MF_SMALL_WINDOW_LIGHTWEIGHT_MINIMUM_SCALE;
    const double maximumScale =
        MF_SMALL_WINDOW_LIGHTWEIGHT_MAXIMUM_SCALE;
    const double indicatorChromeHeight =
        MF_SMALL_WINDOW_LIGHTWEIGHT_INDICATOR_TOP_SPACING +
        MF_SMALL_WINDOW_LIGHTWEIGHT_INDICATOR_HEIGHT +
        MF_SMALL_WINDOW_LIGHTWEIGHT_INDICATOR_BOTTOM_SPACING;
    double nativeAspect = nativeContentSize.width / nativeContentSize.height;
    double contentWidth = floor(sceneBounds.width *
        (sceneBounds.width < sceneBounds.height ? 0.66 : 0.44));
    double contentHeight = contentWidth / nativeAspect;
    double maximumContentHeight = sceneBounds.height * 0.70;
    if (contentHeight > maximumContentHeight) {
        contentHeight = floor(maximumContentHeight);
        contentWidth = floor(contentHeight * nativeAspect);
    }
    if (!isfinite(contentWidth) || !isfinite(contentHeight) ||
        contentWidth < 2.0 || contentHeight < 2.0) {
        return result;
    }

    double scale = MFGeometryClamp(
        isfinite(requestedScale) ? requestedScale : 1.0,
        minimumScale,
        maximumScale
    );
    double xRatio = MFGeometryClamp(
        isfinite(centerXRatio) ? centerXRatio : 0.50, 0.0, 1.0
    );
    double yRatio = MFGeometryClamp(
        isfinite(centerYRatio) ? centerYRatio : 0.50, 0.0, 1.0
    );
    double shellHeight = contentHeight + indicatorChromeHeight;
    double halfWidth = contentWidth * scale * 0.5;
    double halfHeight = shellHeight * scale * 0.5;
    double minimumX = fmax(18.0, halfWidth * 0.72);
    double maximumX = fmax(minimumX, sceneBounds.width - minimumX);
    double minimumY = fmax(safeInsets.top + 8.0, halfHeight * 0.72);
    double maximumY = fmin(sceneBounds.height - safeInsets.bottom - 8.0,
                           sceneBounds.height - halfHeight * 0.72);
    double requestedCenterX = sceneBounds.width * xRatio;
    double requestedCenterY = sceneBounds.height * yRatio;
    double centerX = MFGeometryClamp(requestedCenterX, minimumX, maximumX);
    double centerY = MFGeometryClamp(requestedCenterY, minimumY, maximumY);

    result.valid = true;
    result.scale = scale;
    result.shellCenterX = centerX;
    result.shellCenterY = centerY;
    result.contentSize = (MFSmallWindowGeometrySize){
        contentWidth, contentHeight
    };
    result.shellSize = (MFSmallWindowGeometrySize){
        contentWidth, shellHeight
    };
    result.shellVisualFrame = (MFSmallWindowGeometryRect){
        centerX - contentWidth * scale * 0.5,
        centerY - shellHeight * scale * 0.5,
        contentWidth * scale,
        shellHeight * scale
    };
    result.contentVisualFrame = (MFSmallWindowGeometryRect){
        result.shellVisualFrame.x,
        result.shellVisualFrame.y,
        contentWidth * scale,
        contentHeight * scale
    };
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
