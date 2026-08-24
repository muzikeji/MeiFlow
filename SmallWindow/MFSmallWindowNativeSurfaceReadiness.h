#ifndef MF_SMALL_WINDOW_NATIVE_SURFACE_READINESS_H
#define MF_SMALL_WINDOW_NATIVE_SURFACE_READINESS_H

#include <stdbool.h>

typedef struct {
    bool ready;
    bool nativeLayerGenerationReady;
} MFSmallWindowNativeSurfaceReadiness;

MFSmallWindowNativeSurfaceReadiness
MFSmallWindowCalculateNativeSurfaceReadiness(
    bool orientationConstrained,
    bool clientNativeOrientationReady,
    bool nativeHostAspectMatches,
    bool nativeOrientationPresenterRefreshAttempted,
    bool nativeOrientationPresenterRefreshSucceeded,
    bool replacementLayerObserved,
    bool displayCoordinateMappingReady
);

#endif
