#include "../SmallWindow/Geometry/MFSmallWindowPresentationGeometry.h"

#include <assert.h>
#include <math.h>
#include <stdio.h>

static void assertNear(double first, double second) {
    assert(fabs(first - second) < 0.001);
}

static void assertAspect(MFSmallWindowPresentationGeometry geometry,
                         MFSmallWindowGeometrySize nativeSize) {
    assert(geometry.valid);
    assertNear(geometry.contentSize.width / geometry.contentSize.height,
               nativeSize.width / nativeSize.height);
    assertNear(geometry.contentSize.width,
               nativeSize.width * geometry.nativeToCardScale);
    assertNear(geometry.contentSize.height,
               nativeSize.height * geometry.nativeToCardScale);
}

int main(void) {
    MFSmallWindowGeometryRect portraitDisplay = {0, 0, 393, 852};
    MFSmallWindowGeometryRect landscapeDisplay = {0, 0, 852, 393};
    MFSmallWindowGeometryRect portraitSafe = {0, 59, 393, 759};
    MFSmallWindowGeometryRect landscapeSafe = {0, 0, 852, 393};
    MFSmallWindowGeometrySize portraitClient = {393, 852};
    MFSmallWindowGeometrySize landscapeClient = {852, 393};

    MFSmallWindowPresentationGeometry portraitPortrait =
        MFSmallWindowCalculatePresentationGeometry(
            portraitDisplay, portraitSafe, portraitClient,
            1.0, 0.5, 0.5, -1.0);
    assertAspect(portraitPortrait, portraitClient);
    assert(!portraitPortrait.displayLandscape);
    assert(!portraitPortrait.targetLandscape);

    MFSmallWindowPresentationGeometry portraitLandscape =
        MFSmallWindowCalculatePresentationGeometry(
            portraitDisplay, portraitSafe, landscapeClient,
            1.0, 0.5, 0.5, -1.0);
    assertAspect(portraitLandscape, landscapeClient);
    assert(!portraitLandscape.displayLandscape);
    assert(portraitLandscape.targetLandscape);
    assert(portraitLandscape.contentSize.width <= 380.001);
    assert(portraitLandscape.shellSize.height > 190.0);
    assert(portraitLandscape.shellSize.height < 216.0);

    MFSmallWindowPresentationGeometry landscapePortrait =
        MFSmallWindowCalculatePresentationGeometry(
            landscapeDisplay, landscapeSafe, portraitClient,
            1.0, 0.5, 0.5, -1.0);
    assertAspect(landscapePortrait, portraitClient);
    assert(landscapePortrait.displayLandscape);
    assert(!landscapePortrait.targetLandscape);
    assertNear(landscapePortrait.launcherRailFrame.width, 40.0);
    assertNear(landscapePortrait.availableSlotFrame.x, 94.0);

    MFSmallWindowPresentationGeometry landscapeLandscape =
        MFSmallWindowCalculatePresentationGeometry(
            landscapeDisplay, landscapeSafe, landscapeClient,
            1.0, 0.5, 0.5, 0.5);
    assertAspect(landscapeLandscape, landscapeClient);
    assert(landscapeLandscape.displayLandscape);
    assert(landscapeLandscape.targetLandscape);
    assert(landscapeLandscape.miniLeftCenter.x <
        landscapeLandscape.miniRightCenter.x);
    assertNear(landscapeLandscape.miniRoleScale, 0.34);

    puts("MFSmallWindowPresentationGeometryTests passed");
    return 0;
}
