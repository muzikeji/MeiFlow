#include "../SmallWindow/Geometry/MFSmallWindowInteractionGeometry.h"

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

static int pointInsideRect(MFSmallWindowInteractionPoint point,
                           MFSmallWindowInteractionRect rect) {
    return point.x >= rect.x && point.y >= rect.y &&
        point.x <= rect.x + rect.width &&
        point.y <= rect.y + rect.height;
}

static double centerX(MFSmallWindowInteractionRect rect) {
    return rect.x + rect.width * 0.5;
}

static double centerY(MFSmallWindowInteractionRect rect) {
    return rect.y + rect.height * 0.5;
}

static double assertFramesShareCircle(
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
    return radius;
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

static void assertExpandedHitFrame(
    MFSmallWindowLauncherItemLayout layout,
    MFSmallWindowInteractionRect bounds,
    double expansion
) {
    double minimumX = fmax(bounds.x, layout.visualFrame.x - expansion);
    double minimumY = fmax(bounds.y, layout.visualFrame.y - expansion);
    double maximumX = fmin(
        bounds.x + bounds.width,
        layout.visualFrame.x + layout.visualFrame.width + expansion
    );
    double maximumY = fmin(
        bounds.y + bounds.height,
        layout.visualFrame.y + layout.visualFrame.height + expansion
    );
    assertRect(layout.hitFrame,
               minimumX,
               minimumY,
               maximumX - minimumX,
               maximumY - minimumY);
    assert(layout.hitFrame.width > 0.0);
    assert(layout.hitFrame.height > 0.0);
}

int main(void) {
    // App portrait keyboard coordinates stay portrait while the carrier lives
    // in a landscape physical display. A full frame cannot become empty.
    MFSmallWindowInteractionRect refPortrait = {0,0,393,852};
    MFSmallWindowInteractionRect refLandscape = {0,0,852,393};
    MFSmallWindowInteractionRect portraitKeyboard = {0,573.6666667,393,278.3333333};
    MFSmallWindowInteractionRect external = MFKeyboardCarrierVisualFrameForReference(
        refLandscape, refPortrait, portraitKeyboard);
    assert(fabs(external.x-476)<.01 &&
           fabs(external.y-126.7463953)<.01);
    assert(fabs(external.width-359)<.01 &&
           fabs(external.height-254.2536047)<.01);
    external = MFKeyboardCarrierVisualFrameForReference(
        refLandscape, refPortrait,
        (MFSmallWindowInteractionRect){0,536,393,316}
    );
    assert(fabs(external.x-476)<.01 &&
           fabs(external.y-92.3384224)<.01);
    assert(fabs(external.width-359)<.01 &&
           fabs(external.height-288.6615776)<.01);
    MFSmallWindowInteractionRect nativeLandscapeKeyboard = {0,193,852,200};
    external = MFKeyboardCarrierVisualFrameForReference(refLandscape, refLandscape, nativeLandscapeKeyboard);
    assert(external.width > external.height && external.x>=0 && external.y>=0);
    assert(external.x+external.width<=852 && external.y+external.height<=393);
    external = MFKeyboardCarrierVisualFrameForReference(refPortrait, refLandscape, nativeLandscapeKeyboard);
    assert(external.width<=393 && external.height>0);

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
        true, false, (MFSmallWindowInteractionPoint){8.0, 3.0},
        (MFSmallWindowInteractionPoint){0.0, 0.0},
        (MFSmallWindowInteractionPoint){70.0, 130.0}, physicalScreen, 42.0
    ) == MFSmallWindowMiniReleaseActionSettleLeft);
    assert(MFSmallWindowMiniReleaseActionForGesture(
        true, false, (MFSmallWindowInteractionPoint){-34.0, 2.0},
        (MFSmallWindowInteractionPoint){0.0, 0.0},
        (MFSmallWindowInteractionPoint){18.0, 130.0}, physicalScreen, 42.0
    ) == MFSmallWindowMiniReleaseActionHideLeft);
    assert(MFSmallWindowMiniReleaseActionForGesture(
        false, false, (MFSmallWindowInteractionPoint){34.0, 2.0},
        (MFSmallWindowInteractionPoint){0.0, 0.0},
        (MFSmallWindowInteractionPoint){375.0, 130.0}, physicalScreen, 42.0
    ) == MFSmallWindowMiniReleaseActionHideRight);
    assert(MFSmallWindowMiniReleaseActionForGesture(
        true, false, (MFSmallWindowInteractionPoint){190.0, 4.0},
        (MFSmallWindowInteractionPoint){0.0, 0.0},
        (MFSmallWindowInteractionPoint){220.0, 130.0}, physicalScreen, 42.0
    ) == MFSmallWindowMiniReleaseActionDockRight);
    assert(MFSmallWindowMiniReleaseActionForGesture(
        false, false, (MFSmallWindowInteractionPoint){-190.0, 4.0},
        (MFSmallWindowInteractionPoint){0.0, 0.0},
        (MFSmallWindowInteractionPoint){170.0, 130.0}, physicalScreen, 42.0
    ) == MFSmallWindowMiniReleaseActionDockLeft);
    assert(MFSmallWindowMiniReleaseActionForGesture(
        false, true, (MFSmallWindowInteractionPoint){4.0, -54.0},
        (MFSmallWindowInteractionPoint){0.0, -200.0},
        (MFSmallWindowInteractionPoint){340.0, 76.0}, physicalScreen, 42.0
    ) == MFSmallWindowMiniReleaseActionClose);
    assert(MFSmallWindowMiniReleaseActionForGesture(
        false, false, (MFSmallWindowInteractionPoint){4.0, -54.0},
        (MFSmallWindowInteractionPoint){0.0, -200.0},
        (MFSmallWindowInteractionPoint){340.0, 420.0}, physicalScreen, 42.0
    ) == MFSmallWindowMiniReleaseActionSettleRight);
    assert(MFSmallWindowMiniReleaseActionForGesture(
        false, false, (MFSmallWindowInteractionPoint){NAN, 0.0},
        (MFSmallWindowInteractionPoint){0.0, 0.0},
        (MFSmallWindowInteractionPoint){340.0, 130.0}, physicalScreen, 42.0
    ) == MFSmallWindowMiniReleaseActionSettleRight);

    MFSmallWindowMiniGestureIntent stickyMiniIntent =
        MFSmallWindowStickyMiniIntentForGesture(
            MFSmallWindowMiniGestureIntentNone,
            false,
            true,
            (MFSmallWindowInteractionPoint){4.0, -54.0},
            (MFSmallWindowInteractionPoint){340.0, 76.0},
            physicalScreen,
            42.0
        );
    assert(stickyMiniIntent == MFSmallWindowMiniGestureIntentClose);
    assert(MFSmallWindowStickyMiniIntentForGesture(
        stickyMiniIntent,
        false,
        true,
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
        false,
        (MFSmallWindowInteractionPoint){190.0, 3.0},
        (MFSmallWindowInteractionPoint){220.0, 130.0},
        physicalScreen,
        42.0
    ) == MFSmallWindowMiniGestureIntentDockRight);
    assert(MFSmallWindowStickyMiniIntentForGesture(
        MFSmallWindowMiniGestureIntentNone,
        true,
        false,
        (MFSmallWindowInteractionPoint){-34.0, 2.0},
        (MFSmallWindowInteractionPoint){18.0, 130.0},
        physicalScreen,
        42.0
    ) == MFSmallWindowMiniGestureIntentHideLeft);

    MFSmallWindowInteractionRect visualFrame = {97.0, 200.0, 199.0, 430.0};
    MFSmallWindowInteractionRect contentFrame = {97.0, 200.0, 199.0, 406.0};
    MFSmallWindowInteractionRect screenBounds = {0.0, 0.0, 393.0, 852.0};
    MFSmallWindowInteractionRegions regions =
        MFSmallWindowInteractionRegionsForVisualFrames(
            visualFrame, contentFrame, screenBounds, 1.0
        );
    assertRect(regions.top, 97.0, 180.0, 199.0, 40.0);
    assertRect(regions.bottom, 151.0, 586.0, 91.0, 52.0);
    assertRect(regions.bottomLeftResize, 87.0, 552.0, 64.0, 64.0);
    assertRect(regions.bottomRightResize, 242.0, 552.0, 64.0, 64.0);
    assertRect(regions.bottomLeftResizeVertical,
               87.0, 552.0, 20.0, 64.0);
    assertRect(regions.bottomLeftResizeHorizontal,
               87.0, 596.0, 64.0, 20.0);
    assertRect(regions.bottomRightResizeVertical,
               286.0, 552.0, 20.0, 64.0);
    assertRect(regions.bottomRightResizeHorizontal,
               242.0, 596.0, 64.0, 20.0);

    // 122 device evidence sampled {2,426} as an "outside" point for the
    // accepted 380x215 landscape card. That point is intentionally owned by
    // the clipped left resize vertical arm and must be excluded before
    // pass-through is evaluated.
    MFSmallWindowInteractionRect landscapeCard =
        {6.5, 272.5, 380.0, 215.0};
    MFSmallWindowInteractionRect landscapeContent =
        {6.5, 272.5, 380.0, 191.0};
    regions = MFSmallWindowInteractionRegionsForVisualFrames(
        landscapeCard, landscapeContent, screenBounds, 1.0
    );
    assertRect(regions.bottomLeftResizeVertical,
               0.0, 409.5, 16.5, 64.0);
    assert(pointInsideRect(
        (MFSmallWindowInteractionPoint){2.0, 426.0},
        regions.bottomLeftResizeVertical));
    assert(!pointInsideRect(
        (MFSmallWindowInteractionPoint){2.0, 2.0},
        regions.bottomLeftResizeVertical));

    regions = MFSmallWindowInteractionRegionsForVisualFrames(
        visualFrame, contentFrame, screenBounds, 0.70
    );
    assertRect(regions.top, 97.0, 186.0, 199.0, 28.0);
    assertRect(regions.bottom, 134.8, 599.2, 123.4, 36.4);
    assertRect(regions.bottomLeftResize,
               90.0, 568.2, 44.8, 44.8);
    assertRect(regions.bottomLeftResizeVertical,
               90.0, 568.2, 14.0, 44.8);
    assertRect(regions.bottomLeftResizeHorizontal,
               90.0, 599.0, 44.8, 14.0);

    MFSmallWindowInteractionRect edgeVisualFrame = {2.0, 4.0, 199.0, 430.0};
    regions = MFSmallWindowInteractionRegionsForVisualFrame(
        edgeVisualFrame, screenBounds, 1.0
    );
    assertRect(regions.top, 2.0, 0.0, 199.0, 24.0);
    assertRect(regions.bottom, 56.0, 390.0, 91.0, 52.0);
    assertRect(regions.bottomLeftResize, 0.0, 380.0, 56.0, 64.0);
    assertRect(regions.bottomRightResize, 147.0, 380.0, 64.0, 64.0);
    assertRect(regions.bottomLeftResizeVertical,
               0.0, 380.0, 12.0, 64.0);
    assertRect(regions.bottomLeftResizeHorizontal,
               0.0, 424.0, 56.0, 20.0);

    MFSmallWindowInteractionRect invalidFrame = {0.0, 0.0, 0.0, 10.0};
    regions = MFSmallWindowInteractionRegionsForVisualFrame(
        invalidFrame, screenBounds, 1.0
    );
    assertNear(regions.top.width, 0.0);

    MFSmallWindowInteractionRect reportedKeyboardFrame =
        {0.0, 611.0, 393.0, 241.0};
    assert(!MFKeyboardCarrierFrameIsPresentationReady(
        screenBounds,
        (MFSmallWindowInteractionRect){0.0, 814.6666667, 393.0,
                                        37.3333333}
    ));
    assert(MFKeyboardCarrierFrameIsPresentationReady(
        screenBounds,
        (MFSmallWindowInteractionRect){0.0, 573.6666667, 393.0,
                                        278.3333333}
    ));
    assert(!MFKeyboardCarrierFrameIsPresentationReady(
        screenBounds,
        (MFSmallWindowInteractionRect){0.0, 420.0, 393.0, 278.0}
    ));
    MFSmallWindowInteractionRect keyboardTarget =
        MFKeyboardCarrierDefaultVisualFrame(
            screenBounds, reportedKeyboardFrame
        );
    assertRect(keyboardTarget, 17.0, 585.7463953, 359.0,
               254.2536047);
    MFSmallWindowInteractionRect baselineKeyboardTarget = keyboardTarget;
    MFSmallWindowInteractionRect restoredFunctionRowFrame =
        (MFSmallWindowInteractionRect){0.0, 536.0, 393.0, 316.0};
    keyboardTarget = MFKeyboardCarrierDefaultVisualFrame(
        screenBounds, restoredFunctionRowFrame
    );
    assertRect(keyboardTarget, 17.0, 551.3384224, 359.0,
               288.6615776);
    MFSmallWindowInteractionRect nativeKeyboardFrame =
        MFKeyboardCarrierNativeKeyboardFrame(
            screenBounds,
            (MFSmallWindowInteractionRect){0.0, 573.6666667, 393.0,
                                            278.3333333},
            (MFSmallWindowInteractionRect){0.0, 0.0, 393.0, 852.0}
        );
    assertRect(nativeKeyboardFrame, 0.0, 573.6666667, 393.0,
               278.3333333);
    assertNear(baselineKeyboardTarget.height,
               nativeKeyboardFrame.height * keyboardTarget.width /
                   nativeKeyboardFrame.width);
    assertNear(keyboardTarget.height,
               restoredFunctionRowFrame.height * keyboardTarget.width /
                   restoredFunctionRowFrame.width);
    nativeKeyboardFrame = MFKeyboardCarrierNativeKeyboardFrame(
        (MFSmallWindowInteractionRect){0.0, 0.0, 786.0, 1704.0},
        (MFSmallWindowInteractionRect){0.0, 1147.3333334, 786.0,
                                       556.6666666},
        (MFSmallWindowInteractionRect){0.0, 0.0, 393.0, 852.0}
    );
    assertRect(nativeKeyboardFrame, 0.0, 573.6666667, 393.0,
               278.3333333);
    reportedKeyboardFrame =
        (MFSmallWindowInteractionRect){0.0, 652.0, 393.0, 200.0};
    keyboardTarget = MFKeyboardCarrierDefaultVisualFrame(
        screenBounds, reportedKeyboardFrame
    );
    assertRect(keyboardTarget, 17.0, 585.7463953, 359.0,
               254.2536047);
    MFSmallWindowInteractionRect normalizedSourceFrame =
        MFKeyboardCarrierNormalizedSourceFrame(
            screenBounds, reportedKeyboardFrame
        );
    assertRect(normalizedSourceFrame, 0.0, 573.6666667, 393.0,
               278.3333333);
    normalizedSourceFrame = MFKeyboardCarrierNormalizedSourceFrame(
        screenBounds,
        (MFSmallWindowInteractionRect){0.0, 552.0, 393.0, 300.0}
    );
    assertRect(normalizedSourceFrame, 0.0, 552.0, 393.0, 300.0);
    normalizedSourceFrame = MFKeyboardCarrierNormalizedSourceFrame(
        screenBounds,
        restoredFunctionRowFrame
    );
    assertRect(normalizedSourceFrame, 0.0, 536.0, 393.0, 316.0);
    keyboardTarget = MFKeyboardCarrierVisualFrameForReference(
        (MFSmallWindowInteractionRect){0.0, 0.0, 393.0, 852.0},
        (MFSmallWindowInteractionRect){0.0, 0.0, 393.0, 852.0},
        normalizedSourceFrame
    );
    assertRect(keyboardTarget, 17.0, 551.3384224, 359.0,
               288.6615776);
    normalizedSourceFrame = MFKeyboardCarrierNormalizedSourceFrame(
        screenBounds,
        (MFSmallWindowInteractionRect){0.0, 531.6666667, 393.0,
                                        320.3333333}
    );
    assertRect(normalizedSourceFrame, 0.0, 531.6666667, 393.0,
               320.3333333);
    normalizedSourceFrame = MFKeyboardCarrierNormalizedSourceFrame(
        (MFSmallWindowInteractionRect){0.0, 0.0, 786.0, 1704.0},
        (MFSmallWindowInteractionRect){0.0, 1304.0, 786.0, 400.0}
    );
    assertRect(normalizedSourceFrame, 0.0, 1147.3333334, 786.0,
               556.6666666);
    keyboardTarget = MFKeyboardCarrierDefaultVisualFrame(
        screenBounds,
        (MFSmallWindowInteractionRect){0.0, 0.0, 0.0, 0.0}
    );
    assertNear(keyboardTarget.width, 0.0);

    // More is a fixed corner pivot. Up to five Apps follow one physical-corner
    // Flyme arc anchored to equal side/bottom margins. Persisted App order is
    // visual top-to-bottom and the opposite corner is an exact mirror.
    MFSmallWindowInteractionRect safeBounds = {0.0, 0.0, 393.0, 818.0};
    const double launcherItemExtent = 40.0;
    const double launcherHitExpansion = 12.0;
    MFSmallWindowLauncherItemLayout referenceMore =
        MFSmallWindowLauncherItemLayoutForIndex(
            screenBounds, safeBounds, true, 0, 1,
            launcherItemExtent, launcherHitExpansion
        );
    assertRect(referenceMore.visualFrame,
               12.5, 796.5, 40.0, 40.0);
    assertFrameInset(referenceMore.visualFrame, screenBounds, 0.0);
    assertFrameInset(referenceMore.hitFrame, screenBounds, 0.0);
    assertExpandedHitFrame(referenceMore, screenBounds,
                           launcherHitExpansion);
    // The fan is allowed to overlap the Dock/safe-area region; only the
    // physical display clips visuals and expanded magnetic hit targets.
    assert(referenceMore.visualFrame.y + referenceMore.visualFrame.height >
           safeBounds.y + safeBounds.height);

    MFSmallWindowInteractionRect fiveAppFrames[5] = {{0}};
    for (unsigned long appCount = 0; appCount <= 5; appCount += 1) {
        unsigned long itemCount = appCount + 1;
        MFSmallWindowLauncherItemLayout leftMore =
            MFSmallWindowLauncherItemLayoutForIndex(
                screenBounds, safeBounds, true, 0, itemCount,
                launcherItemExtent, launcherHitExpansion
            );
        MFSmallWindowLauncherItemLayout rightMore =
            MFSmallWindowLauncherItemLayoutForIndex(
                screenBounds, safeBounds, false, 0, itemCount,
                launcherItemExtent, launcherHitExpansion
            );
        assertRect(leftMore.visualFrame,
                   referenceMore.visualFrame.x,
                   referenceMore.visualFrame.y,
                   referenceMore.visualFrame.width,
                   referenceMore.visualFrame.height);
        assertNear(rightMore.visualFrame.x,
                   screenBounds.width - leftMore.visualFrame.x -
                       leftMore.visualFrame.width);
        assertNear(rightMore.visualFrame.y, leftMore.visualFrame.y);
        assertExpandedHitFrame(leftMore, screenBounds,
                               launcherHitExpansion);
        assertExpandedHitFrame(rightMore, screenBounds,
                               launcherHitExpansion);
        assertNear(rightMore.hitFrame.x,
                   screenBounds.width - leftMore.hitFrame.x -
                       leftMore.hitFrame.width);
        assertNear(rightMore.hitFrame.y, leftMore.hitFrame.y);
        assertNear(rightMore.hitFrame.width, leftMore.hitFrame.width);
        assertNear(rightMore.hitFrame.height, leftMore.hitFrame.height);
        assert(centerX(leftMore.visualFrame) < screenBounds.width * 0.5);
        assert(centerX(rightMore.visualFrame) > screenBounds.width * 0.5);
        double previousAppCenterY = -INFINITY;
        for (unsigned long appOrdinal = 0;
             appOrdinal < appCount;
             appOrdinal += 1) {
            unsigned long itemIndex = appOrdinal + 1;
            MFSmallWindowLauncherItemLayout left =
                MFSmallWindowLauncherItemLayoutForIndex(
                    screenBounds, safeBounds, true, itemIndex, itemCount,
                    launcherItemExtent, launcherHitExpansion
                );
            MFSmallWindowLauncherItemLayout right =
                MFSmallWindowLauncherItemLayoutForIndex(
                    screenBounds, safeBounds, false, itemIndex, itemCount,
                    launcherItemExtent, launcherHitExpansion
                );
            assertNear(left.visualFrame.width, launcherItemExtent);
            assertNear(left.visualFrame.height, launcherItemExtent);
            assertFrameInset(left.visualFrame, screenBounds, 0.0);
            assertFrameInset(right.visualFrame, screenBounds, 0.0);
            assertFrameInset(left.hitFrame, screenBounds, 0.0);
            assertFrameInset(right.hitFrame, screenBounds, 0.0);
            assertExpandedHitFrame(left, screenBounds,
                                   launcherHitExpansion);
            assertExpandedHitFrame(right, screenBounds,
                                   launcherHitExpansion);
            assertNear(right.visualFrame.x,
                       screenBounds.width - left.visualFrame.x -
                           left.visualFrame.width);
            assertNear(right.visualFrame.y, left.visualFrame.y);
            assertNear(right.hitFrame.x,
                       screenBounds.width - left.hitFrame.x -
                           left.hitFrame.width);
            assertNear(right.hitFrame.y, left.hitFrame.y);
            assertNear(right.hitFrame.width, left.hitFrame.width);
            assertNear(right.hitFrame.height, left.hitFrame.height);
            assert(centerY(left.visualFrame) > previousAppCenterY);
            previousAppCenterY = centerY(left.visualFrame);
            if (appCount == 5) {
                fiveAppFrames[appOrdinal] = left.visualFrame;
            }
        }
    }
    double appOneCenterInset = launcherItemExtent * 3.4 *
        sin(14.0 * M_PI / 180.0);
    assertNear(assertFramesShareCircle(fiveAppFrames, 5),
               hypot(launcherItemExtent * 4.5, appOneCenterInset));

    // Golden samples lock the measured one/three/five-App progression without
    // hard-coding five unrelated layouts. App 1 is always the upper endpoint.
    const double expectedOneAppCenter[2] = {
        32.901377802, 672.000000000
    };
    MFSmallWindowLauncherItemLayout oneApp =
        MFSmallWindowLauncherItemLayoutForIndex(
            screenBounds, safeBounds, true, 1, 2,
            launcherItemExtent, launcherHitExpansion
        );
    assertNear(centerX(oneApp.visualFrame), expectedOneAppCenter[0]);
    assertNear(centerY(oneApp.visualFrame), expectedOneAppCenter[1]);

    const double expectedThreeAppCenters[3][2] = {
        {32.901377802, 672.000000000},
        {129.387983718, 722.612016282},
        {180.000000000, 819.098622198}
    };
    for (unsigned long appOrdinal = 0; appOrdinal < 3; appOrdinal += 1) {
        MFSmallWindowLauncherItemLayout layout =
            MFSmallWindowLauncherItemLayoutForIndex(
                screenBounds, safeBounds, true, appOrdinal + 1, 4,
                launcherItemExtent, launcherHitExpansion
            );
        assertNear(centerX(layout.visualFrame),
                   expectedThreeAppCenters[appOrdinal][0]);
        assertNear(centerY(layout.visualFrame),
                   expectedThreeAppCenters[appOrdinal][1]);
    }

    const double expectedFiveAppCenters[5][2] = {
        {32.901377802, 672.000000000},
        {84.999136841, 689.957883877},
        {129.387983718, 722.612016282},
        {162.042116123, 767.000863159},
        {180.000000000, 819.098622198}
    };
    for (unsigned long appOrdinal = 0; appOrdinal < 5; appOrdinal += 1) {
        assertNear(centerX(fiveAppFrames[appOrdinal]),
                   expectedFiveAppCenters[appOrdinal][0]);
        assertNear(centerY(fiveAppFrames[appOrdinal]),
                   expectedFiveAppCenters[appOrdinal][1]);
    }
    double appOneSideVisualMargin = fiveAppFrames[0].x - screenBounds.x;
    double appFiveBottomVisualMargin =
        screenBounds.y + screenBounds.height -
        (fiveAppFrames[4].y + fiveAppFrames[4].height);
    assertNear(appFiveBottomVisualMargin, appOneSideVisualMargin);
    assert(appFiveBottomVisualMargin > 0.0);

    // Forty-point visuals may touch neither each other nor the physical edge.
    // Every current count dynamically spans the same symmetric endpoints.
    for (unsigned long appCount = 2; appCount <= 5; appCount += 1) {
        unsigned long itemCount = appCount + 1;
        MFSmallWindowLauncherItemLayout first =
            MFSmallWindowLauncherItemLayoutForIndex(
                screenBounds, safeBounds, true, 1, itemCount,
                launcherItemExtent, launcherHitExpansion
            );
        MFSmallWindowLauncherItemLayout last =
            MFSmallWindowLauncherItemLayoutForIndex(
                screenBounds, safeBounds, true, appCount, itemCount,
                launcherItemExtent, launcherHitExpansion
            );
        double firstSideMargin = first.visualFrame.x - screenBounds.x;
        double lastBottomMargin =
            screenBounds.y + screenBounds.height -
            (last.visualFrame.y + last.visualFrame.height);
        assertNear(lastBottomMargin, firstSideMargin);
        assert(firstSideMargin > 0.0);
        MFSmallWindowLauncherItemLayout previous = first;
        for (unsigned long appOrdinal = 1;
             appOrdinal < appCount;
             appOrdinal += 1) {
            MFSmallWindowLauncherItemLayout current =
                MFSmallWindowLauncherItemLayoutForIndex(
                    screenBounds, safeBounds, true, appOrdinal + 1,
                    itemCount, launcherItemExtent, launcherHitExpansion
                );
            double centerDistance = hypot(
                centerX(current.visualFrame) -
                    centerX(previous.visualFrame),
                centerY(current.visualFrame) -
                    centerY(previous.visualFrame)
            );
            assert(centerDistance >= launcherItemExtent - 0.0001);
            previous = current;
        }
    }

    MFSmallWindowInteractionRect compatibilityFrame =
        MFSmallWindowLauncherItemFrame(
            screenBounds, safeBounds, true, 2, 6, launcherItemExtent
        );
    MFSmallWindowLauncherItemLayout compatibilityLayout =
        MFSmallWindowLauncherItemLayoutForIndex(
            screenBounds, safeBounds, true, 2, 6,
            launcherItemExtent, 0.0
        );
    assertRect(compatibilityFrame,
               compatibilityLayout.visualFrame.x,
               compatibilityLayout.visualFrame.y,
               compatibilityLayout.visualFrame.width,
               compatibilityLayout.visualFrame.height);

    // Compact portraits apply one capacity-bound group translation, preserving
    // the same More frame across counts while keeping all visuals on-screen.
    MFSmallWindowInteractionRect compactScreen = {0.0, 0.0, 320.0, 568.0};
    MFSmallWindowInteractionRect compactSafe = {8.0, 20.0, 304.0, 514.0};
    MFSmallWindowLauncherItemLayout compactReferenceMore =
        MFSmallWindowLauncherItemLayoutForIndex(
            compactScreen, compactSafe, true, 0, 1,
            launcherItemExtent, launcherHitExpansion
        );
    for (unsigned long appCount = 0; appCount <= 5; appCount += 1) {
        unsigned long itemCount = appCount + 1;
        MFSmallWindowLauncherItemLayout compactMore =
            MFSmallWindowLauncherItemLayoutForIndex(
                compactScreen, compactSafe, true, 0, itemCount,
                launcherItemExtent, launcherHitExpansion
            );
        assertRect(compactMore.visualFrame,
                   compactReferenceMore.visualFrame.x,
                   compactReferenceMore.visualFrame.y,
                   compactReferenceMore.visualFrame.width,
                   compactReferenceMore.visualFrame.height);
        double compactPreviousAppY = -INFINITY;
        for (unsigned long itemIndex = 0;
             itemIndex < itemCount;
             itemIndex += 1) {
            MFSmallWindowLauncherItemLayout layout =
                MFSmallWindowLauncherItemLayoutForIndex(
                    compactScreen, compactSafe, true, itemIndex, itemCount,
                    launcherItemExtent, launcherHitExpansion
                );
            MFSmallWindowLauncherItemLayout mirrored =
                MFSmallWindowLauncherItemLayoutForIndex(
                    compactScreen, compactSafe, false, itemIndex, itemCount,
                    launcherItemExtent, launcherHitExpansion
                );
            assertFrameInset(layout.visualFrame, compactScreen, 0.0);
            assertFrameInset(layout.hitFrame, compactScreen, 0.0);
            assertFrameInset(mirrored.visualFrame, compactScreen, 0.0);
            assertFrameInset(mirrored.hitFrame, compactScreen, 0.0);
            assertExpandedHitFrame(layout, compactScreen,
                                   launcherHitExpansion);
            assertExpandedHitFrame(mirrored, compactScreen,
                                   launcherHitExpansion);
            assertNear(mirrored.visualFrame.x,
                compactScreen.width - layout.visualFrame.x -
                    layout.visualFrame.width);
            assertNear(mirrored.visualFrame.y, layout.visualFrame.y);
            assertNear(mirrored.hitFrame.x,
                compactScreen.width - layout.hitFrame.x -
                    layout.hitFrame.width);
            assertNear(mirrored.hitFrame.y, layout.hitFrame.y);
            if (itemIndex > 0) {
                assert(centerY(layout.visualFrame) > compactPreviousAppY);
                compactPreviousAppY = centerY(layout.visualFrame);
            }
        }
    }

    MFSmallWindowInteractionRect invalidLauncherFrame =
        MFSmallWindowLauncherItemFrame(
            screenBounds, safeBounds, true, 5, 5, launcherItemExtent
        );
    assertRect(invalidLauncherFrame, 0.0, 0.0, 0.0, 0.0);
    MFSmallWindowLauncherItemLayout invalidLauncherLayout =
        MFSmallWindowLauncherItemLayoutForIndex(
            screenBounds, safeBounds, true, 0, 1,
            launcherItemExtent, -1.0
        );
    assertRect(invalidLauncherLayout.visualFrame,
               0.0, 0.0, 0.0, 0.0);
    MFSmallWindowLauncherItemLayout overCapacityLauncherLayout =
        MFSmallWindowLauncherItemLayoutForIndex(
            screenBounds, safeBounds, true, 0, 7,
            launcherItemExtent, launcherHitExpansion
        );
    assertRect(overCapacityLauncherLayout.visualFrame,
               0.0, 0.0, 0.0, 0.0);

    puts("MFSmallWindowInteractionGeometryTests passed");
    return 0;
}
