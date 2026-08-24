#include "MFSmallWindowNativeSceneGeometry.h"

#include <math.h>

static bool MFNativeSceneRectValid(MFSmallWindowGeometryRect rect) {
    return isfinite(rect.x) && isfinite(rect.y) &&
        isfinite(rect.width) && isfinite(rect.height) &&
        rect.width > 0.0 && rect.height > 0.0;
}

MFSmallWindowNativeSceneGeometry MFSmallWindowResolveNativeSceneGeometry(
    MFSmallWindowGeometryRect fixedDisplayBounds,
    MFSmallWindowGeometryRect currentDisplayBounds,
    MFSmallWindowOrientationAspect installedAspect,
    MFSmallWindowOrientationAspect existingSceneAspect
) {
    MFSmallWindowNativeSceneGeometry result = {0};
    result.fixedDisplayBounds = fixedDisplayBounds;
    result.currentDisplayBounds = currentDisplayBounds;
    if (!MFNativeSceneRectValid(fixedDisplayBounds) ||
        !MFNativeSceneRectValid(currentDisplayBounds)) {
        return result;
    }

    MFSmallWindowOrientationAspect aspect =
        MFSmallWindowOrientationAspectUnresolved;
    MFSmallWindowNativeSceneAspectSource source =
        MFSmallWindowNativeSceneAspectSourceUnresolved;
    if (installedAspect == MFSmallWindowOrientationAspectPortrait ||
        installedAspect == MFSmallWindowOrientationAspectLandscape) {
        aspect = installedAspect;
        source = MFSmallWindowNativeSceneAspectSourceInstalledPolicy;
    } else if (existingSceneAspect == MFSmallWindowOrientationAspectPortrait ||
               existingSceneAspect == MFSmallWindowOrientationAspectLandscape) {
        aspect = existingSceneAspect;
        source = MFSmallWindowNativeSceneAspectSourceExistingScene;
    } else if (fabs(currentDisplayBounds.width -
                    currentDisplayBounds.height) >= 0.5) {
        aspect = currentDisplayBounds.width > currentDisplayBounds.height
            ? MFSmallWindowOrientationAspectLandscape
            : MFSmallWindowOrientationAspectPortrait;
        source = MFSmallWindowNativeSceneAspectSourceCurrentDisplayFallback;
    }

    MFSmallWindowOrientationSize oriented =
        MFSmallWindowOrientationSizeForAspect(
            (MFSmallWindowOrientationSize){
                fixedDisplayBounds.width,
                fixedDisplayBounds.height
            },
            aspect);
    if (oriented.width <= 0.0 || oriented.height <= 0.0) {
        return result;
    }

    result.valid = true;
    result.aspect = aspect;
    result.aspectSource = source;
    result.nativeSceneFrame = (MFSmallWindowGeometryRect){
        fixedDisplayBounds.x,
        fixedDisplayBounds.y,
        oriented.width,
        oriented.height
    };
    return result;
}
