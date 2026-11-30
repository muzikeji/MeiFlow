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

bool MFSmallWindowClientWitnessAbsenceAdmitsNativeLayers(
    bool orientationConstrained,
    bool clientWitnessExactIdentity,
    bool nativeHostAspectMatches,
    bool nativeLayersLive,
    bool clientWitnessExpected,
    double secondsSinceFirstNativeLayer,
    double graceSeconds
) {
    if (!orientationConstrained || clientWitnessExactIdentity ||
        !nativeHostAspectMatches || !nativeLayersLive) {
        return false;
    }
    // A NaN age compares false and keeps waiting.
    return !clientWitnessExpected ||
        secondsSinceFirstNativeLayer >= graceSeconds;
}
