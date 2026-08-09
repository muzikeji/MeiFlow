#import <Foundation/Foundation.h>
#include <assert.h>
#include <math.h>
#include <stdio.h>

#import "../SmallWindow/MFSmallWindowLauncherController.h"

static void MFAssertOffset(
    MFSmallWindowLauncherWindowLevelState state,
    double expected
) {
    double actual = MFSmallWindowLauncherWindowLevelOffsetForState(state);
    assert(fabs(actual - expected) < 0.0001);
}

int main(void) {
    @autoreleasepool {
        MFAssertOffset(MFSmallWindowLauncherWindowLevelStateNone, -2.0);
        MFAssertOffset(
            MFSmallWindowLauncherWindowLevelStatePortraitFan,
            -0.25
        );
        MFAssertOffset(
            MFSmallWindowLauncherWindowLevelStateAppPanel,
            -0.25
        );
        MFAssertOffset(
            MFSmallWindowLauncherWindowLevelStateLandscapePanda,
            -0.25
        );
        MFAssertOffset(
            MFSmallWindowLauncherWindowLevelStatePortraitFan |
                MFSmallWindowLauncherWindowLevelStateAppPanel,
            -0.25
        );
        MFAssertOffset(
            MFSmallWindowLauncherWindowLevelStatePortraitFan |
                MFSmallWindowLauncherWindowLevelStateInteractionBlocked,
            -2.0
        );
        MFAssertOffset(
            MFSmallWindowLauncherWindowLevelStateAppPanel |
                MFSmallWindowLauncherWindowLevelStateLandscapePanda |
                MFSmallWindowLauncherWindowLevelStateInteractionBlocked,
            -2.0
        );

        double elevated = MFSmallWindowLauncherWindowLevelOffsetForState(
            MFSmallWindowLauncherWindowLevelStateAppPanel
        );
        assert(elevated > -0.99); // Above the frontmost MeiFlow shell.
        assert(elevated > -0.50); // Above the short-lived startup cover.
        assert(elevated < 0.0);   // Still below system Alert windows.
        puts("MFSmallWindowLauncherWindowLevelPolicyTests passed");
    }
    return 0;
}
