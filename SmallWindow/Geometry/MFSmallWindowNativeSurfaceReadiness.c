#include "MFSmallWindowNativeSurfaceReadiness.h"

MFSmallWindowNativeSurfaceReadiness
MFSmallWindowCalculateNativeSurfaceReadiness(
    bool orientationConstrained,
    bool clientWindowGeometryReady,
    bool nativeHostAspectMatches,
    bool nativeOrientationPresenterRefreshAttempted,
    bool nativeOrientationPresenterRefreshSucceeded,
    bool replacementLayerObserved,
    bool displayCoordinateMappingReady
) {
    MFSmallWindowNativeSurfaceReadiness result = {0};
    result.nativeLayerGenerationReady =
        !nativeOrientationPresenterRefreshAttempted ||
        (nativeOrientationPresenterRefreshSucceeded &&
         replacementLayerObserved);
    result.ready = displayCoordinateMappingReady &&
        (!orientationConstrained ||
         (clientWindowGeometryReady && nativeHostAspectMatches &&
          result.nativeLayerGenerationReady));
    return result;
}
