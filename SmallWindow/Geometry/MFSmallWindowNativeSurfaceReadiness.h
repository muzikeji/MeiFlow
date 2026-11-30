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
    bool clientWindowGeometryReady,
    bool nativeHostAspectMatches,
    bool nativeOrientationPresenterRefreshAttempted,
    bool nativeOrientationPresenterRefreshSucceeded,
    bool replacementLayerObserved,
    bool displayCoordinateMappingReady
);

// How long an App that may still report its window geometry is waited for
// once its native layers are live. Reporting Apps answer before or with their
// first layer (device, 2026-11-29 / 30: nine openings, lag 0).
#define MF_SMALL_WINDOW_CLIENT_WITNESS_GRACE_SECONDS 1.0

// The App's own geometry report (the client witness) may never come: MeiFlow's
// App client does not run in Settings, nor in an App whose injection is
// switched off. When no sample from the expected Scene exists at all, the
// Scene's live native layers stand in for it, provided the host already has
// the required aspect. A sample from the expected Scene always decides by
// itself, and a host with the wrong aspect still needs the report for its one
// presenter refresh.
bool MFSmallWindowClientWitnessAbsenceAdmitsNativeLayers(
    bool orientationConstrained,
    bool clientWitnessExactIdentity,
    bool nativeHostAspectMatches,
    bool nativeLayersLive,
    bool clientWitnessExpected,
    double secondsSinceFirstNativeLayer,
    double graceSeconds
);

#endif
