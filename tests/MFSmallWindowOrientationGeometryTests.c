#include <stdio.h>

#include "../SmallWindow/Geometry/MFSmallWindowOrientationGeometry.h"

static int failures;

#define MF_ASSERT_TRUE(expression) do {                                      \
    if (!(expression)) {                                                     \
        fprintf(stderr, "FAIL %s:%d: %s\n", __FILE__, __LINE__,            \
                #expression);                                                \
        failures += 1;                                                       \
    }                                                                        \
} while (0)

int main(void) {
    MF_ASSERT_TRUE(MFSmallWindowOrientationAspectForSupport(true, false) ==
        MFSmallWindowOrientationAspectPortrait);
    MF_ASSERT_TRUE(MFSmallWindowOrientationAspectForSupport(false, true) ==
        MFSmallWindowOrientationAspectLandscape);
    MF_ASSERT_TRUE(MFSmallWindowOrientationAspectForSupport(true, true) ==
        MFSmallWindowOrientationAspectUnresolved);
    MF_ASSERT_TRUE(MFSmallWindowOrientationAspectForSupport(false, false) ==
        MFSmallWindowOrientationAspectUnresolved);

    MFSmallWindowOrientationSize fixed = {393.0, 852.0};
    MFSmallWindowOrientationSize portrait =
        MFSmallWindowOrientationSizeForAspect(
            fixed, MFSmallWindowOrientationAspectPortrait);
    MFSmallWindowOrientationSize landscape =
        MFSmallWindowOrientationSizeForAspect(
            fixed, MFSmallWindowOrientationAspectLandscape);
    MF_ASSERT_TRUE(portrait.width == 393.0 && portrait.height == 852.0);
    MF_ASSERT_TRUE(landscape.width == 852.0 && landscape.height == 393.0);
    MF_ASSERT_TRUE(MFSmallWindowOrientationAspectMatchesSize(
        MFSmallWindowOrientationAspectPortrait, portrait));
    MF_ASSERT_TRUE(MFSmallWindowOrientationAspectMatchesSize(
        MFSmallWindowOrientationAspectLandscape, landscape));
    MF_ASSERT_TRUE(!MFSmallWindowOrientationAspectMatchesSize(
        MFSmallWindowOrientationAspectLandscape, portrait));
    MF_ASSERT_TRUE(!MFSmallWindowOrientationAspectMatchesSize(
        MFSmallWindowOrientationAspectPortrait, landscape));
    MF_ASSERT_TRUE(!MFSmallWindowOrientationAspectMatchesSize(
        MFSmallWindowOrientationAspectUnresolved, fixed));

    if (failures != 0) {
        return 1;
    }
    puts("MFSmallWindowOrientationGeometryTests passed");
    return 0;
}
