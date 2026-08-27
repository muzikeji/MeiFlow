#include "../SmallWindow/Geometry/MFSmallWindowStartupRoleGeometry.h"

#include <assert.h>
#include <math.h>
#include <stdio.h>

static void assertClose(double actual, double expected) {
    assert(fabs(actual - expected) < 0.001);
}

static void assertCombination(MFSmallWindowGeometryRect display,
                              MFSmallWindowGeometrySize content) {
    MFSmallWindowPresentationGeometry presentation =
        MFSmallWindowCalculatePresentationGeometry(
            display, display, content, 1.0, 0.5, 0.5, -1.0);
    assert(presentation.valid);
    for (int roleValue = MFSmallWindowStartupRoleLightweight;
         roleValue <= MFSmallWindowStartupRoleMiniRight;
         roleValue += 1) {
        MFSmallWindowStartupRole role =
            (MFSmallWindowStartupRole)roleValue;
        MFSmallWindowStartupRoleGeometry geometry =
            MFSmallWindowResolveStartupRoleGeometry(presentation, role);
        assert(geometry.valid);
        assert(geometry.displayLandscape ==
            (display.width > display.height));
        assert(geometry.targetLandscape ==
            (content.width > content.height));
        assertClose(
            geometry.contentVisualFrame.width /
                geometry.contentVisualFrame.height,
            content.width / content.height);
        assertClose(geometry.contentSize.width,
                    presentation.contentSize.width);
        assertClose(geometry.contentSize.height,
                    presentation.contentSize.height);
        if (role == MFSmallWindowStartupRoleLightweight) {
            assertClose(geometry.roleScale,
                        presentation.lightweightRoleScale);
            assertClose(geometry.shellVisualFrame.x,
                        presentation.shellVisualFrame.x);
            assertClose(geometry.shellVisualFrame.y,
                        presentation.shellVisualFrame.y);
        } else {
            assertClose(geometry.roleScale,
                        presentation.miniRoleScale);
            MFSmallWindowGeometryPoint anchor =
                role == MFSmallWindowStartupRoleMiniLeft
                    ? presentation.miniLeftCenter
                    : presentation.miniRightCenter;
            assertClose(
                geometry.shellVisualFrame.x +
                    geometry.shellVisualFrame.width * 0.5,
                anchor.x);
            assertClose(
                geometry.shellVisualFrame.y +
                    geometry.shellVisualFrame.height * 0.5,
                anchor.y);
        }
    }
}

int main(void) {
    MFSmallWindowGeometryRect portrait = {0.0, 0.0, 393.0, 852.0};
    MFSmallWindowGeometryRect landscape = {0.0, 0.0, 852.0, 393.0};
    MFSmallWindowGeometrySize portraitContent = {393.0, 852.0};
    MFSmallWindowGeometrySize landscapeContent = {852.0, 393.0};

    assertCombination(portrait, portraitContent);
    assertCombination(portrait, landscapeContent);
    assertCombination(landscape, portraitContent);
    assertCombination(landscape, landscapeContent);
    puts("MFSmallWindowStartupRoleGeometryTests passed");
    return 0;
}
