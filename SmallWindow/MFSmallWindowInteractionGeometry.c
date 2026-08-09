#include "MFSmallWindowInteractionGeometry.h"

#include <math.h>

bool MFSmallWindowPointIsInBottomCornerRadius(
    MFSmallWindowInteractionPoint point,
    double screenWidth,
    double screenHeight,
    bool leftSide,
    double radius,
    bool rectangular
) {
    if (!isfinite(point.x) || !isfinite(point.y) ||
        !isfinite(screenWidth) || !isfinite(screenHeight) ||
        !isfinite(radius) || screenWidth <= 0.0 || screenHeight <= 0.0 ||
        radius <= 0.0) {
        return false;
    }
    double horizontalDistance = leftSide
        ? point.x : screenWidth - point.x;
    double verticalDistance = screenHeight - point.y;
    if (horizontalDistance < 0.0 || verticalDistance < 0.0 ||
        horizontalDistance > radius || verticalDistance > radius) {
        return false;
    }
    return rectangular || hypot(horizontalDistance, verticalDistance) <= radius;
}

MFSmallWindowBottomAction MFSmallWindowBottomActionForRelease(
    double translationX,
    double translationY,
    double velocityY
) {
    if (!isfinite(translationX) || !isfinite(translationY) ||
        !isfinite(velocityY) || fabs(translationY) < 44.0 ||
        fabs(translationY) <= fabs(translationX) * 1.05) {
        return MFSmallWindowBottomActionNone;
    }
    if (translationY > 0.0 && velocityY > -30.0) {
        return MFSmallWindowBottomActionFullscreen;
    }
    if (translationY < 0.0 && velocityY < 30.0) {
        return MFSmallWindowBottomActionMini;
    }
    return MFSmallWindowBottomActionNone;
}

MFSmallWindowBottomAction MFSmallWindowStickyBottomIntentForTranslation(
    MFSmallWindowBottomAction currentIntent,
    double translationX,
    double translationY,
    double threshold
) {
    if (currentIntent == MFSmallWindowBottomActionFullscreen ||
        currentIntent == MFSmallWindowBottomActionMini) {
        return currentIntent;
    }
    if (!isfinite(translationX) || !isfinite(translationY) ||
        !isfinite(threshold) || threshold <= 0.0 ||
        fabs(translationY) < threshold ||
        fabs(translationY) <= fabs(translationX) * 1.05) {
        return MFSmallWindowBottomActionNone;
    }
    return translationY > 0.0
        ? MFSmallWindowBottomActionFullscreen
        : MFSmallWindowBottomActionMini;
}

bool MFSmallWindowStickyIntentAfterCrossing(
    bool currentIntent,
    double directedDistance,
    double threshold
) {
    if (currentIntent) {
        return true;
    }
    return isfinite(directedDistance) && isfinite(threshold) &&
        threshold > 0.0 && directedDistance >= threshold;
}

MFSmallWindowMiniGestureIntent MFSmallWindowStickyMiniIntentForGesture(
    MFSmallWindowMiniGestureIntent currentIntent,
    bool startedOnLeft,
    MFSmallWindowInteractionPoint translation,
    MFSmallWindowInteractionPoint currentCenter,
    MFSmallWindowInteractionRect screenBounds,
    double miniHalfWidth
) {
    if (currentIntent != MFSmallWindowMiniGestureIntentNone) {
        return currentIntent;
    }
    if (!isfinite(translation.x) || !isfinite(translation.y) ||
        !isfinite(currentCenter.x) || !isfinite(currentCenter.y) ||
        !isfinite(screenBounds.x) || !isfinite(screenBounds.y) ||
        !isfinite(screenBounds.width) || !isfinite(screenBounds.height) ||
        !isfinite(miniHalfWidth) || screenBounds.width <= 0.0 ||
        screenBounds.height <= 0.0 || miniHalfWidth <= 0.0) {
        return MFSmallWindowMiniGestureIntentNone;
    }

    double verticalDistance = -translation.y;
    if (verticalDistance >= 52.0 &&
        verticalDistance > fabs(translation.x) * 0.85) {
        return MFSmallWindowMiniGestureIntentClose;
    }

    double minimumX = screenBounds.x;
    double maximumX = screenBounds.x + screenBounds.width;
    double midpointX = screenBounds.x + screenBounds.width * 0.5;
    double outwardDistance = startedOnLeft ? -translation.x : translation.x;
    bool horizontalDominant = fabs(translation.x) >
        fabs(translation.y) * 0.75;
    bool crossedPhysicalEdge = startedOnLeft
        ? currentCenter.x <= minimumX
        : currentCenter.x >= maximumX;
    if (horizontalDominant &&
        (crossedPhysicalEdge || outwardDistance >= miniHalfWidth * 0.72)) {
        return startedOnLeft
            ? MFSmallWindowMiniGestureIntentHideLeft
            : MFSmallWindowMiniGestureIntentHideRight;
    }
    if (startedOnLeft && currentCenter.x >= midpointX) {
        return MFSmallWindowMiniGestureIntentDockRight;
    }
    if (!startedOnLeft && currentCenter.x <= midpointX) {
        return MFSmallWindowMiniGestureIntentDockLeft;
    }
    return MFSmallWindowMiniGestureIntentNone;
}

MFSmallWindowMiniReleaseAction MFSmallWindowMiniReleaseActionForIntent(
    MFSmallWindowMiniGestureIntent intent,
    bool startedOnLeft
) {
    switch (intent) {
        case MFSmallWindowMiniGestureIntentClose:
            return MFSmallWindowMiniReleaseActionClose;
        case MFSmallWindowMiniGestureIntentHideLeft:
            return MFSmallWindowMiniReleaseActionHideLeft;
        case MFSmallWindowMiniGestureIntentHideRight:
            return MFSmallWindowMiniReleaseActionHideRight;
        case MFSmallWindowMiniGestureIntentDockLeft:
            return MFSmallWindowMiniReleaseActionDockLeft;
        case MFSmallWindowMiniGestureIntentDockRight:
            return MFSmallWindowMiniReleaseActionDockRight;
        case MFSmallWindowMiniGestureIntentNone:
            return startedOnLeft
                ? MFSmallWindowMiniReleaseActionSettleLeft
                : MFSmallWindowMiniReleaseActionSettleRight;
    }
    return startedOnLeft
        ? MFSmallWindowMiniReleaseActionSettleLeft
        : MFSmallWindowMiniReleaseActionSettleRight;
}

double MFSmallWindowScaleForDiagonalResize(
    bool draggingLeftCorner,
    MFSmallWindowInteractionPoint translation,
    double shellWidth,
    double shellHeight,
    double startScale,
    double minimumScale,
    double maximumScale
) {
    if (!isfinite(translation.x) || !isfinite(translation.y) ||
        !isfinite(shellWidth) || !isfinite(shellHeight) ||
        !isfinite(startScale) || !isfinite(minimumScale) ||
        !isfinite(maximumScale) || shellWidth <= 0.0 || shellHeight <= 0.0 ||
        minimumScale <= 0.0 || maximumScale < minimumScale) {
        return startScale;
    }
    double signedX = draggingLeftCorner ? -translation.x : translation.x;
    double denominator = shellWidth * shellWidth + shellHeight * shellHeight;
    double deltaScale = (signedX * shellWidth +
                         translation.y * shellHeight) / denominator;
    return fmin(fmax(startScale + deltaScale, minimumScale), maximumScale);
}

MFSmallWindowMiniReleaseAction MFSmallWindowMiniReleaseActionForGesture(
    bool startedOnLeft,
    MFSmallWindowInteractionPoint translation,
    MFSmallWindowInteractionPoint velocity,
    MFSmallWindowInteractionPoint releasedCenter,
    MFSmallWindowInteractionRect screenBounds,
    double miniHalfWidth
) {
    MFSmallWindowMiniReleaseAction settleAction = startedOnLeft
        ? MFSmallWindowMiniReleaseActionSettleLeft
        : MFSmallWindowMiniReleaseActionSettleRight;
    if (!isfinite(translation.x) || !isfinite(translation.y) ||
        !isfinite(velocity.x) || !isfinite(velocity.y) ||
        !isfinite(releasedCenter.x) || !isfinite(releasedCenter.y) ||
        !isfinite(screenBounds.x) || !isfinite(screenBounds.y) ||
        !isfinite(screenBounds.width) || !isfinite(screenBounds.height) ||
        !isfinite(miniHalfWidth) || miniHalfWidth <= 0.0 ||
        screenBounds.width <= 0.0 || screenBounds.height <= 0.0) {
        return settleAction;
    }
    double minimumX = screenBounds.x;
    double maximumX = screenBounds.x + screenBounds.width;
    double midpointX = screenBounds.x + screenBounds.width * 0.5;
    double verticalDistance = -translation.y;
    double upwardVelocity = -velocity.y;
    if ((verticalDistance >= 52.0 || upwardVelocity >= 420.0) &&
        verticalDistance > fabs(translation.x) * 0.85) {
        return MFSmallWindowMiniReleaseActionClose;
    }
    double outwardDistance = startedOnLeft ? -translation.x : translation.x;
    double outwardVelocity = startedOnLeft ? -velocity.x : velocity.x;
    bool horizontalDominant = fabs(translation.x) > fabs(translation.y) * 0.75;
    bool crossedPhysicalEdge = startedOnLeft
        ? releasedCenter.x <= minimumX
        : releasedCenter.x >= maximumX;
    if (horizontalDominant &&
        (crossedPhysicalEdge || outwardDistance >= miniHalfWidth * 0.72 ||
         outwardVelocity >= 520.0)) {
        return startedOnLeft
            ? MFSmallWindowMiniReleaseActionHideLeft
            : MFSmallWindowMiniReleaseActionHideRight;
    }
    if (startedOnLeft && releasedCenter.x >= midpointX) {
        return MFSmallWindowMiniReleaseActionDockRight;
    }
    if (!startedOnLeft && releasedCenter.x <= midpointX) {
        return MFSmallWindowMiniReleaseActionDockLeft;
    }
    if (releasedCenter.x <= minimumX) {
        return MFSmallWindowMiniReleaseActionHideLeft;
    }
    if (releasedCenter.x >= maximumX) {
        return MFSmallWindowMiniReleaseActionHideRight;
    }
    return settleAction;
}

static MFSmallWindowInteractionRect MFInteractionRectIntersection(
    MFSmallWindowInteractionRect first,
    MFSmallWindowInteractionRect second
) {
    double minimumX = fmax(first.x, second.x);
    double minimumY = fmax(first.y, second.y);
    double maximumX = fmin(first.x + first.width,
                           second.x + second.width);
    double maximumY = fmin(first.y + first.height,
                           second.y + second.height);
    MFSmallWindowInteractionRect result = {
        minimumX,
        minimumY,
        fmax(0.0, maximumX - minimumX),
        fmax(0.0, maximumY - minimumY)
    };
    return result;
}

static double MFInteractionClamp(double value,
                                 double minimum,
                                 double maximum) {
    return fmin(fmax(value, minimum), maximum);
}

static bool MFInteractionRectIsFiniteAndPositive(
    MFSmallWindowInteractionRect rect
) {
    return isfinite(rect.x) && isfinite(rect.y) &&
        isfinite(rect.width) && isfinite(rect.height) &&
        rect.width > 0.0 && rect.height > 0.0;
}

MFFlymeLauncherItemLayout MFFlymeLauncherItemLayoutForIndex(
    MFSmallWindowInteractionRect screenBounds,
    MFSmallWindowInteractionRect safeBounds,
    bool leftSide,
    unsigned long itemIndex,
    unsigned long itemCount,
    double itemExtent,
    double hitExpansion
) {
    MFFlymeLauncherItemLayout empty = {0};
    if (!MFInteractionRectIsFiniteAndPositive(screenBounds) ||
        !MFInteractionRectIsFiniteAndPositive(safeBounds) ||
        !isfinite(itemExtent) || itemExtent <= 0.0 ||
        !isfinite(hitExpansion) || hitExpansion < 0.0 ||
        itemIndex >= itemCount || itemCount == 0) {
        return empty;
    }

    MFSmallWindowInteractionRect usableBounds =
        MFInteractionRectIntersection(screenBounds, safeBounds);
    if (usableBounds.width < itemExtent ||
        usableBounds.height < itemExtent) {
        usableBounds = screenBounds;
    }
    if (usableBounds.width < itemExtent ||
        usableBounds.height < itemExtent) {
        return empty;
    }

    const double halfExtent = itemExtent * 0.5;
    const double screenMinimumX = screenBounds.x;
    const double screenMaximumX = screenBounds.x + screenBounds.width;
    const double screenMaximumY = screenBounds.y + screenBounds.height;
    const double minimumCenterX = usableBounds.x + halfExtent;
    const double maximumCenterX = usableBounds.x + usableBounds.width -
        halfExtent;
    const double minimumCenterY = usableBounds.y + halfExtent;
    const double maximumCenterY = usableBounds.y + usableBounds.height -
        halfExtent;

    double centerX = leftSide
        ? screenMinimumX + 58.0 : screenMaximumX - 58.0;
    double centerY = maximumCenterY;
    if (itemIndex > 0) {
        const unsigned long appCount = itemCount - 1;
        const unsigned long appIndex = itemIndex - 1;

        // Flyme's corner launcher is a fan, not a diagonal stack. Keep all app
        // centers on one circular arc around the physical corner. More items
        // widen the arc while preserving roughly one icon-width of chord
        // spacing. The lower endpoint remains above the safe bottom boundary,
        // so neither visuals nor magnetic hit frames consume the Home-indicator
        // core.
        double startDegrees = appCount <= 1 ? 48.0 : 36.0;
        double endDegrees = appCount <= 1 ? 48.0 : 82.0;
        double stepDegrees = appCount > 1
            ? (endDegrees - startDegrees) / (double)(appCount - 1)
            : 0.0;
        double angleRadians = (startDegrees +
            stepDegrees * (double)appIndex) * M_PI / 180.0;
        double minimumChord = itemExtent + 4.0;
        double desiredRadius = 156.0;
        if (appCount > 1) {
            double halfStep = stepDegrees * 0.5 * M_PI / 180.0;
            double divisor = 2.0 * sin(halfStep);
            if (divisor > 0.0) {
                desiredRadius = fmax(desiredRadius,
                                     minimumChord / divisor);
            }
        }

        double startRadians = startDegrees * M_PI / 180.0;
        double endRadians = endDegrees * M_PI / 180.0;
        double inwardCapacity = leftSide
            ? maximumCenterX - screenMinimumX
            : screenMaximumX - minimumCenterX;
        double upwardCapacity = screenMaximumY - minimumCenterY;
        double maximumRadius = fmax(0.0, fmin(
            inwardCapacity / fmax(cos(startRadians), 0.0001),
            upwardCapacity / fmax(sin(endRadians), 0.0001)
        ));
        // Keep quick applications above the iOS Dock band. The More control is
        // intentionally the sole near-corner item; application icons begin one
        // icon plus a compact gutter above the safe-area bottom. This mirrors
        // Flyme's hierarchy without placing selectable apps over the Home
        // indicator/Dock content.
        double quickAppBottomReserve = itemExtent + 26.0;
        double maximumQuickAppCenterY = fmax(
            minimumCenterY,
            maximumCenterY - quickAppBottomReserve
        );
        double requiredBottomClearance =
            screenMaximumY - maximumQuickAppCenterY;
        double minimumSafeRadius = requiredBottomClearance /
            fmax(sin(startRadians), 0.0001);
        double radius = fmin(fmax(desiredRadius, minimumSafeRadius),
                             maximumRadius);
        double horizontalOffset = cos(angleRadians) * radius;
        double verticalOffset = sin(angleRadians) * radius;
        centerX = leftSide
            ? screenMinimumX + horizontalOffset
            : screenMaximumX - horizontalOffset;
        centerY = screenMaximumY - verticalOffset;
    }

    centerX = MFInteractionClamp(centerX, minimumCenterX, maximumCenterX);
    centerY = MFInteractionClamp(centerY, minimumCenterY, maximumCenterY);
    MFSmallWindowInteractionRect visualFrame = {
        centerX - halfExtent,
        centerY - halfExtent,
        itemExtent,
        itemExtent
    };
    MFSmallWindowInteractionRect expandedHitFrame = {
        visualFrame.x - hitExpansion,
        visualFrame.y - hitExpansion,
        visualFrame.width + hitExpansion * 2.0,
        visualFrame.height + hitExpansion * 2.0
    };
    MFFlymeLauncherItemLayout layout = {
        visualFrame,
        MFInteractionRectIntersection(expandedHitFrame, usableBounds)
    };
    return layout;
}

MFSmallWindowInteractionRect MFFlymeLauncherItemFrame(
    MFSmallWindowInteractionRect screenBounds,
    MFSmallWindowInteractionRect safeBounds,
    bool leftSide,
    unsigned long itemIndex,
    unsigned long itemCount,
    double itemExtent
) {
    return MFFlymeLauncherItemLayoutForIndex(
        screenBounds,
        safeBounds,
        leftSide,
        itemIndex,
        itemCount,
        itemExtent,
        0.0
    ).visualFrame;
}

MFSmallWindowInteractionRegions MFSmallWindowInteractionRegionsForVisualFrame(
    MFSmallWindowInteractionRect visualFrame,
    MFSmallWindowInteractionRect screenBounds,
    double edgeDepth,
    double horizontalInset,
    double outsideExpansion
) {
    MFSmallWindowInteractionRegions empty = {0};
    if (!isfinite(visualFrame.x) || !isfinite(visualFrame.y) ||
        !isfinite(visualFrame.width) || !isfinite(visualFrame.height) ||
        visualFrame.width <= 0.0 || visualFrame.height <= 0.0 ||
        !isfinite(screenBounds.x) || !isfinite(screenBounds.y) ||
        !isfinite(screenBounds.width) || !isfinite(screenBounds.height) ||
        screenBounds.width <= 0.0 || screenBounds.height <= 0.0 ||
        !isfinite(edgeDepth) || edgeDepth <= 0.0 ||
        !isfinite(horizontalInset) || horizontalInset < 0.0 ||
        !isfinite(outsideExpansion) || outsideExpansion < 0.0 ||
        outsideExpansion >= edgeDepth) {
        return empty;
    }

    double visualMaximumY = visualFrame.y + visualFrame.height;
    double edgeInsideDepth = edgeDepth - outsideExpansion;
    double bottomInset = fmin(horizontalInset, visualFrame.width * 0.5);
    MFSmallWindowInteractionRect top = {
        visualFrame.x,
        visualFrame.y - outsideExpansion,
        visualFrame.width,
        edgeDepth
    };
    MFSmallWindowInteractionRect bottom = {
        visualFrame.x + bottomInset,
        visualMaximumY - edgeInsideDepth,
        fmax(0.0, visualFrame.width - bottomInset * 2.0),
        edgeDepth
    };
    MFSmallWindowInteractionRect bottomLeftResize = {
        visualFrame.x - outsideExpansion,
        visualMaximumY - edgeInsideDepth,
        bottomInset + outsideExpansion,
        edgeDepth
    };
    MFSmallWindowInteractionRect bottomRightResize = {
        visualFrame.x + visualFrame.width - bottomInset,
        visualMaximumY - edgeInsideDepth,
        bottomInset + outsideExpansion,
        edgeDepth
    };
    MFSmallWindowInteractionRegions regions = {
        MFInteractionRectIntersection(top, screenBounds),
        MFInteractionRectIntersection(bottom, screenBounds),
        MFInteractionRectIntersection(bottomLeftResize, screenBounds),
        MFInteractionRectIntersection(bottomRightResize, screenBounds)
    };
    return regions;
}
