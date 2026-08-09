#include "../SmallWindow/MFSmallWindowInteractionGeometry.h"

#include <assert.h>
#include <math.h>
#include <stdio.h>

static void assertNear(double actual, double expected) {
    assert(fabs(actual - expected) < 0.0001);
}

static void assertRect(MFSmallWindowInteractionRect rect,
                       double x,
                       double y,
                       double width,
                       double height) {
    assertNear(rect.x, x);
    assertNear(rect.y, y);
    assertNear(rect.width, width);
    assertNear(rect.height, height);
}

static double centerX(MFSmallWindowInteractionRect rect) {
    return rect.x + rect.width * 0.5;
}

static double centerY(MFSmallWindowInteractionRect rect) {
    return rect.y + rect.height * 0.5;
}

static void assertFrameInside(MFSmallWindowInteractionRect frame,
                              MFSmallWindowInteractionRect bounds) {
    assert(frame.x >= bounds.x - 0.0001);
    assert(frame.y >= bounds.y - 0.0001);
    assert(frame.x + frame.width <= bounds.x + bounds.width + 0.0001);
    assert(frame.y + frame.height <= bounds.y + bounds.height + 0.0001);
}

int main(void) {
    assertNear(MF_SMALL_WINDOW_LIGHTWEIGHT_MINIMUM_SCALE, 0.70);
    assertNear(MF_SMALL_WINDOW_MINI_SCALE, 0.34);
    assert(MF_SMALL_WINDOW_LIGHTWEIGHT_MINIMUM_SCALE >
           MF_SMALL_WINDOW_MINI_SCALE * 2.0);

    // The production recognizer chooses a device-relative Flyme radius. This
    // helper remains deterministic for a representative 74.85799-point
    // quarter-circle input on a 393x852 display.
    const double triggerRadius = 74.85799;
    assert(MFSmallWindowPointIsInBottomCornerRadius(
        (MFSmallWindowInteractionPoint){0.0, 852.0},
        393.0, 852.0, true, triggerRadius, false
    ));
    assert(MFSmallWindowPointIsInBottomCornerRadius(
        (MFSmallWindowInteractionPoint){74.0, 852.0},
        393.0, 852.0, true, triggerRadius, false
    ));
    assert(MFSmallWindowPointIsInBottomCornerRadius(
        (MFSmallWindowInteractionPoint){52.0, 800.0},
        393.0, 852.0, true, triggerRadius, false
    ));
    assert(!MFSmallWindowPointIsInBottomCornerRadius(
        (MFSmallWindowInteractionPoint){75.0, 852.0},
        393.0, 852.0, true, triggerRadius, false
    ));
    assert(!MFSmallWindowPointIsInBottomCornerRadius(
        (MFSmallWindowInteractionPoint){0.0, 777.0},
        393.0, 852.0, true, triggerRadius, false
    ));
    assert(MFSmallWindowPointIsInBottomCornerRadius(
        (MFSmallWindowInteractionPoint){393.0, 852.0},
        393.0, 852.0, false, triggerRadius, false
    ));
    assert(!MFSmallWindowPointIsInBottomCornerRadius(
        (MFSmallWindowInteractionPoint){319.0, 778.0},
        393.0, 852.0, false, triggerRadius, false
    ));
    assert(MFSmallWindowPointIsInBottomCornerRadius(
        (MFSmallWindowInteractionPoint){319.0, 778.0},
        393.0, 852.0, false, triggerRadius, true
    ));

    assert(MFSmallWindowBottomActionForRelease(3.0, 44.0, 0.0) ==
           MFSmallWindowBottomActionFullscreen);
    assert(MFSmallWindowBottomActionForRelease(-3.0, -44.0, 0.0) ==
           MFSmallWindowBottomActionMini);
    assert(MFSmallWindowBottomActionForRelease(50.0, 44.0, 100.0) ==
           MFSmallWindowBottomActionNone);
    assert(MFSmallWindowBottomActionForRelease(0.0, 43.0, 500.0) ==
           MFSmallWindowBottomActionNone);
    assert(MFSmallWindowBottomActionForRelease(0.0, 60.0, -80.0) ==
           MFSmallWindowBottomActionNone);
    assert(MFSmallWindowBottomActionForRelease(0.0, -60.0, 80.0) ==
           MFSmallWindowBottomActionNone);

    MFSmallWindowBottomAction stickyBottomIntent =
        MFSmallWindowStickyBottomIntentForTranslation(
            MFSmallWindowBottomActionNone, 2.0, -45.0, 44.0
        );
    assert(stickyBottomIntent == MFSmallWindowBottomActionMini);
    assert(MFSmallWindowStickyBottomIntentForTranslation(
        stickyBottomIntent, 2.0, -12.0, 44.0
    ) == MFSmallWindowBottomActionMini);
    assert(MFSmallWindowStickyBottomIntentForTranslation(
        MFSmallWindowBottomActionNone, 60.0, -45.0, 44.0
    ) == MFSmallWindowBottomActionNone);
    assert(MFSmallWindowStickyBottomIntentForTranslation(
        MFSmallWindowBottomActionNone, 1.0, 44.0, 44.0
    ) == MFSmallWindowBottomActionFullscreen);
    assert(MFSmallWindowStickyIntentAfterCrossing(false, 24.0, 24.0));
    assert(MFSmallWindowStickyIntentAfterCrossing(true, 2.0, 24.0));
    assert(!MFSmallWindowStickyIntentAfterCrossing(false, 23.9, 24.0));

    assertNear(MFSmallWindowScaleForDiagonalResize(
        false, (MFSmallWindowInteractionPoint){40.0, 0.0},
        200.0, 400.0, 1.0, 0.5, 1.5
    ), 1.04);
    assertNear(MFSmallWindowScaleForDiagonalResize(
        true, (MFSmallWindowInteractionPoint){-40.0, 0.0},
        200.0, 400.0, 1.0, 0.5, 1.5
    ), 1.04);
    assertNear(MFSmallWindowScaleForDiagonalResize(
        false, (MFSmallWindowInteractionPoint){0.0, 40.0},
        200.0, 400.0, 1.0, 0.5, 1.5
    ), 1.08);
    assertNear(MFSmallWindowScaleForDiagonalResize(
        false, (MFSmallWindowInteractionPoint){-1000.0, -1000.0},
        200.0, 400.0, 1.0, 0.5, 1.5
    ), 0.5);
    assertNear(MFSmallWindowScaleForDiagonalResize(
        false, (MFSmallWindowInteractionPoint){NAN, 0.0},
        200.0, 400.0, 1.0, 0.5, 1.5
    ), 1.0);

    MFSmallWindowInteractionRect physicalScreen = {
        0.0, 0.0, 393.0, 852.0
    };
    assert(MFSmallWindowMiniReleaseActionForGesture(
        true, (MFSmallWindowInteractionPoint){8.0, 3.0},
        (MFSmallWindowInteractionPoint){0.0, 0.0},
        (MFSmallWindowInteractionPoint){70.0, 130.0}, physicalScreen, 42.0
    ) == MFSmallWindowMiniReleaseActionSettleLeft);
    assert(MFSmallWindowMiniReleaseActionForGesture(
        true, (MFSmallWindowInteractionPoint){-34.0, 2.0},
        (MFSmallWindowInteractionPoint){0.0, 0.0},
        (MFSmallWindowInteractionPoint){18.0, 130.0}, physicalScreen, 42.0
    ) == MFSmallWindowMiniReleaseActionHideLeft);
    assert(MFSmallWindowMiniReleaseActionForGesture(
        false, (MFSmallWindowInteractionPoint){34.0, 2.0},
        (MFSmallWindowInteractionPoint){0.0, 0.0},
        (MFSmallWindowInteractionPoint){375.0, 130.0}, physicalScreen, 42.0
    ) == MFSmallWindowMiniReleaseActionHideRight);
    assert(MFSmallWindowMiniReleaseActionForGesture(
        true, (MFSmallWindowInteractionPoint){190.0, 4.0},
        (MFSmallWindowInteractionPoint){0.0, 0.0},
        (MFSmallWindowInteractionPoint){220.0, 130.0}, physicalScreen, 42.0
    ) == MFSmallWindowMiniReleaseActionDockRight);
    assert(MFSmallWindowMiniReleaseActionForGesture(
        false, (MFSmallWindowInteractionPoint){-190.0, 4.0},
        (MFSmallWindowInteractionPoint){0.0, 0.0},
        (MFSmallWindowInteractionPoint){170.0, 130.0}, physicalScreen, 42.0
    ) == MFSmallWindowMiniReleaseActionDockLeft);
    assert(MFSmallWindowMiniReleaseActionForGesture(
        false, (MFSmallWindowInteractionPoint){4.0, -54.0},
        (MFSmallWindowInteractionPoint){0.0, -200.0},
        (MFSmallWindowInteractionPoint){340.0, 76.0}, physicalScreen, 42.0
    ) == MFSmallWindowMiniReleaseActionClose);
    assert(MFSmallWindowMiniReleaseActionForGesture(
        false, (MFSmallWindowInteractionPoint){NAN, 0.0},
        (MFSmallWindowInteractionPoint){0.0, 0.0},
        (MFSmallWindowInteractionPoint){340.0, 130.0}, physicalScreen, 42.0
    ) == MFSmallWindowMiniReleaseActionSettleRight);

    MFSmallWindowMiniGestureIntent stickyMiniIntent =
        MFSmallWindowStickyMiniIntentForGesture(
            MFSmallWindowMiniGestureIntentNone,
            false,
            (MFSmallWindowInteractionPoint){4.0, -54.0},
            (MFSmallWindowInteractionPoint){340.0, 76.0},
            physicalScreen,
            42.0
        );
    assert(stickyMiniIntent == MFSmallWindowMiniGestureIntentClose);
    assert(MFSmallWindowStickyMiniIntentForGesture(
        stickyMiniIntent,
        false,
        (MFSmallWindowInteractionPoint){1.0, -4.0},
        (MFSmallWindowInteractionPoint){340.0, 126.0},
        physicalScreen,
        42.0
    ) == MFSmallWindowMiniGestureIntentClose);
    assert(MFSmallWindowMiniReleaseActionForIntent(
        stickyMiniIntent, false
    ) == MFSmallWindowMiniReleaseActionClose);
    assert(MFSmallWindowStickyMiniIntentForGesture(
        MFSmallWindowMiniGestureIntentNone,
        true,
        (MFSmallWindowInteractionPoint){190.0, 3.0},
        (MFSmallWindowInteractionPoint){220.0, 130.0},
        physicalScreen,
        42.0
    ) == MFSmallWindowMiniGestureIntentDockRight);
    assert(MFSmallWindowStickyMiniIntentForGesture(
        MFSmallWindowMiniGestureIntentNone,
        true,
        (MFSmallWindowInteractionPoint){-34.0, 2.0},
        (MFSmallWindowInteractionPoint){18.0, 130.0},
        physicalScreen,
        42.0
    ) == MFSmallWindowMiniGestureIntentHideLeft);

    MFSmallWindowInteractionRect visualFrame = {97.0, 200.0, 199.0, 430.0};
    MFSmallWindowInteractionRect screenBounds = {0.0, 0.0, 393.0, 852.0};
    MFSmallWindowInteractionRegions regions =
        MFSmallWindowInteractionRegionsForVisualFrame(
            visualFrame, screenBounds, 52.0, 46.0, 18.0
        );
    assertRect(regions.top, 97.0, 182.0, 199.0, 52.0);
    assertRect(regions.bottom, 143.0, 596.0, 107.0, 52.0);
    assertRect(regions.bottomLeftResize, 79.0, 596.0, 64.0, 52.0);
    assertRect(regions.bottomRightResize, 250.0, 596.0, 64.0, 52.0);

    MFSmallWindowInteractionRect edgeVisualFrame = {2.0, 4.0, 199.0, 430.0};
    regions = MFSmallWindowInteractionRegionsForVisualFrame(
        edgeVisualFrame, screenBounds, 52.0, 46.0, 18.0
    );
    assertRect(regions.top, 2.0, 0.0, 199.0, 38.0);
    assertRect(regions.bottom, 48.0, 400.0, 107.0, 52.0);
    assertRect(regions.bottomLeftResize, 0.0, 400.0, 48.0, 52.0);
    assertRect(regions.bottomRightResize, 155.0, 400.0, 64.0, 52.0);

    MFSmallWindowInteractionRect invalidFrame = {0.0, 0.0, 0.0, 10.0};
    regions = MFSmallWindowInteractionRegionsForVisualFrame(
        invalidFrame, screenBounds, 52.0, 46.0, 18.0
    );
    assertNear(regions.top.width, 0.0);

    // More stays nearest the physical corner while app items occupy one
    // circular fan. Visual and magnetic hit frames share the safe geometry and
    // right-side results are exact mirrors.
    MFSmallWindowInteractionRect safeBounds = {0.0, 0.0, 393.0, 818.0};
    MFFlymeLauncherItemLayout leftMoreLayout =
        MFFlymeLauncherItemLayoutForIndex(
            screenBounds, safeBounds, true, 0, 5, 44.0, 14.0
        );
    MFFlymeLauncherItemLayout rightMoreLayout =
        MFFlymeLauncherItemLayoutForIndex(
            screenBounds, safeBounds, false, 0, 5, 44.0, 14.0
        );
    assertRect(leftMoreLayout.visualFrame, 36.0, 774.0, 44.0, 44.0);
    assertRect(rightMoreLayout.visualFrame, 313.0, 774.0, 44.0, 44.0);
    assertFrameInside(leftMoreLayout.hitFrame, safeBounds);
    assertFrameInside(rightMoreLayout.hitFrame, safeBounds);
    assertNear(rightMoreLayout.hitFrame.x,
        393.0 - leftMoreLayout.hitFrame.x - leftMoreLayout.hitFrame.width);

    double moreRadius = hypot(centerX(leftMoreLayout.visualFrame),
                              852.0 - centerY(leftMoreLayout.visualFrame));
    double appRadius = 0.0;
    double priorAngle = 0.0;
    for (unsigned long itemIndex = 1; itemIndex < 5; itemIndex += 1) {
        MFFlymeLauncherItemLayout leftLayout =
            MFFlymeLauncherItemLayoutForIndex(
                screenBounds, safeBounds, true, itemIndex, 5, 44.0, 14.0
            );
        MFFlymeLauncherItemLayout rightLayout =
            MFFlymeLauncherItemLayoutForIndex(
                screenBounds, safeBounds, false, itemIndex, 5, 44.0, 14.0
            );
        MFSmallWindowInteractionRect left = leftLayout.visualFrame;
        MFSmallWindowInteractionRect right = rightLayout.visualFrame;
        assertFrameInside(left, safeBounds);
        assertFrameInside(right, safeBounds);
        assert(left.y + left.height <= 748.0001);
        assert(right.y + right.height <= 748.0001);
        assertFrameInside(leftLayout.hitFrame, safeBounds);
        assertFrameInside(rightLayout.hitFrame, safeBounds);
        assertNear(right.x, 393.0 - left.x - left.width);
        assertNear(right.y, left.y);
        assertNear(rightLayout.hitFrame.x,
            393.0 - leftLayout.hitFrame.x - leftLayout.hitFrame.width);
        assertNear(rightLayout.hitFrame.y, leftLayout.hitFrame.y);

        double radius = hypot(centerX(left), 852.0 - centerY(left));
        if (itemIndex == 1) {
            appRadius = radius;
            assert(appRadius > moreRadius);
        } else {
            assertNear(radius, appRadius);
        }
        double angle = atan2(852.0 - centerY(left), centerX(left));
        assert(angle > priorAngle);
        priorAngle = angle;
    }

    // Six quick apps plus More stay above the Home-indicator safe boundary and
    // retain approximately one icon-width of chord separation.
    MFSmallWindowInteractionRect previous = {0};
    appRadius = 0.0;
    for (unsigned long itemIndex = 1; itemIndex < 7; itemIndex += 1) {
        MFFlymeLauncherItemLayout layout =
            MFFlymeLauncherItemLayoutForIndex(
                screenBounds, safeBounds, true, itemIndex, 7, 44.0, 14.0
            );
        assertFrameInside(layout.visualFrame, safeBounds);
        assertFrameInside(layout.hitFrame, safeBounds);
        assert(layout.visualFrame.y + layout.visualFrame.height <= 748.0001);
        double radius = hypot(centerX(layout.visualFrame),
                              852.0 - centerY(layout.visualFrame));
        if (itemIndex == 1) {
            appRadius = radius;
        } else {
            assertNear(radius, appRadius);
            double spacing = hypot(
                centerX(layout.visualFrame) - centerX(previous),
                centerY(layout.visualFrame) - centerY(previous)
            );
            assert(spacing >= 47.999);
        }
        previous = layout.visualFrame;
    }

    MFSmallWindowInteractionRect compatibilityFrame =
        MFFlymeLauncherItemFrame(
            screenBounds, safeBounds, true, 2, 5, 44.0
        );
    MFFlymeLauncherItemLayout compatibilityLayout =
        MFFlymeLauncherItemLayoutForIndex(
            screenBounds, safeBounds, true, 2, 5, 44.0, 0.0
        );
    assertRect(compatibilityFrame,
               compatibilityLayout.visualFrame.x,
               compatibilityLayout.visualFrame.y,
               compatibilityLayout.visualFrame.width,
               compatibilityLayout.visualFrame.height);

    // Compact safe areas compress the common arc radius as a group rather than
    // allowing later icons to escape or collapsing into a vertical stack.
    MFSmallWindowInteractionRect compactScreen = {0.0, 0.0, 220.0, 360.0};
    MFSmallWindowInteractionRect compactSafe = {8.0, 12.0, 204.0, 320.0};
    double compactRadius = 0.0;
    for (unsigned long itemIndex = 1; itemIndex < 6; itemIndex += 1) {
        MFSmallWindowInteractionRect frame = MFFlymeLauncherItemFrame(
            compactScreen, compactSafe, true, itemIndex, 6, 44.0
        );
        assertFrameInside(frame, compactSafe);
        double radius = hypot(centerX(frame), 360.0 - centerY(frame));
        if (itemIndex == 1) {
            compactRadius = radius;
        } else {
            assertNear(radius, compactRadius);
        }
    }

    MFSmallWindowInteractionRect invalidLauncherFrame =
        MFFlymeLauncherItemFrame(
            screenBounds, safeBounds, true, 5, 5, 44.0
        );
    assertRect(invalidLauncherFrame, 0.0, 0.0, 0.0, 0.0);
    MFFlymeLauncherItemLayout invalidLauncherLayout =
        MFFlymeLauncherItemLayoutForIndex(
            screenBounds, safeBounds, true, 0, 1, 44.0, -1.0
        );
    assertRect(invalidLauncherLayout.visualFrame,
               0.0, 0.0, 0.0, 0.0);

    puts("MFSmallWindowInteractionGeometryTests passed");
    return 0;
}
