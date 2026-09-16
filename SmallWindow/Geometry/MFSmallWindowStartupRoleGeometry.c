#include "MFSmallWindowStartupRoleGeometry.h"

#include <math.h>

MFSmallWindowStartupRoleGeometry MFSmallWindowResolveStartupRoleGeometry(
    MFSmallWindowPresentationGeometry presentation,
    MFSmallWindowStartupRole role
) {
    MFSmallWindowStartupRoleGeometry result = {0};
    if (!presentation.valid ||
        role < MFSmallWindowStartupRoleLightweight ||
        role > MFSmallWindowStartupRoleMiniRight) {
        return result;
    }

    MFSmallWindowGeometryPoint shellCenter =
        presentation.lightweightCenter;
    double scale = presentation.lightweightRoleScale;
    if (role == MFSmallWindowStartupRoleMiniLeft) {
        shellCenter = presentation.miniLeftCenter;
        scale = presentation.miniRoleScale;
    } else if (role == MFSmallWindowStartupRoleMiniRight) {
        shellCenter = presentation.miniRightCenter;
        scale = presentation.miniRoleScale;
    }
    if (!isfinite(scale) || scale <= 0.0) {
        return result;
    }

    double shellWidth = presentation.shellSize.width * scale;
    double shellHeight = presentation.shellSize.height * scale;
    double contentWidth = presentation.contentSize.width * scale;
    double contentHeight = presentation.contentSize.height * scale;
    // Content starts at the shell origin. Only portrait content on a landscape
    // workspace puts chrome at the right; landscape content uses the bottom.
    bool rightChrome = MFSmallWindowUsesRightSideChrome(
        presentation.displayLandscape, presentation.targetLandscape);
    double contentCenterX = shellCenter.x -
        (rightChrome ? presentation.chromeHeight * scale * 0.5 : 0.0);
    double contentCenterY = shellCenter.y -
        (rightChrome ? 0.0 : presentation.chromeHeight * scale * 0.5);

    result.valid = isfinite(shellCenter.x) &&
        isfinite(shellCenter.y) && isfinite(contentCenterY) &&
        shellWidth > 0.0 && shellHeight > 0.0 &&
        contentWidth > 0.0 && contentHeight > 0.0;
    if (!result.valid) {
        return (MFSmallWindowStartupRoleGeometry){0};
    }
    result.role = role;
    result.displayLandscape = presentation.displayLandscape;
    result.targetLandscape = presentation.targetLandscape;
    result.contentSize = presentation.contentSize;
    result.contentCenter = (MFSmallWindowGeometryPoint){
        contentCenterX, contentCenterY
    };
    result.contentVisualFrame = (MFSmallWindowGeometryRect){
        contentCenterX - contentWidth * 0.5,
        contentCenterY - contentHeight * 0.5,
        contentWidth,
        contentHeight
    };
    result.shellVisualFrame = (MFSmallWindowGeometryRect){
        shellCenter.x - shellWidth * 0.5,
        shellCenter.y - shellHeight * 0.5,
        shellWidth,
        shellHeight
    };
    result.roleScale = scale;
    return result;
}
