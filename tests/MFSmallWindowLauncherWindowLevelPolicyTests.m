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

static void MFAssertLevel(
    MFSmallWindowLauncherWindowLevelState state,
    BOOL dockAvailable,
    double dockLevel,
    double expected
) {
    double actual = MFSmallWindowLauncherWindowLevelForState(
        state, 4.90, dockAvailable, dockLevel
    );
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

        MFAssertLevel(MFSmallWindowLauncherWindowLevelStateNone,
                      NO, 0.0, 3.90);
        MFAssertLevel(MFSmallWindowLauncherWindowLevelStatePortraitFan,
                      NO, 0.0, 25.01);
        MFAssertLevel(MFSmallWindowLauncherWindowLevelStatePortraitFan,
                      YES, 25.0, 25.01);
        MFAssertLevel(MFSmallWindowLauncherWindowLevelStatePortraitFan,
                      YES, 28.0, 28.01);
        MFAssertLevel(MFSmallWindowLauncherWindowLevelStateAppPanel,
                      YES, 25.0, 4.94);
        MFAssertLevel(MFSmallWindowLauncherWindowLevelStateLandscapePanda,
                      YES, 25.0, 4.94);
        MFAssertLevel(
            MFSmallWindowLauncherWindowLevelStatePortraitFan |
                MFSmallWindowLauncherWindowLevelStateInteractionBlocked,
            YES, 25.0, 3.90
        );
        assert(MFSmallWindowLauncherWindowLevelForState(
            MFSmallWindowLauncherWindowLevelStatePortraitFan,
            4.90, YES, 25.0) < 1050.0);

        double elevated = MFSmallWindowLauncherWindowLevelOffsetForState(
            MFSmallWindowLauncherWindowLevelStateAppPanel
        );
        assert(elevated > 0.02); // Above Mounted/Edge.
        assert(elevated > 0.01); // Above the short-lived startup cover.
        double stableBase = 4.90;
        assert(fabs(stableBase - 4.90) < 0.0001);
        assert(stableBase > 1.0); // Above verified fullscreen App.
        // AppSwitcher is transparent in places. Its exact window level is
        // still useful input-occlusion evidence, but visual correctness is a
        // reversible alpha/input gate rather than another numeric base.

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

        BOOL classified = NO;
        assert(MFSystemSwitcherActiveAfterPrepare(
            NO, YES, YES, YES, YES,
            MFSystemSwitcherTargetEnvironmentModeAppSwitcher,
            &classified));
        assert(classified);
        assert(!MFSystemSwitcherActiveAfterPrepare(
            YES, YES, YES, YES, YES,
            MFSystemSwitcherTargetEnvironmentModeApplication,
            &classified));
        assert(classified);
        assert(!MFSystemSwitcherActiveAfterPrepare(
            YES, YES, YES, YES, YES,
            MFSystemSwitcherTargetEnvironmentModeHomeScreen,
            &classified));
        assert(classified);
        assert(MFSystemSwitcherActiveAfterPrepare(
            YES, NO, YES, YES, YES,
            MFSystemSwitcherTargetEnvironmentModeApplication,
            &classified));
        assert(!classified);
        assert(MFSystemSwitcherActiveAfterPrepare(
            YES, YES, NO, YES, YES,
            MFSystemSwitcherTargetEnvironmentModeApplication,
            &classified));
        assert(!classified);
        assert(MFSystemSwitcherActiveAfterPrepare(
            YES, YES, YES, NO, YES,
            MFSystemSwitcherTargetEnvironmentModeApplication,
            &classified));
        assert(!classified);
        assert(MFSystemSwitcherActiveAfterPrepare(
            YES, YES, YES, YES, NO,
            MFSystemSwitcherTargetEnvironmentModeApplication,
            &classified));
        assert(!classified);
        assert(MFSystemSwitcherActiveAfterPrepare(
            YES, YES, YES, YES, YES,
            MFSystemSwitcherTargetEnvironmentModeUnrecognized,
            &classified));
        assert(!classified);
        puts("MFSmallWindowLauncherWindowLevelPolicyTests passed");
    }
    return 0;
}
