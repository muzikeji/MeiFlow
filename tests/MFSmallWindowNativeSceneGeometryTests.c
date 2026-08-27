#include "../SmallWindow/Geometry/MFSmallWindowNativeSceneGeometry.h"

#include <assert.h>
#include <math.h>
#include <stdio.h>

static void assertNear(double first, double second) {
    assert(fabs(first - second) < 0.001);
}

int main(void) {
    MFSmallWindowGeometryRect fixed = {0, 0, 393, 852};
    MFSmallWindowGeometryRect portrait = {0, 0, 393, 852};
    MFSmallWindowGeometryRect landscape = {0, 0, 852, 393};

    MFSmallWindowNativeSceneGeometry portraitOnLandscape =
        MFSmallWindowResolveNativeSceneGeometry(
            fixed, landscape,
            MFSmallWindowOrientationAspectPortrait,
            MFSmallWindowOrientationAspectUnresolved);
    assert(portraitOnLandscape.valid);
    assert(portraitOnLandscape.aspectSource ==
        MFSmallWindowNativeSceneAspectSourceInstalledPolicy);
    assertNear(portraitOnLandscape.nativeSceneFrame.width, 393);
    assertNear(portraitOnLandscape.nativeSceneFrame.height, 852);

    MFSmallWindowNativeSceneGeometry landscapeOnPortrait =
        MFSmallWindowResolveNativeSceneGeometry(
            fixed, portrait,
            MFSmallWindowOrientationAspectLandscape,
            MFSmallWindowOrientationAspectUnresolved);
    assert(landscapeOnPortrait.valid);
    assertNear(landscapeOnPortrait.nativeSceneFrame.width, 852);
    assertNear(landscapeOnPortrait.nativeSceneFrame.height, 393);

    MFSmallWindowNativeSceneGeometry existingWinsUnresolved =
        MFSmallWindowResolveNativeSceneGeometry(
            fixed, portrait,
            MFSmallWindowOrientationAspectUnresolved,
            MFSmallWindowOrientationAspectLandscape);
    assert(existingWinsUnresolved.valid);
    assert(existingWinsUnresolved.aspectSource ==
        MFSmallWindowNativeSceneAspectSourceExistingScene);
    assertNear(existingWinsUnresolved.nativeSceneFrame.width, 852);

    MFSmallWindowNativeSceneGeometry currentFallback =
        MFSmallWindowResolveNativeSceneGeometry(
            fixed, landscape,
            MFSmallWindowOrientationAspectUnresolved,
            MFSmallWindowOrientationAspectUnresolved);
    assert(currentFallback.valid);
    assert(currentFallback.aspectSource ==
        MFSmallWindowNativeSceneAspectSourceCurrentDisplayFallback);
    assertNear(currentFallback.nativeSceneFrame.width, 852);
    puts("MFSmallWindowNativeSceneGeometryTests passed");
    return 0;
}
