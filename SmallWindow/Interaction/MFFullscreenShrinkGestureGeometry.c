#include "MFFullscreenShrinkGestureGeometry.h"

#include <math.h>

static double MFFullscreenShrinkClamp(double value,
                                      double minimum,
                                      double maximum) {
    return fmin(fmax(value, minimum), maximum);
}

static bool MFFullscreenShrinkPointIsFinite(MFFullscreenShrinkPoint point) {
    return isfinite(point.x) && isfinite(point.y);
}

static bool MFFullscreenShrinkDisplayIsPortrait(
    MFFullscreenShrinkDisplay display
) {
    return isfinite(display.width) && isfinite(display.height) &&
        display.width > 0.0 && display.height > display.width;
}

bool MFFullscreenShrinkStartIsEligible(
    MFFullscreenShrinkPoint start,
    MFFullscreenShrinkDisplay display,
    double bottomBandHeight,
    double excludedCornerRadius
) {
    if (!MFFullscreenShrinkPointIsFinite(start) ||
        !MFFullscreenShrinkDisplayIsPortrait(display) ||
        !isfinite(bottomBandHeight) || bottomBandHeight <= 0.0 ||
        !isfinite(excludedCornerRadius) || excludedCornerRadius < 0.0) {
        return false;
    }
    double sideInset = MFFullscreenShrinkClamp(
        excludedCornerRadius + 8.0,
        0.0,
        display.width * 0.45
    );
    double minimumY = display.height - fmin(bottomBandHeight,
                                            display.height * 0.15);
    return start.y >= minimumY && start.y <= display.height &&
        start.x >= sideInset && start.x <= display.width - sideInset;
}

MFFullscreenShrinkIntent MFFullscreenShrinkIntentForMotion(
    MFFullscreenShrinkPoint start,
    MFFullscreenShrinkPoint current,
    MFFullscreenShrinkDisplay display
) {
    if (!MFFullscreenShrinkPointIsFinite(start) ||
        !MFFullscreenShrinkPointIsFinite(current) ||
        !MFFullscreenShrinkDisplayIsPortrait(display)) {
        return MFFullscreenShrinkIntentRejected;
    }

    double deltaX = current.x - start.x;
    double upwardDistance = start.y - current.y;
    double horizontalDistance = fabs(deltaX);
    if (upwardDistance < -16.0) {
        return MFFullscreenShrinkIntentRejected;
    }
    if (horizontalDistance >= 42.0 &&
        horizontalDistance > fmax(upwardDistance, 1.0) * 2.4) {
        return MFFullscreenShrinkIntentRejected;
    }

    double minimumUpwardDistance = MFFullscreenShrinkClamp(
        display.height * 0.20,
        128.0,
        176.0
    );
    if (upwardDistance < minimumUpwardDistance) {
        return MFFullscreenShrinkIntentPending;
    }

    // Do not take ownership while the finger is still in the lower Home
    // transition area. This is the main false-positive barrier for a slightly
    // diagonal ordinary Home swipe.
    if (current.y > display.height * 0.62) {
        return MFFullscreenShrinkIntentPending;
    }

    double minimumHorizontalDistance = MFFullscreenShrinkClamp(
        display.width * 0.16,
        56.0,
        72.0
    );
    bool leftTarget = current.x <= display.width * 0.36;
    bool rightTarget = current.x >= display.width * 0.64;
    bool leftDirection = deltaX <= -minimumHorizontalDistance;
    bool rightDirection = deltaX >= minimumHorizontalDistance;

    // Starting near one side of the Home-indicator band and travelling nearly
    // vertically can still clearly terminate in that side's top target. It is
    // accepted only in the outer 28% and after a longer upward path.
    bool longOuterLeft = current.x <= display.width * 0.28 &&
        upwardDistance >= minimumUpwardDistance * 1.15;
    bool longOuterRight = current.x >= display.width * 0.72 &&
        upwardDistance >= minimumUpwardDistance * 1.15;

    bool diagonalEnough = horizontalDistance >= upwardDistance * 0.30;
    if (leftTarget && ((leftDirection && diagonalEnough) || longOuterLeft)) {
        return MFFullscreenShrinkIntentCommitLeft;
    }
    if (rightTarget && ((rightDirection && diagonalEnough) || longOuterRight)) {
        return MFFullscreenShrinkIntentCommitRight;
    }
    return MFFullscreenShrinkIntentPending;
}
