#include "../SmallWindow/MFSmallWindowLightweightGeometry.h"

#include <assert.h>
#include <math.h>
#include <stdio.h>

static void assertNear(double actual, double expected) {
    if (fabs(actual - expected) >= 0.001) {
        fprintf(stderr, "actual=%.9f expected=%.9f\n", actual, expected);
    }
    assert(fabs(actual - expected) < 0.001);
}

static MFSmallWindowLightweightGeometry portraitGeometry(
    double scale,
    double centerXRatio,
    double centerYRatio
) {
    return MFSmallWindowCalculateLightweightGeometry(
        (MFSmallWindowGeometryRect){0.0, 0.0, 393.0, 852.0},
        (MFSmallWindowGeometryInsets){59.0, 0.0, 34.0, 0.0},
        (MFSmallWindowGeometrySize){393.0, 852.0},
        scale,
        centerXRatio,
        centerYRatio
    );
}

static void testPortraitGeometryMatchesShellContract(void) {
    MFSmallWindowLightweightGeometry geometry = portraitGeometry(
        0.82, 0.63, 0.41
    );
    assert(geometry.valid);
    assertNear(geometry.contentSize.width, 259.0);
    assertNear(geometry.contentSize.height, 561.496);
    assertNear(geometry.shellSize.height, 581.496);
    assertNear(geometry.scale, 0.82);
    assertNear(geometry.shellCenterX, 247.59);
    assertNear(geometry.shellCenterY, 349.32);
    assertNear(geometry.contentVisualFrame.x,
               geometry.shellVisualFrame.x);
    assertNear(geometry.contentVisualFrame.y,
               geometry.shellVisualFrame.y);
    assertNear(geometry.contentVisualFrame.width, 212.38);
    assertNear(geometry.shellVisualFrame.height, 476.827);
}

static void testSafeAreaAndScaleClamps(void) {
    MFSmallWindowLightweightGeometry geometry = portraitGeometry(
        0.10, 0.0, 0.0
    );
    assert(geometry.valid);
    assertNear(geometry.scale, 0.70);
    assertNear(geometry.shellCenterX,
               geometry.shellSize.width * geometry.scale * 0.5 * 0.72);
    assertNear(geometry.shellCenterY,
               geometry.shellSize.height * geometry.scale * 0.5 * 0.72);

    geometry = portraitGeometry(9.0, 1.0, 1.0);
    assertNear(geometry.scale, 1.12);
    assert(geometry.shellCenterX < 393.0);
    assert(geometry.shellCenterY < 852.0 - 34.0);
}

static void testLandscapeAndNonScreenAspect(void) {
    MFSmallWindowLightweightGeometry geometry =
        MFSmallWindowCalculateLightweightGeometry(
            (MFSmallWindowGeometryRect){0.0, 0.0, 852.0, 393.0},
            (MFSmallWindowGeometryInsets){0.0, 59.0, 21.0, 59.0},
            (MFSmallWindowGeometrySize){800.0, 600.0},
            1.0,
            0.5,
            0.5
        );
    assert(geometry.valid);
    assertNear(geometry.contentSize.width, 366.0);
    assertNear(geometry.contentSize.height, 275.0);
    assertNear(geometry.shellSize.height, 295.0);
    assertNear(geometry.shellCenterX, 426.0);
    assertNear(geometry.shellCenterY, 196.5);
}

static void testFrameDeltaIsBoundedAndSymmetric(void) {
    MFSmallWindowGeometryRect first = {10.0, 20.0, 30.0, 40.0};
    MFSmallWindowGeometryRect second = {10.5, 18.0, 31.0, 40.25};
    assertNear(MFSmallWindowGeometryRectMaximumDelta(first, second), 2.0);
    assertNear(MFSmallWindowGeometryRectMaximumDelta(second, first), 2.0);
}

static void testInvalidInputFailsClosed(void) {
    MFSmallWindowLightweightGeometry geometry =
        MFSmallWindowCalculateLightweightGeometry(
            (MFSmallWindowGeometryRect){0.0, 0.0, 0.0, 852.0},
            (MFSmallWindowGeometryInsets){0},
            (MFSmallWindowGeometrySize){393.0, 852.0},
            1.0,
            0.5,
            0.5
        );
    assert(!geometry.valid);
}

int main(void) {
    assertNear(MF_SMALL_WINDOW_LIGHTWEIGHT_MAXIMUM_SCALE, 1.12);
    assertNear(MF_SMALL_WINDOW_LIGHTWEIGHT_INDICATOR_TOP_SPACING +
                   MF_SMALL_WINDOW_LIGHTWEIGHT_INDICATOR_HEIGHT +
                   MF_SMALL_WINDOW_LIGHTWEIGHT_INDICATOR_BOTTOM_SPACING,
               20.0);
    testPortraitGeometryMatchesShellContract();
    testSafeAreaAndScaleClamps();
    testLandscapeAndNonScreenAspect();
    testFrameDeltaIsBoundedAndSymmetric();
    testInvalidInputFailsClosed();
    puts("MFSmallWindowLightweightGeometryTests passed");
    return 0;
}
