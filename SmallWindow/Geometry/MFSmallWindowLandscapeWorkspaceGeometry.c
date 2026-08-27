#include "MFSmallWindowLandscapeWorkspaceGeometry.h"
#include "MFSmallWindowPresentationGeometry.h"

#include <math.h>

MFSmallWindowLandscapeWorkspaceGeometry
MFSmallWindowCalculateLandscapeWorkspaceGeometry(
    MFSmallWindowGeometryRect displayBounds,
    MFSmallWindowGeometrySize nativeContentSize
) {
    MFSmallWindowLandscapeWorkspaceGeometry result = {0};
    if (!isfinite(displayBounds.x) || !isfinite(displayBounds.y) ||
        !isfinite(displayBounds.width) || !isfinite(displayBounds.height) ||
        !isfinite(nativeContentSize.width) ||
        !isfinite(nativeContentSize.height) ||
        displayBounds.width <= displayBounds.height ||
        displayBounds.height <= 0.0 || nativeContentSize.width <= 0.0 ||
        nativeContentSize.height <= 0.0) {
        return result;
    }

    MFSmallWindowPresentationGeometry geometry =
        MFSmallWindowCalculatePresentationGeometry(
            displayBounds,
            displayBounds,
            nativeContentSize,
            1.0,
            0.5,
            0.5,
            -1.0);
    if (!geometry.valid || !geometry.displayLandscape) {
        return result;
    }
    result.valid = true;
    result.contentScale = geometry.nativeToCardScale;
    result.pandaRailFrame = geometry.pandaRailFrame;
    result.launcherRailFrame = geometry.launcherRailFrame;
    result.shellSlotFrame = geometry.availableSlotFrame;
    result.contentVisualFrame = geometry.contentVisualFrame;
    result.shellVisualFrame = geometry.shellVisualFrame;
    result.contentSize = geometry.contentSize;
    result.shellSize = geometry.shellSize;
    return result;
}
