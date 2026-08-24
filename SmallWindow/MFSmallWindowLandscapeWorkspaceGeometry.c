#include "MFSmallWindowLandscapeWorkspaceGeometry.h"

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

    double xScale = displayBounds.width / 852.0;
    double yScale = displayBounds.height / 393.0;
    double uniformScale = fmin(xScale, yScale);
    double top = displayBounds.y + 5.0 * yScale;
    double workspaceHeight = displayBounds.height - 10.0 * yScale;
    double railWidth = 40.0 * uniformScale;
    double railX = displayBounds.x + 36.0 * xScale;
    // The accepted 125 screenshot showed the physical App/Dock rail ending at
    // about 80pt while the transformed shell began near 73pt.  Moving only the
    // fixed shell slot 15pt right exposes the complete vertical avatar Dock;
    // content scale, Panda/rail geometry, and indicator placement stay intact.
    double slotX = displayBounds.x + 94.0 * xScale;
    double slotWidth = 191.0 * xScale;
    double chromeHeight =
        (MF_SMALL_WINDOW_LIGHTWEIGHT_INDICATOR_TOP_SPACING +
         MF_SMALL_WINDOW_LIGHTWEIGHT_INDICATOR_HEIGHT +
         MF_SMALL_WINDOW_LIGHTWEIGHT_INDICATOR_BOTTOM_SPACING) *
        uniformScale;
    double availableContentHeight = workspaceHeight - chromeHeight;
    double contentScale = fmin(
        slotWidth / nativeContentSize.width,
        availableContentHeight / nativeContentSize.height);
    double contentWidth = nativeContentSize.width * contentScale;
    double contentHeight = nativeContentSize.height * contentScale;
    double shellHeight = contentHeight + chromeHeight;
    if (!isfinite(contentScale) || contentScale <= 0.0 ||
        contentWidth < 2.0 || contentHeight < 2.0 || shellHeight < 2.0) {
        return result;
    }

    double contentX = slotX + (slotWidth - contentWidth) * 0.5;
    double shellY = top + (workspaceHeight - shellHeight) * 0.5;
    result.valid = true;
    result.contentScale = contentScale;
    result.pandaRailFrame = (MFSmallWindowGeometryRect){
        displayBounds.x,
        top,
        32.0 * uniformScale,
        workspaceHeight
    };
    result.launcherRailFrame = (MFSmallWindowGeometryRect){
        railX,
        top,
        railWidth,
        workspaceHeight
    };
    result.shellSlotFrame = (MFSmallWindowGeometryRect){
        slotX,
        top,
        slotWidth,
        workspaceHeight
    };
    result.contentVisualFrame = (MFSmallWindowGeometryRect){
        contentX,
        shellY,
        contentWidth,
        contentHeight
    };
    result.shellVisualFrame = (MFSmallWindowGeometryRect){
        contentX,
        shellY,
        contentWidth,
        shellHeight
    };
    result.contentSize = (MFSmallWindowGeometrySize){
        contentWidth,
        contentHeight
    };
    result.shellSize = (MFSmallWindowGeometrySize){
        contentWidth,
        shellHeight
    };
    return result;
}
