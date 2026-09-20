#include "MFSmallWindowInteractionGeometry.h"

#include <math.h>

static bool MFInteractionRectHasPositiveFiniteSize(
    MFSmallWindowInteractionRect rect
) {
    return isfinite(rect.x) && isfinite(rect.y) &&
        isfinite(rect.width) && isfinite(rect.height) &&
        rect.width > 0.0 && rect.height > 0.0;
}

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
    bool startedAtTopAnchor,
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
    if (startedAtTopAnchor && verticalDistance >= 52.0 &&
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
    bool startedAtTopAnchor,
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
    if (startedAtTopAnchor &&
        (verticalDistance >= 52.0 || upwardVelocity >= 420.0) &&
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

static bool MFInteractionRectIsFiniteAndPositive(
    MFSmallWindowInteractionRect rect
) {
    return isfinite(rect.x) && isfinite(rect.y) &&
        isfinite(rect.width) && isfinite(rect.height) &&
        rect.width > 0.0 && rect.height > 0.0;
}

MFSmallWindowLauncherItemLayout MFSmallWindowLauncherItemLayoutForIndex(
    MFSmallWindowInteractionRect screenBounds,
    MFSmallWindowInteractionRect safeBounds,
    bool leftSide,
    unsigned long itemIndex,
    unsigned long itemCount,
    double itemExtent,
    double hitExpansion
) {
    MFSmallWindowLauncherItemLayout empty = {0};
    if (!MFInteractionRectIsFiniteAndPositive(screenBounds) ||
        !MFInteractionRectIsFiniteAndPositive(safeBounds) ||
        !isfinite(itemExtent) || itemExtent <= 0.0 ||
        !isfinite(hitExpansion) || hitExpansion < 0.0 ||
        itemIndex >= itemCount || itemCount == 0) {
        return empty;
    }

    const unsigned long maximumQuickAppCount = 5;
    const unsigned long maximumItemCount = maximumQuickAppCount + 1;
    if (itemCount > maximumItemCount ||
        screenBounds.width < itemExtent ||
        screenBounds.height < itemExtent) {
        return empty;
    }

    const double halfExtent = itemExtent * 0.5;
    const double minimumCenterX = screenBounds.x + halfExtent;
    const double maximumCenterX = screenBounds.x + screenBounds.width -
        halfExtent;
    const double minimumCenterY = screenBounds.y + halfExtent;
    const double maximumCenterY = screenBounds.y + screenBounds.height -
        halfExtent;
    if (minimumCenterX > maximumCenterX ||
        minimumCenterY > maximumCenterY) {
        return empty;
    }

    // The Flyme reference exposes the App arc itself, so use that curve rather
    // than fitting a circle through three nearly-collinear icon centers.
    // Keep the physical bottom corner as the circle center. App 1 preserves
    // its measured side inset while the requested lower endpoint is 4.5 icon
    // extents inward with the same physical bottom margin. Those two inset
    // components derive one radius; the current Added count then dynamically
    // divides the short arc. More remains a separate corner pivot and may
    // overlap the Dock region; z-order keeps it visible above the Dock.
    const double measuredArcRadius = itemExtent * 3.4;
    const double measuredStartDeviation = 14.0 * M_PI / 180.0;
    const double appOneSideCenterInset =
        measuredArcRadius * sin(measuredStartDeviation);
    const double lowerAppCenterHorizontalInset = itemExtent * 4.5;
    const double appArcRadius = hypot(
        lowerAppCenterHorizontalInset,
        appOneSideCenterInset
    );
    const double appArcStartAngle = -M_PI * 0.5 - asin(
        appOneSideCenterInset / appArcRadius
    );
    const double appArcEndAngle = -M_PI + asin(
        appOneSideCenterInset / appArcRadius
    );
    const double moreHorizontalInset = itemExtent * 0.8125;
    const double moreBottomInset = itemExtent * 0.8875;
    const unsigned long quickAppCount = itemCount - 1;

    double referenceLeftCenterX = screenBounds.x + moreHorizontalInset;
    double centerY = screenBounds.y + screenBounds.height - moreBottomInset;
    if (itemIndex > 0) {
        unsigned long appOrdinal = itemIndex - 1;
        double progress = quickAppCount > 1
            ? (double)appOrdinal / (double)(quickAppCount - 1)
            : 0.0;
        double angle = appArcStartAngle +
            (appArcEndAngle - appArcStartAngle) * progress;
        referenceLeftCenterX = screenBounds.x -
            appArcRadius * cos(angle);
        centerY = screenBounds.y + screenBounds.height +
            appArcRadius * sin(angle);
    }

    if (referenceLeftCenterX < minimumCenterX ||
        referenceLeftCenterX > maximumCenterX ||
        centerY < minimumCenterY || centerY > maximumCenterY) {
        return empty;
    }

    // The left-bottom layout follows the measured reference; right-bottom is
    // its exact horizontal mirror, including More and every ordered App slot.
    double centerX = leftSide
        ? referenceLeftCenterX
        : screenBounds.x + screenBounds.width -
            (referenceLeftCenterX - screenBounds.x);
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
    MFSmallWindowLauncherItemLayout layout = {
        visualFrame,
        MFInteractionRectIntersection(expandedHitFrame, screenBounds)
    };
    return layout;
}

MFSmallWindowInteractionRect MFSmallWindowLauncherItemFrame(
    MFSmallWindowInteractionRect screenBounds,
    MFSmallWindowInteractionRect safeBounds,
    bool leftSide,
    unsigned long itemIndex,
    unsigned long itemCount,
    double itemExtent
) {
    return MFSmallWindowLauncherItemLayoutForIndex(
        screenBounds,
        safeBounds,
        leftSide,
        itemIndex,
        itemCount,
        itemExtent,
        0.0
    ).visualFrame;
}

MFSmallWindowInteractionRegions MFSmallWindowInteractionRegionsForVisualFrames(
    MFSmallWindowInteractionRect visualFrame,
    MFSmallWindowInteractionRect cornerFrame,
    MFSmallWindowInteractionRect screenBounds,
    double presentationScale
) {
    MFSmallWindowInteractionRegions empty = {0};
    if (!isfinite(visualFrame.x) || !isfinite(visualFrame.y) ||
        !isfinite(visualFrame.width) || !isfinite(visualFrame.height) ||
        visualFrame.width <= 0.0 || visualFrame.height <= 0.0 ||
        !isfinite(cornerFrame.x) || !isfinite(cornerFrame.y) ||
        !isfinite(cornerFrame.width) || !isfinite(cornerFrame.height) ||
        cornerFrame.width <= 0.0 || cornerFrame.height <= 0.0 ||
        !isfinite(screenBounds.x) || !isfinite(screenBounds.y) ||
        !isfinite(screenBounds.width) || !isfinite(screenBounds.height) ||
        screenBounds.width <= 0.0 || screenBounds.height <= 0.0 ||
        !isfinite(presentationScale) || presentationScale <= 0.0) {
        return empty;
    }

    double topDepth = MF_SMALL_WINDOW_TOP_MOVE_DEPTH * presentationScale;
    double topOutsideDepth =
        MF_SMALL_WINDOW_TOP_MOVE_OUTSIDE_DEPTH * presentationScale;
    double bottomDepth =
        MF_SMALL_WINDOW_BOTTOM_ACTION_DEPTH * presentationScale;
    double bottomOutsideDepth =
        MF_SMALL_WINDOW_BOTTOM_ACTION_OUTSIDE_DEPTH * presentationScale;
    double cornerExtent =
        MF_SMALL_WINDOW_CORNER_RESIZE_EXTENT * presentationScale;
    double cornerArmThickness =
        MF_SMALL_WINDOW_CORNER_RESIZE_ARM_THICKNESS * presentationScale;
    double cornerHalfThickness = cornerArmThickness * 0.5;
    double visualMaximumY = visualFrame.y + visualFrame.height;
    double cornerMaximumY = cornerFrame.y + cornerFrame.height;
    double bottomInsideDepth = bottomDepth - bottomOutsideDepth;
    double cornerInsideExtent = cornerExtent - cornerHalfThickness;
    MFSmallWindowInteractionRect top = {
        visualFrame.x,
        visualFrame.y - topOutsideDepth,
        visualFrame.width,
        topDepth
    };
    double cornerCenterInset = fmin(cornerInsideExtent,
                                    visualFrame.width * 0.5);
    MFSmallWindowInteractionRect bottom = {
        visualFrame.x + cornerCenterInset,
        visualMaximumY - bottomInsideDepth,
        fmax(0.0, visualFrame.width - cornerCenterInset * 2.0),
        bottomDepth
    };
    MFSmallWindowInteractionRect bottomLeftResizeVertical = {
        cornerFrame.x - cornerHalfThickness,
        cornerMaximumY - cornerInsideExtent,
        cornerArmThickness,
        cornerExtent
    };
    MFSmallWindowInteractionRect bottomLeftResizeHorizontal = {
        cornerFrame.x - cornerHalfThickness,
        cornerMaximumY - cornerHalfThickness,
        cornerExtent,
        cornerArmThickness
    };
    MFSmallWindowInteractionRect bottomRightResizeVertical = {
        cornerFrame.x + cornerFrame.width - cornerHalfThickness,
        cornerMaximumY - cornerInsideExtent,
        cornerArmThickness,
        cornerExtent
    };
    MFSmallWindowInteractionRect bottomRightResizeHorizontal = {
        cornerFrame.x + cornerFrame.width - cornerInsideExtent,
        cornerMaximumY - cornerHalfThickness,
        cornerExtent,
        cornerArmThickness
    };
    MFSmallWindowInteractionRect bottomLeftResize = {
        cornerFrame.x - cornerHalfThickness,
        cornerMaximumY - cornerInsideExtent,
        cornerExtent,
        cornerExtent
    };
    MFSmallWindowInteractionRect bottomRightResize = {
        cornerFrame.x + cornerFrame.width - cornerInsideExtent,
        cornerMaximumY - cornerInsideExtent,
        cornerExtent,
        cornerExtent
    };
    MFSmallWindowInteractionRegions regions = {
        MFInteractionRectIntersection(top, screenBounds),
        MFInteractionRectIntersection(bottom, screenBounds),
        MFInteractionRectIntersection(bottomLeftResize, screenBounds),
        MFInteractionRectIntersection(bottomRightResize, screenBounds),
        MFInteractionRectIntersection(bottomLeftResizeVertical, screenBounds),
        MFInteractionRectIntersection(bottomLeftResizeHorizontal, screenBounds),
        MFInteractionRectIntersection(bottomRightResizeVertical, screenBounds),
        MFInteractionRectIntersection(bottomRightResizeHorizontal, screenBounds)
    };
    return regions;
}

MFSmallWindowInteractionRegions MFSmallWindowInteractionRegionsForVisualFrame(
    MFSmallWindowInteractionRect visualFrame,
    MFSmallWindowInteractionRect screenBounds,
    double presentationScale
) {
    return MFSmallWindowInteractionRegionsForVisualFrames(
        visualFrame,
        visualFrame,
        screenBounds,
        presentationScale
    );
}

MFSmallWindowInteractionRect MFKeyboardCarrierDefaultVisualFrame(
    MFSmallWindowInteractionRect screenBounds,
    MFSmallWindowInteractionRect reportedKeyboardFrame
) {
    MFSmallWindowInteractionRect empty = {0};
    if (!isfinite(screenBounds.x) || !isfinite(screenBounds.y) ||
        !isfinite(screenBounds.width) || !isfinite(screenBounds.height) ||
        screenBounds.width <= 0.0 || screenBounds.height <= 0.0 ||
        !isfinite(reportedKeyboardFrame.x) ||
        !isfinite(reportedKeyboardFrame.y) ||
        !isfinite(reportedKeyboardFrame.width) ||
        !isfinite(reportedKeyboardFrame.height) ||
        reportedKeyboardFrame.width <= 0.0 ||
        reportedKeyboardFrame.height <= 0.0) {
        return empty;
    }

    double horizontalInset = screenBounds.width *
        (MF_KEYBOARD_CARRIER_REFERENCE_HORIZONTAL_INSET /
         MF_KEYBOARD_CARRIER_REFERENCE_SCREEN_WIDTH);
    double bottomInset = screenBounds.height *
        (MF_KEYBOARD_CARRIER_REFERENCE_BOTTOM_INSET /
         MF_KEYBOARD_CARRIER_REFERENCE_SCREEN_HEIGHT);
    double width = fmax(0.0, screenBounds.width - horizontalInset * 2.0);
    // The viewport width and the native keyboard crop must use one uniform
    // scale. The old fixed 231pt height was shorter than the 278.333pt
    // native crop after the 359/393 width fit, so clipsToBounds cut off the
    // bottom input row and microphone. Derive the baseline from the native
    // crop aspect, then preserve a taller normalized frame when the bottom
    // function row is present.
    double referenceHeight = width *
        (MF_KEYBOARD_CARRIER_REFERENCE_NATIVE_HEIGHT /
         MF_KEYBOARD_CARRIER_REFERENCE_SCREEN_WIDTH);
    double reportedAspectHeight = reportedKeyboardFrame.height * width /
        reportedKeyboardFrame.width;
    double maximumHeight = fmax(referenceHeight,
                                isfinite(reportedAspectHeight)
                                    ? reportedAspectHeight
                                    : referenceHeight);
    double height = fmin(maximumHeight,
        fmax(0.0, screenBounds.height - bottomInset));
    MFSmallWindowInteractionRect target = {
        screenBounds.x + horizontalInset,
        screenBounds.y + screenBounds.height - bottomInset - height,
        width,
        height
    };
    return MFInteractionRectIntersection(target, screenBounds);
}

bool MFKeyboardCarrierFrameIsPresentationReady(
    MFSmallWindowInteractionRect screenBounds,
    MFSmallWindowInteractionRect reportedKeyboardFrame
) {
    if (!MFInteractionRectHasPositiveFiniteSize(screenBounds) ||
        !MFInteractionRectHasPositiveFiniteSize(reportedKeyboardFrame)) {
        return false;
    }
    MFSmallWindowInteractionRect visibleFrame =
        MFInteractionRectIntersection(reportedKeyboardFrame, screenBounds);
    if (!MFInteractionRectHasPositiveFiniteSize(visibleFrame)) {
        return false;
    }
    double minimumHeight = fmin(
        MF_KEYBOARD_CARRIER_MINIMUM_PRESENTATION_HEIGHT,
        screenBounds.height * 0.25
    );
    double minimumWidth = screenBounds.width *
        MF_KEYBOARD_CARRIER_MINIMUM_PRESENTATION_WIDTH_RATIO;
    double screenMaximumY = screenBounds.y + screenBounds.height;
    double frameMaximumY = visibleFrame.y + visibleFrame.height;
    double bottomGap = screenMaximumY - frameMaximumY;
    return visibleFrame.height >= minimumHeight &&
        visibleFrame.width >= minimumWidth &&
        bottomGap >= 0.0 &&
        bottomGap <= MF_KEYBOARD_CARRIER_MAXIMUM_BOTTOM_GAP;
}

MFSmallWindowInteractionRect MFKeyboardCarrierNormalizedSourceFrame(
    MFSmallWindowInteractionRect sourceWindowBounds,
    MFSmallWindowInteractionRect reportedSourceKeyboardFrame
) {
    MFSmallWindowInteractionRect empty = {0};
    if (!MFInteractionRectHasPositiveFiniteSize(sourceWindowBounds) ||
        !MFInteractionRectHasPositiveFiniteSize(
            reportedSourceKeyboardFrame)) {
        return empty;
    }
    MFSmallWindowInteractionRect visibleFrame = MFInteractionRectIntersection(
        reportedSourceKeyboardFrame, sourceWindowBounds
    );
    if (!MFInteractionRectHasPositiveFiniteSize(visibleFrame)) {
        return empty;
    }
    double referenceHeight = sourceWindowBounds.height *
        (MF_KEYBOARD_CARRIER_REFERENCE_NATIVE_HEIGHT /
         MF_KEYBOARD_CARRIER_REFERENCE_SCREEN_HEIGHT);
    // The reported intersection can represent two valid keyboard layouts:
    // a shorter frame when another tweak hides the bottom function row, and
    // a taller frame when that row (language/send/microphone) is present.
    // Use the native crop as the minimum so the hidden-row layout still gets
    // a complete carrier, but preserve a taller runtime frame instead of
    // cropping the restored function row back to the old baseline.
    double normalizedHeight = fmin(
        sourceWindowBounds.height,
        fmax(visibleFrame.height, referenceHeight)
    );
    double sourceMaximumY = sourceWindowBounds.y + sourceWindowBounds.height;
    return (MFSmallWindowInteractionRect){
        visibleFrame.x,
        sourceMaximumY - normalizedHeight,
        visibleFrame.width,
        normalizedHeight
    };
}

MFSmallWindowInteractionRect MFKeyboardCarrierNativeKeyboardFrame(
    MFSmallWindowInteractionRect sourceWindowBounds,
    MFSmallWindowInteractionRect sourceKeyboardFrame,
    MFSmallWindowInteractionRect hostBounds
) {
    MFSmallWindowInteractionRect empty = {0};
    if (!MFInteractionRectHasPositiveFiniteSize(sourceWindowBounds) ||
        !MFInteractionRectHasPositiveFiniteSize(sourceKeyboardFrame) ||
        !MFInteractionRectHasPositiveFiniteSize(hostBounds)) {
        return empty;
    }
    double scaleX = hostBounds.width / sourceWindowBounds.width;
    double scaleY = hostBounds.height / sourceWindowBounds.height;
    MFSmallWindowInteractionRect nativeFrame = {
        hostBounds.x +
            (sourceKeyboardFrame.x - sourceWindowBounds.x) * scaleX,
        hostBounds.y +
            (sourceKeyboardFrame.y - sourceWindowBounds.y) * scaleY,
        sourceKeyboardFrame.width * scaleX,
        sourceKeyboardFrame.height * scaleY
    };
    return MFInteractionRectIntersection(nativeFrame, hostBounds);
}

MFSmallWindowInteractionRect MFKeyboardCarrierVisualFrameForReference(
    MFSmallWindowInteractionRect display, MFSmallWindowInteractionRect reference,
    MFSmallWindowInteractionRect keyboard) {
    if (!MFInteractionRectHasPositiveFiniteSize(display) || !MFInteractionRectHasPositiveFiniteSize(reference) ||
        !MFInteractionRectHasPositiveFiniteSize(keyboard)) return (MFSmallWindowInteractionRect){0};
    if (display.width<display.height && reference.width<reference.height)
        return MFKeyboardCarrierDefaultVisualFrame(display,keyboard);
    double unit=fmin(display.width,display.height)/393.0;
    double width=reference.width*(359.0/393.0);
    double referenceHeight = width *
        (MF_KEYBOARD_CARRIER_REFERENCE_NATIVE_HEIGHT /
         MF_KEYBOARD_CARRIER_REFERENCE_SCREEN_WIDTH);
    double keyboardAspectHeight = keyboard.height * width / keyboard.width;
    double height = reference.width<reference.height
        ? fmax(referenceHeight,
               isfinite(keyboardAspectHeight)
                   ? keyboardAspectHeight
                   : referenceHeight)
        : keyboardAspectHeight;
    double fit=fmin(1.0,fmin((display.width-34.0*unit)/width,(display.height-24.0*unit)/height));
    width*=fit;height*=fit;
    return (MFSmallWindowInteractionRect){display.x+display.width-17.0*unit-width,
        display.y+display.height-12.0*unit-height,width,height};
}
