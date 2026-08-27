#import <Foundation/Foundation.h>
#include <assert.h>
#include <math.h>
#include <stdio.h>

#import "../SmallWindow/Interaction/MFSmallWindowLauncherController.h"
#import "../SmallWindow/Service/MFSmallWindowEnvironment.h"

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
        state, 25.01, dockAvailable, dockLevel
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
                      NO, 0.0, 24.01);
        MFAssertLevel(MFSmallWindowLauncherWindowLevelStatePortraitFan,
                      NO, 0.0, 25.05);
        MFAssertLevel(MFSmallWindowLauncherWindowLevelStatePortraitFan,
                      YES, 25.0, 25.05);
        MFAssertLevel(MFSmallWindowLauncherWindowLevelStatePortraitFan,
                      YES, 28.0, 28.01);
        MFAssertLevel(MFSmallWindowLauncherWindowLevelStateAppPanel,
                      YES, 25.0, 25.05);
        MFAssertLevel(MFSmallWindowLauncherWindowLevelStateLandscapePanda,
                      YES, 25.0, 25.05);
        MFAssertLevel(
            MFSmallWindowLauncherWindowLevelStatePortraitFan |
                MFSmallWindowLauncherWindowLevelStateInteractionBlocked,
            YES, 25.0, 24.01
        );
        assert(MFSmallWindowLauncherWindowLevelForState(
            MFSmallWindowLauncherWindowLevelStatePortraitFan,
            25.01, YES, 25.0) < 1050.0);

        double elevated = MFSmallWindowLauncherWindowLevelOffsetForState(
            MFSmallWindowLauncherWindowLevelStateAppPanel
        );
        assert(elevated > 0.02); // Above Mounted/Edge.
        assert(elevated > 0.01); // Above the short-lived startup cover.
        double stableBase = 25.01;
        assert(fabs(stableBase - 25.01) < 0.0001);
        assert(stableBase > 25.0); // Above fullscreen App and FloatingDock.
        // AppSwitcher is transparent in places. Its exact window level is
        // still useful input-occlusion evidence, but visual correctness is a
        // reversible alpha/input gate rather than another numeric base.

        assert(!MFSmallWindowClassifySystemOverlayOcclusion(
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
            YES, NO, 1.0, 25.0, stableBase));
        assert(!MFSmallWindowClassifySystemOverlayOcclusion(
            NO, NO, 1.0, 1080.0, stableBase));

        assert(MFSmallWindowSwitcherVisualOcclusionAllowed(
            YES, YES, YES));
        assert(!MFSmallWindowSwitcherVisualOcclusionAllowed(
            YES, NO, YES));
        assert(!MFSmallWindowSwitcherVisualOcclusionAllowed(
            NO, YES, YES));
        assert(!MFSmallWindowSwitcherVisualOcclusionAllowed(
            YES, YES, NO));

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
