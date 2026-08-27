#include <math.h>
#include <stdio.h>

#include "../SmallWindow/Geometry/MFSmallWindowNativeLandscapeGeometry.h"

static int failures;
#define CHECK(v) do { if (!(v)) { fprintf(stderr, "FAIL %d: %s\n", __LINE__, #v); failures++; } } while (0)

static int near(double first, double second) {
    return fabs(first - second) <= 0.6;
}

int main(void) {
    MFSmallWindowLightweightGeometry reference =
        MFSmallWindowCalculatePortraitLandscapeCardGeometry(
            (MFSmallWindowGeometryRect){0, 0, 393, 852},
            (MFSmallWindowGeometryInsets){59, 0, 34, 0});
    CHECK(reference.valid);
    CHECK(near(reference.shellSize.width, 380));
    CHECK(near(reference.contentSize.width / reference.contentSize.height,
        852.0 / 393.0));
    CHECK(near(reference.shellSize.height,
        reference.contentSize.height + 24.0));
    CHECK(near(reference.shellCenterX, 196.5));
    CHECK(near(reference.shellCenterY, 380));
    CHECK(near(reference.shellVisualFrame.x, 6.5));
    CHECK(reference.scale == 1.0);

    MFSmallWindowLightweightGeometry landscapeScreen =
        MFSmallWindowCalculatePortraitLandscapeCardGeometry(
            (MFSmallWindowGeometryRect){0, 0, 852, 393},
            (MFSmallWindowGeometryInsets){0});
    CHECK(!landscapeScreen.valid);
    return failures == 0 ? 0 : 1;
}
