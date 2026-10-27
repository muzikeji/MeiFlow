// On the device (audit phase 4, 2026-10-27): the real
// MFSmallWindowLauncherController answers its window-level state and runs an
// orientation refresh. Replaces the Foundation slice of the same name, which
// spliced launcherWindowLevelState and the refresh gate into a stub host.
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wnullability-completeness"
#import "SmallWindow/Interaction/MFSmallWindowLauncherController.m"
#pragma clang diagnostic pop
#include <assert.h>

int main(void) {
    @autoreleasepool {
        MFSmallWindowLauncherController *launcher = [MFSmallWindowLauncherController new];
        launcher.landscapeMode = YES;
        launcher.orientationRouteResolved = YES;
        launcher.pandaOrbButton = [UIButton buttonWithType:UIButtonTypeCustom];
        MFSmallWindowLauncherWindowLevelState state = [launcher launcherWindowLevelState];
        assert((state & MFSmallWindowLauncherWindowLevelStateLandscapePanda) != 0 &&
               "edge-docked is still a visible control before any tap or drag expands it");
        assert((state & MFSmallWindowLauncherWindowLevelStatePortraitFan) == 0 && "no fan in landscape");
        launcher.pandaOrbButton.hidden = YES;
        assert(([launcher launcherWindowLevelState] & MFSmallWindowLauncherWindowLevelStateLandscapePanda) == 0 &&
               "a hidden orb is not a visible control");
        launcher.pandaOrbButton.hidden = NO;
        launcher.landscapeMode = NO;
        launcher.fanMenuVisible = YES;
        state = [launcher launcherWindowLevelState];
        assert((state & MFSmallWindowLauncherWindowLevelStatePortraitFan) != 0 && "the fan counts in portrait");
        assert((state & MFSmallWindowLauncherWindowLevelStateLandscapePanda) == 0 && "the orb does not count in portrait");
        launcher.hiddenForActiveWindow = YES;
        assert(([launcher launcherWindowLevelState] & MFSmallWindowLauncherWindowLevelStateInteractionBlocked) != 0 &&
               "hidden for an active window blocks interaction");
        launcher.hiddenForActiveWindow = NO;
        launcher.systemSwitcherVisuallyOccluded = YES;
        assert(([launcher launcherWindowLevelState] & MFSmallWindowLauncherWindowLevelStateInteractionBlocked) != 0 &&
               "a visually occluding Switcher blocks interaction");
        launcher.systemSwitcherVisuallyOccluded = NO;
        launcher.orientationRouteResolved = NO;
        assert(([launcher launcherWindowLevelState] & MFSmallWindowLauncherWindowLevelStateInteractionBlocked) != 0 &&
               "an unresolved orientation route blocks interaction");

        // The refresh records its reason and generation whatever the device's
        // own orientation evidence says in this process.
        NSUInteger generation = launcher.orientationRefreshGeneration;
        [launcher refreshOrientationForReason:@"device-test"];
        assert(launcher.orientationRefreshGeneration == generation + 1 &&
               [launcher.lastOrientationRefreshReason isEqualToString:@"device-test"] &&
               launcher.orientationResolutionRoute != nil);
        printf("launcher refresh on device: resolved=%d landscape=%d route=%s\n",
               launcher.orientationRouteResolved, launcher.landscapeMode,
               launcher.orientationResolutionRoute.UTF8String);
        // A second refresh on the same route changes nothing but the generation.
        BOOL resolved = launcher.orientationRouteResolved, landscape = launcher.landscapeMode;
        [launcher refreshOrientationForReason:@"device-test-again"];
        assert(launcher.orientationRefreshGeneration == generation + 2 &&
               launcher.orientationRouteResolved == resolved && launcher.landscapeMode == landscape);
    }
    puts("PASS launcher panda state (device): edge-visible orb, portrait fan, interaction blockers, same-route refresh");
    return 0;
}
