#include "../SmallWindow/MFSmallWindowInteractionGeometry.h"

#include <assert.h>
#include <math.h>
#include <stdio.h>

static void assertNear(double actual, double expected) {
    if (fabs(actual - expected) >= 0.0001) {
        fprintf(stderr, "assertNear actual=%.9f expected=%.9f\n",
                actual, expected);
    }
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

static void assertFramesShareCircle(
    const MFSmallWindowInteractionRect *frames,
    unsigned long count
) {
    assert(frames != NULL);
    assert(count >= 3);
    double x1 = centerX(frames[0]);
    double y1 = centerY(frames[0]);
    double x2 = centerX(frames[1]);
    double y2 = centerY(frames[1]);
    double x3 = centerX(frames[2]);
    double y3 = centerY(frames[2]);
    double divisor = 2.0 * (
        x1 * (y2 - y3) +
        x2 * (y3 - y1) +
        x3 * (y1 - y2)
    );
    assert(fabs(divisor) > 0.0001);
    double firstSquared = x1 * x1 + y1 * y1;
    double secondSquared = x2 * x2 + y2 * y2;
    double thirdSquared = x3 * x3 + y3 * y3;
    double circleCenterX = (
        firstSquared * (y2 - y3) +
        secondSquared * (y3 - y1) +
        thirdSquared * (y1 - y2)
    ) / divisor;
    double circleCenterY = (
        firstSquared * (x3 - x2) +
        secondSquared * (x1 - x3) +
        thirdSquared * (x2 - x1)
    ) / divisor;
    double radius = hypot(x1 - circleCenterX, y1 - circleCenterY);
    for (unsigned long index = 1; index < count; index += 1) {
        assertNear(hypot(centerX(frames[index]) - circleCenterX,
                         centerY(frames[index]) - circleCenterY),
                   radius);
    }
}

static void assertFrameInset(MFSmallWindowInteractionRect frame,
                             MFSmallWindowInteractionRect bounds,
                             double minimumInset) {
    assert(frame.x >= bounds.x + minimumInset - 0.0001);
    assert(frame.y >= bounds.y + minimumInset - 0.0001);
    assert(frame.x + frame.width <=
           bounds.x + bounds.width - minimumInset + 0.0001);
    assert(frame.y + frame.height <=
           bounds.y + bounds.height - minimumInset + 0.0001);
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

    // More is the lowest endpoint of the same continuous Flyme curve as every
    // quick app. The visuals stay compact, magnetic hit frames keep a physical
    // safe-edge margin, and right-side results are exact mirrors.
    MFSmallWindowInteractionRect safeBounds = {0.0, 0.0, 393.0, 818.0};
    const double launcherItemExtent = 40.0;
    const double launcherHitExpansion = 12.0;
    MFSmallWindowInteractionRect previousLeft = {0};
    MFSmallWindowInteractionRect sevenItemFrames[7] = {{0}};
    double priorSpacing = 0.0;
    for (unsigned long itemIndex = 0; itemIndex < 7; itemIndex += 1) {
        MFFlymeLauncherItemLayout leftLayout =
            MFFlymeLauncherItemLayoutForIndex(
                screenBounds, safeBounds, true, itemIndex, 7,
                launcherItemExtent, launcherHitExpansion
            );
        MFFlymeLauncherItemLayout rightLayout =
            MFFlymeLauncherItemLayoutForIndex(
                screenBounds, safeBounds, false, itemIndex, 7,
                launcherItemExtent, launcherHitExpansion
            );
        MFSmallWindowInteractionRect left = leftLayout.visualFrame;
        MFSmallWindowInteractionRect right = rightLayout.visualFrame;
        assertFrameInset(left, safeBounds, 12.0);
        assertFrameInset(right, safeBounds, 12.0);
        assertFrameInset(leftLayout.hitFrame, safeBounds, 12.0);
        assertFrameInset(rightLayout.hitFrame, safeBounds, 12.0);
        assertNear(right.x, 393.0 - left.x - left.width);
        assertNear(right.y, left.y);
        assertNear(rightLayout.hitFrame.x,
            393.0 - leftLayout.hitFrame.x - leftLayout.hitFrame.width);
        assertNear(rightLayout.hitFrame.y, leftLayout.hitFrame.y);
        sevenItemFrames[itemIndex] = left;
        if (itemIndex == 0) {
            // More follows the measured Flyme inset instead of sitting at the
            // physical safe-area corner.
            assertRect(left, 255.1, 726.352, 40.0, 40.0);
        } else {
            assert(centerX(left) < centerX(previousLeft));
            assert(centerY(left) < centerY(previousLeft));
            double spacing = hypot(centerX(left) - centerX(previousLeft),
                                   centerY(left) - centerY(previousLeft));
            assert(spacing >= launcherItemExtent - 0.0001);
            assert(spacing <= launcherItemExtent + 28.0001);
            if (itemIndex == 1) {
                priorSpacing = spacing;
            } else {
                assertNear(spacing, priorSpacing);
            }
        }
        previousLeft = left;
    }
    assertFramesShareCircle(sevenItemFrames, 7);

    // The user's current More + three-app menu must no longer collapse into
    // the near-vertical 62...111pt x-range. These centers are the direct
    // 393x852 projection of the measured Flyme reference circle.
    const double expectedLeftFourItemCenters[4][2] = {
        {275.100000, 746.352000},
        {240.051889, 689.473129},
        {192.873859, 642.167636},
        {136.089759, 606.966187}
    };
    MFSmallWindowInteractionRect fourItemFrames[4] = {{0}};
    for (unsigned long itemIndex = 0; itemIndex < 4; itemIndex += 1) {
        MFFlymeLauncherItemLayout layout =
            MFFlymeLauncherItemLayoutForIndex(
                screenBounds, safeBounds, true, itemIndex, 4,
                launcherItemExtent, launcherHitExpansion
            );
        fourItemFrames[itemIndex] = layout.visualFrame;
        assertNear(centerX(layout.visualFrame),
                   expectedLeftFourItemCenters[itemIndex][0]);
        assertNear(centerY(layout.visualFrame),
                   expectedLeftFourItemCenters[itemIndex][1]);
    }
    assertFramesShareCircle(fourItemFrames, 4);

    // The five-slot Flyme sample preserves the extracted 0.30W / 0.876H More
    // center, 0.735W circle radius and 0.17W center chord.
    MFSmallWindowInteractionRect fiveItemFrames[5] = {{0}};
    for (unsigned long itemIndex = 0; itemIndex < 5; itemIndex += 1) {
        fiveItemFrames[itemIndex] = MFFlymeLauncherItemLayoutForIndex(
            screenBounds, safeBounds, false, itemIndex, 5,
            launcherItemExtent, launcherHitExpansion
        ).visualFrame;
    }
    assertNear(centerX(fiveItemFrames[0]) / screenBounds.width, 0.30);
    assertNear(centerY(fiveItemFrames[0]) / screenBounds.height, 0.876);
    assertNear(hypot(centerX(fiveItemFrames[1]) -
                         centerX(fiveItemFrames[0]),
                     centerY(fiveItemFrames[1]) -
                         centerY(fiveItemFrames[0])) /
                   screenBounds.width,
               0.17);
    assertFramesShareCircle(fiveItemFrames, 5);

    // Every catalog size from More-only through the six-app maximum keeps the
    // same ordered endpoint/curve contract; geometry must not only work for
    // the maximum-count special case.
    for (unsigned long itemCount = 1; itemCount <= 7; itemCount += 1) {
        MFSmallWindowInteractionRect prior = {0};
        for (unsigned long itemIndex = 0;
             itemIndex < itemCount;
             itemIndex += 1) {
            MFFlymeLauncherItemLayout layout =
                MFFlymeLauncherItemLayoutForIndex(
                    screenBounds, safeBounds, true, itemIndex, itemCount,
                    launcherItemExtent, launcherHitExpansion
                );
            assertNear(layout.visualFrame.width, launcherItemExtent);
            assertFrameInset(layout.visualFrame, safeBounds, 12.0);
            assertFrameInset(layout.hitFrame, safeBounds, 12.0);
            if (itemIndex > 0) {
                assert(centerX(layout.visualFrame) < centerX(prior));
                assert(centerY(layout.visualFrame) < centerY(prior));
                assert(hypot(centerX(layout.visualFrame) - centerX(prior),
                             centerY(layout.visualFrame) - centerY(prior)) >=
                       launcherItemExtent - 0.0001);
            }
            prior = layout.visualFrame;
        }
    }

    MFSmallWindowInteractionRect compatibilityFrame =
        MFFlymeLauncherItemFrame(
            screenBounds, safeBounds, true, 2, 5, launcherItemExtent
        );
    MFFlymeLauncherItemLayout compatibilityLayout =
        MFFlymeLauncherItemLayoutForIndex(
            screenBounds, safeBounds, true, 2, 5,
            launcherItemExtent, 0.0
        );
    assertRect(compatibilityFrame,
               compatibilityLayout.visualFrame.x,
               compatibilityLayout.visualFrame.y,
               compatibilityLayout.visualFrame.width,
               compatibilityLayout.visualFrame.height);

    // A supported compact portrait display keeps all seven centers on one
    // non-overlapping curve without growing an unbounded fan radius.
    MFSmallWindowInteractionRect compactScreen = {0.0, 0.0, 320.0, 568.0};
    MFSmallWindowInteractionRect compactSafe = {8.0, 20.0, 304.0, 514.0};
    previousLeft = (MFSmallWindowInteractionRect){0};
    MFSmallWindowInteractionRect compactFrames[7] = {{0}};
    for (unsigned long itemIndex = 0; itemIndex < 7; itemIndex += 1) {
        MFFlymeLauncherItemLayout layout =
            MFFlymeLauncherItemLayoutForIndex(
                compactScreen, compactSafe, true, itemIndex, 7,
                launcherItemExtent, launcherHitExpansion
            );
        MFFlymeLauncherItemLayout mirrored =
            MFFlymeLauncherItemLayoutForIndex(
                compactScreen, compactSafe, false, itemIndex, 7,
                launcherItemExtent, launcherHitExpansion
            );
        assertFrameInset(layout.visualFrame, compactSafe, 12.0);
        assertFrameInset(layout.hitFrame, compactSafe, 12.0);
        assertFrameInset(mirrored.visualFrame, compactSafe, 12.0);
        assertFrameInset(mirrored.hitFrame, compactSafe, 12.0);
        assertNear(mirrored.visualFrame.x,
            compactSafe.x + compactSafe.width -
                (layout.visualFrame.x - compactSafe.x) -
                layout.visualFrame.width);
        assertNear(mirrored.visualFrame.y, layout.visualFrame.y);
        compactFrames[itemIndex] = layout.visualFrame;
        if (itemIndex > 0) {
            double spacing = hypot(
                centerX(layout.visualFrame) - centerX(previousLeft),
                centerY(layout.visualFrame) - centerY(previousLeft)
            );
            assert(spacing >= launcherItemExtent - 0.0001);
            assert(centerX(layout.visualFrame) < centerX(previousLeft));
            assert(centerY(layout.visualFrame) < centerY(previousLeft));
        }
        previousLeft = layout.visualFrame;
    }
    assertFramesShareCircle(compactFrames, 7);

    // A single More item uses the same safely inset curve endpoint.
    MFFlymeLauncherItemLayout singleMoreLayout =
        MFFlymeLauncherItemLayoutForIndex(
            screenBounds, safeBounds, true, 0, 1,
            launcherItemExtent, launcherHitExpansion
        );
    assertRect(singleMoreLayout.visualFrame,
               255.1, 726.352, 40.0, 40.0);
    assertFrameInset(singleMoreLayout.hitFrame, safeBounds, 12.0);

    MFSmallWindowInteractionRect invalidLauncherFrame =
        MFFlymeLauncherItemFrame(
            screenBounds, safeBounds, true, 5, 5, launcherItemExtent
        );
    assertRect(invalidLauncherFrame, 0.0, 0.0, 0.0, 0.0);
    MFFlymeLauncherItemLayout invalidLauncherLayout =
        MFFlymeLauncherItemLayoutForIndex(
            screenBounds, safeBounds, true, 0, 1,
            launcherItemExtent, -1.0
        );
    assertRect(invalidLauncherLayout.visualFrame,
               0.0, 0.0, 0.0, 0.0);

    puts("MFSmallWindowInteractionGeometryTests passed");
    return 0;
}
