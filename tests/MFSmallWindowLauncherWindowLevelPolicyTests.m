#import <Foundation/Foundation.h>
#include <assert.h>
#include <math.h>
#include <stdio.h>

#import "../SmallWindow/MFSmallWindowLauncherController.h"
#import "../SmallWindow/MFSmallWindowEnvironment.h"

static void MFAssertOffset(
    MFSmallWindowLauncherWindowLevelState state,
    double expected
) {
    double actual = MFSmallWindowLauncherWindowLevelOffsetForState(state);
    assert(fabs(actual - expected) < 0.0001);
}

int main(void) {
    @autoreleasepool {
        MFAssertOffset(MFSmallWindowLauncherWindowLevelStateNone, -1.0);
        MFAssertOffset(
            MFSmallWindowLauncherWindowLevelStatePortraitFan,
            0.04
        );
        MFAssertOffset(
            MFSmallWindowLauncherWindowLevelStateAppPanel,
            0.04
        );
        MFAssertOffset(
            MFSmallWindowLauncherWindowLevelStateLandscapePanda,
            0.04
        );
        MFAssertOffset(
            MFSmallWindowLauncherWindowLevelStatePortraitFan |
                MFSmallWindowLauncherWindowLevelStateAppPanel,
            0.04
        );
        MFAssertOffset(
            MFSmallWindowLauncherWindowLevelStatePortraitFan |
                MFSmallWindowLauncherWindowLevelStateInteractionBlocked,
            -1.0
        );
        MFAssertOffset(
            MFSmallWindowLauncherWindowLevelStateAppPanel |
                MFSmallWindowLauncherWindowLevelStateLandscapePanda |
                MFSmallWindowLauncherWindowLevelStateInteractionBlocked,
            -1.0
        );

        double elevated = MFSmallWindowLauncherWindowLevelOffsetForState(
            MFSmallWindowLauncherWindowLevelStateAppPanel
        );
        assert(elevated > 0.02); // Above Mounted/Edge.
        assert(elevated > 0.01); // Above the short-lived startup cover.
        double stableBase =
            MFSmallWindowStablePresentationBaseForVisibleSwitcher(
                4.90, NO, 0.0);
        assert(fabs(stableBase - 4.90) < 0.0001);
        assert(stableBase > 1.0); // Above verified fullscreen App.
        double switcherOccludedBase =
            MFSmallWindowStablePresentationBaseForVisibleSwitcher(
                stableBase, YES, 4.0);
        assert(fabs(switcherOccludedBase - 3.95) < 0.0001);
        assert(switcherOccludedBase + elevated < 4.0);
        assert(fabs(
            MFSmallWindowStablePresentationBaseForVisibleSwitcher(
                stableBase, YES, 8.0) - stableBase
        ) < 0.0001);

        assert(MFSmallWindowClassifySystemOverlayOcclusion(
            YES, NO, 1.0, 5.0, stableBase));
        assert(MFSmallWindowClassifySystemOverlayOcclusion(
            YES, NO, 1.0, 1050.0, stableBase));
        assert(MFSmallWindowClassifySystemOverlayOcclusion(
            YES, NO, 0.5, 1080.0, stableBase));
        assert(!MFSmallWindowClassifySystemOverlayOcclusion(
            YES, YES, 1.0, 5.0, stableBase));
        assert(!MFSmallWindowClassifySystemOverlayOcclusion(
            YES, NO, 0.0, 1050.0, stableBase));
        assert(!MFSmallWindowClassifySystemOverlayOcclusion(
            YES, NO, 1.0, 4.89, stableBase));
        assert(!MFSmallWindowClassifySystemOverlayOcclusion(
            NO, NO, 1.0, 1080.0, stableBase));
        puts("MFSmallWindowLauncherWindowLevelPolicyTests passed");
    }
    return 0;
}
