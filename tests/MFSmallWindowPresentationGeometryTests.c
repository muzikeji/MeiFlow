#include "../SmallWindow/Geometry/MFSmallWindowPresentationGeometry.h"

#include <assert.h>
#include <math.h>
#include <stdio.h>

static void assertNear(double first, double second) {
    assert(fabs(first - second) < 0.001);
}

static void assertAspect(MFSmallWindowPresentationGeometry geometry,
                         MFSmallWindowGeometrySize nativeSize) {
    assert(geometry.valid);
    assertNear(geometry.contentSize.width / geometry.contentSize.height,
               nativeSize.width / nativeSize.height);
    assertNear(geometry.contentSize.width,
               nativeSize.width * geometry.nativeToCardScale);
    assertNear(geometry.contentSize.height,
               nativeSize.height * geometry.nativeToCardScale);
}

int main(void) {
    MFSmallWindowGeometryRect portraitDisplay = {0, 0, 393, 852};
    MFSmallWindowGeometryRect landscapeDisplay = {0, 0, 852, 393};
    MFSmallWindowGeometryRect portraitSafe = {0, 59, 393, 759};
    MFSmallWindowGeometryRect landscapeSafe = {0, 0, 852, 393};
    MFSmallWindowGeometrySize portraitClient = {393, 852};
    MFSmallWindowGeometrySize landscapeClient = {852, 393};

    MFSmallWindowPresentationGeometry portraitPortrait =
        MFSmallWindowCalculatePresentationGeometry(
            portraitDisplay, portraitSafe, portraitClient,
            1.0, 0.5, 0.5, -1.0);
    assertAspect(portraitPortrait, portraitClient);
    assert(!portraitPortrait.displayLandscape);
    assert(!portraitPortrait.targetLandscape);
    assertNear(portraitPortrait.miniRoleScale, 0.34);

    MFSmallWindowPresentationGeometry portraitLandscape =
        MFSmallWindowCalculatePresentationGeometry(
            portraitDisplay, portraitSafe, landscapeClient,
            1.0, 0.5, 0.5, -1.0);
    assertAspect(portraitLandscape, landscapeClient);
    assert(!portraitLandscape.displayLandscape);
    assert(portraitLandscape.targetLandscape);
    assert(portraitLandscape.contentSize.width <= 380.001);
    assert(portraitLandscape.shellSize.height > 190.0);
    assert(portraitLandscape.shellSize.height < 216.0);
    assertNear(portraitLandscape.miniRoleScale, 0.45);

    // A portrait SpringBoard displaying a native landscape App uses the
    // dedicated landscape Mini profile. These literals come from the product
    // frame in 393 x 852 points: native aspect remains unchanged, the right
    // edge keeps a 10pt margin, and the default center sits at 12% height.
    MFSmallWindowPresentationGeometry portraitLandscapeDefaultMini =
        MFSmallWindowCalculatePresentationGeometry(
            portraitDisplay, portraitDisplay, landscapeClient,
            1.0, 0.5, 0.5, -1.0);
    assertAspect(portraitLandscapeDefaultMini, landscapeClient);
    assertNear(portraitLandscapeDefaultMini.miniRoleScale, 0.45);
    assertNear(portraitLandscapeDefaultMini.shellSize.width *
                   portraitLandscapeDefaultMini.miniRoleScale,
               171.0);
    assertNear(portraitLandscapeDefaultMini.shellSize.height *
                   portraitLandscapeDefaultMini.miniRoleScale,
               89.676760563);
    assertNear(portraitLandscapeDefaultMini.miniRightCenter.x, 297.5);
    assertNear(portraitLandscapeDefaultMini.miniRightCenter.y, 102.24);
    assertNear(portraitLandscapeDefaultMini.miniRightCenter.x + 85.5,
               383.0);

    // A user-saved vertical position remains authoritative over the new
    // profile default.
    MFSmallWindowPresentationGeometry portraitLandscapePersistedMini =
        MFSmallWindowCalculatePresentationGeometry(
            portraitDisplay, portraitDisplay, landscapeClient,
            1.0, 0.5, 0.5, 0.5);
    assertNear(portraitLandscapePersistedMini.miniRightCenter.y, 426.0);

    MFSmallWindowPresentationGeometry landscapePortrait =
        MFSmallWindowCalculatePresentationGeometry(
            landscapeDisplay, landscapeSafe, portraitClient,
            1.0, 0.5, 0.5, -1.0);
    assertAspect(landscapePortrait, portraitClient);
    assert(landscapePortrait.displayLandscape);
    assert(!landscapePortrait.targetLandscape);
    assertNear(landscapePortrait.launcherRailFrame.width, 52.0);
    assertNear(landscapePortrait.availableSlotFrame.x, 113.36);
    assertNear(landscapePortrait.landscapeDockAvatarDiameter, 41.44);
    assertNear(landscapePortrait.landscapeDockVisibleGap, 8.64);
    assertNear(landscapePortrait.miniRoleScale, 0.38);

    MFSmallWindowPresentationGeometry landscapeLandscape =
        MFSmallWindowCalculatePresentationGeometry(
            landscapeDisplay, landscapeSafe, landscapeClient,
            1.0, 0.5, 0.5, 0.5);
    assertAspect(landscapeLandscape, landscapeClient);
    assert(landscapeLandscape.displayLandscape);
    assert(landscapeLandscape.targetLandscape);
    assert(landscapeLandscape.miniLeftCenter.x <
        landscapeLandscape.miniRightCenter.x);
    assertNear(landscapeLandscape.miniRoleScale, 0.38);

    // A direct cold launch may display the system placeholder before UIKit's
    // interface-orientation query becomes authoritative.  When both physical
    // display and its UIKit mapping are ready, a portrait-local SpringBoard
    // canvas must still use the final physical landscape workspace instead of
    // the persisted portrait Lightweight scale.
    assert(MFSmallWindowShouldUseProvisionalColdLandscapeWorkspace(
        true, false, true, true, true));
    assert(!MFSmallWindowShouldUseProvisionalColdLandscapeWorkspace(
        false, false, true, true, true));
    assert(!MFSmallWindowShouldUseProvisionalColdLandscapeWorkspace(
        true, true, true, true, true));
    assert(!MFSmallWindowShouldUseProvisionalColdLandscapeWorkspace(
        true, false, false, true, true));
    assert(!MFSmallWindowShouldUseProvisionalColdLandscapeWorkspace(
        true, false, true, false, true));
    assert(!MFSmallWindowShouldUseProvisionalColdLandscapeWorkspace(
        true, false, true, true, false));

    MFSmallWindowDisplayWorkspaceContractState workspaceState = {
        .displayBasisStable = true,
        .geometryValid = true,
        .presentationCanvasReady = true,
        .displayLandscape = false,
        .targetConstrained = true,
        .targetLandscape = true,
        .landscapeWorkspaceActive = true,
        .portraitLandscapeCardActive = false,
        .deferredReflowPending = true
    };
    assert(!MFSmallWindowDisplayWorkspaceContractSatisfied(workspaceState));

    workspaceState.landscapeWorkspaceActive = false;
    workspaceState.portraitLandscapeCardActive = true;
    workspaceState.deferredReflowPending = false;
    assert(MFSmallWindowDisplayWorkspaceContractSatisfied(workspaceState));

    workspaceState.displayBasisStable = false;
    assert(!MFSmallWindowDisplayWorkspaceContractSatisfied(workspaceState));
    workspaceState.displayBasisStable = true;
    workspaceState.geometryValid = false;
    assert(!MFSmallWindowDisplayWorkspaceContractSatisfied(workspaceState));

    workspaceState.geometryValid = true;
    workspaceState.presentationCanvasReady = false;
    assert(!MFSmallWindowDisplayWorkspaceContractSatisfied(workspaceState));
    workspaceState.presentationCanvasReady = true;
    workspaceState.displayLandscape = true;
    workspaceState.landscapeWorkspaceActive = true;
    workspaceState.portraitLandscapeCardActive = false;
    assert(MFSmallWindowDisplayWorkspaceContractSatisfied(workspaceState));

    assert(MFSmallWindowShouldReplayDeferredDisplayWorkspaceReflow(
        true, false, true));
    assert(!MFSmallWindowShouldReplayDeferredDisplayWorkspaceReflow(
        true, true, true));
    assert(!MFSmallWindowShouldReplayDeferredDisplayWorkspaceReflow(
        true, false, false));
    assert(!MFSmallWindowShouldReplayDeferredDisplayWorkspaceReflow(
        false, false, true));

    assert(MFSmallWindowShouldAwaitStableDisplayBasisBeforeBootstrapCommit(
        true, false));
    assert(!MFSmallWindowShouldAwaitStableDisplayBasisBeforeBootstrapCommit(
        true, true));
    assert(!MFSmallWindowShouldAwaitStableDisplayBasisBeforeBootstrapCommit(
        false, false));

    puts("MFSmallWindowPresentationGeometryTests passed");
    return 0;
}
