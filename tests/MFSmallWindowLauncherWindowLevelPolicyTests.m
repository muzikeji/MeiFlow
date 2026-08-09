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
        assert(elevated < 30.0); // Still below verified CoverSheet=base+30.

        assert(MFSmallWindowClassifySystemOverlayOcclusion(
            YES, NO, 1.0, 1050.0, 1020.0));
        assert(MFSmallWindowClassifySystemOverlayOcclusion(
            YES, NO, 0.5, 1080.0, 1020.0));
        assert(!MFSmallWindowClassifySystemOverlayOcclusion(
            YES, YES, 1.0, 1050.0, 1020.0));
        assert(!MFSmallWindowClassifySystemOverlayOcclusion(
            YES, NO, 0.0, 1050.0, 1020.0));
        assert(!MFSmallWindowClassifySystemOverlayOcclusion(
            YES, NO, 1.0, 1019.0, 1020.0));
        assert(!MFSmallWindowClassifySystemOverlayOcclusion(
            NO, NO, 1.0, 1080.0, 1020.0));
        puts("MFSmallWindowLauncherWindowLevelPolicyTests passed");
    }
    return 0;
}
