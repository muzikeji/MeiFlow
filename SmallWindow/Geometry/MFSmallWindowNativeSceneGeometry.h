#ifndef MF_SMALL_WINDOW_NATIVE_SCENE_GEOMETRY_H
#define MF_SMALL_WINDOW_NATIVE_SCENE_GEOMETRY_H

#include "MFSmallWindowGeometryTypes.h"
#include "MFSmallWindowOrientationGeometry.h"

typedef enum {
    MFSmallWindowNativeSceneAspectSourceUnresolved = 0,
    MFSmallWindowNativeSceneAspectSourceInstalledPolicy,
    MFSmallWindowNativeSceneAspectSourceExistingScene,
    MFSmallWindowNativeSceneAspectSourceCurrentDisplayFallback
} MFSmallWindowNativeSceneAspectSource;

typedef struct {
    bool valid;
    MFSmallWindowOrientationAspect aspect;
    MFSmallWindowNativeSceneAspectSource aspectSource;
    MFSmallWindowGeometryRect fixedDisplayBounds;
    MFSmallWindowGeometryRect currentDisplayBounds;
    MFSmallWindowGeometryRect nativeSceneFrame;
} MFSmallWindowNativeSceneGeometry;

// Resolves the target App's native full-screen Scene frame independently from
// the current physical Workspace orientation. Installed single-aspect policy
// wins, followed by an exact existing Scene. Only an unresolved cold target
// falls back to the current display aspect.
MFSmallWindowNativeSceneGeometry MFSmallWindowResolveNativeSceneGeometry(
    MFSmallWindowGeometryRect fixedDisplayBounds,
    MFSmallWindowGeometryRect currentDisplayBounds,
    MFSmallWindowOrientationAspect installedAspect,
    MFSmallWindowOrientationAspect existingSceneAspect
);

#endif
