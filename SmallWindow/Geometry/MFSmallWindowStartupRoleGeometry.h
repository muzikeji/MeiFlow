#ifndef MF_SMALL_WINDOW_STARTUP_ROLE_GEOMETRY_H
#define MF_SMALL_WINDOW_STARTUP_ROLE_GEOMETRY_H

#include "MFSmallWindowPresentationGeometry.h"

typedef enum {
    MFSmallWindowStartupRoleLightweight = 0,
    MFSmallWindowStartupRoleMiniLeft,
    MFSmallWindowStartupRoleMiniRight
} MFSmallWindowStartupRole;

typedef struct {
    bool valid;
    MFSmallWindowStartupRole role;
    bool displayLandscape;
    bool targetLandscape;
    MFSmallWindowGeometrySize contentSize;
    MFSmallWindowGeometryPoint contentCenter;
    MFSmallWindowGeometryRect contentVisualFrame;
    MFSmallWindowGeometryRect shellVisualFrame;
    double roleScale;
} MFSmallWindowStartupRoleGeometry;

// Maps the one unified presentation snapshot to the local launch card's final
// visual role. Lightweight and both Mini anchors use the exact same content
// size, role scale and physical display basis as the live Shell.
MFSmallWindowStartupRoleGeometry MFSmallWindowResolveStartupRoleGeometry(
    MFSmallWindowPresentationGeometry presentation,
    MFSmallWindowStartupRole role
);

#endif
