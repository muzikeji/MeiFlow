#include <math.h>
#include <stdio.h>

#include "../SmallWindow/Geometry/MFSmallWindowLandscapeWorkspaceGeometry.h"

static int failures;

#define MF_ASSERT_TRUE(value) do {                                           \
    if (!(value)) {                                                          \
        fprintf(stderr, "FAIL %s:%d: %s\n", __FILE__, __LINE__, #value);  \
        failures += 1;                                                       \
    }                                                                        \
} while (0)

static int near(double first, double second) {
    return fabs(first - second) <= 0.6;
}

int main(void) {
    MFSmallWindowLandscapeWorkspaceGeometry portraitApp =
        MFSmallWindowCalculateLandscapeWorkspaceGeometry(
            (MFSmallWindowGeometryRect){0.0, 0.0, 852.0, 393.0},
            (MFSmallWindowGeometrySize){393.0, 852.0});
    MF_ASSERT_TRUE(portraitApp.valid);
    MF_ASSERT_TRUE(near(portraitApp.launcherRailFrame.x, 36.0));
    MF_ASSERT_TRUE(near(portraitApp.launcherRailFrame.width, 40.0));
    MF_ASSERT_TRUE(near(portraitApp.shellSlotFrame.x, 94.0));
    MF_ASSERT_TRUE(near(portraitApp.shellSlotFrame.width, 191.0));
    MF_ASSERT_TRUE(near(portraitApp.contentVisualFrame.x, 106.7));
    MF_ASSERT_TRUE(near(portraitApp.contentVisualFrame.y, 5.0));
    MF_ASSERT_TRUE(near(portraitApp.contentVisualFrame.width, 165.6));
    MF_ASSERT_TRUE(near(portraitApp.contentVisualFrame.height, 359.0));
    MF_ASSERT_TRUE(near(portraitApp.shellVisualFrame.height, 383.0));
    MF_ASSERT_TRUE(portraitApp.contentVisualFrame.width <
        portraitApp.contentVisualFrame.height);

    MFSmallWindowLandscapeWorkspaceGeometry landscapeApp =
        MFSmallWindowCalculateLandscapeWorkspaceGeometry(
            (MFSmallWindowGeometryRect){0.0, 0.0, 852.0, 393.0},
            (MFSmallWindowGeometrySize){852.0, 393.0});
    MF_ASSERT_TRUE(landscapeApp.valid);
    MF_ASSERT_TRUE(landscapeApp.contentVisualFrame.width >
        landscapeApp.contentVisualFrame.height);
    MF_ASSERT_TRUE(landscapeApp.shellVisualFrame.x >= 94.0);
    MF_ASSERT_TRUE(landscapeApp.shellVisualFrame.x +
        landscapeApp.shellVisualFrame.width <= 285.0);

    MFSmallWindowLandscapeWorkspaceGeometry portraitScreen =
        MFSmallWindowCalculateLandscapeWorkspaceGeometry(
            (MFSmallWindowGeometryRect){0.0, 0.0, 393.0, 852.0},
            (MFSmallWindowGeometrySize){393.0, 852.0});
    MF_ASSERT_TRUE(!portraitScreen.valid);

    if (failures != 0) {
        return 1;
    }
    puts("MFSmallWindowLandscapeWorkspaceGeometryTests passed");
    return 0;
}
