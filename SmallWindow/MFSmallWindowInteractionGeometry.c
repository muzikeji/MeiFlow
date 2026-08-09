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

static bool MFInteractionRectIsFiniteAndPositive(
    MFSmallWindowInteractionRect rect
) {
    return isfinite(rect.x) && isfinite(rect.y) &&
        isfinite(rect.width) && isfinite(rect.height) &&
        rect.width > 0.0 && rect.height > 0.0;
}

static double MFInteractionClamp(double value,
                                 double minimum,
                                 double maximum) {
    return fmin(fmax(value, minimum), maximum);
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
    const double physicalSafeMargin = 12.0;
    const double centerInset = halfExtent + hitExpansion +
        physicalSafeMargin;
    const double minimumCenterX = usableBounds.x + centerInset;
    const double maximumCenterX = usableBounds.x + usableBounds.width -
        centerInset;
    const double minimumCenterY = usableBounds.y + centerInset;
    const double maximumCenterY = usableBounds.y + usableBounds.height -
        centerInset;
    if (minimumCenterX > maximumCenterX ||
        minimumCenterY > maximumCenterY) {
        return empty;
    }

    // The Flyme 9 reference crop provides four unobscured quick-app centers.
    // Their fitted circle is 0.735 display-widths in radius, the centers are
    // 0.17 display-widths apart, and extrapolating one equal interval places
    // More at (0.30 W, 0.876 H) with a 25-degree starting angle. Preserve
    // those measured proportions instead of starting a near-vertical curve
    // at the iOS safe-area corner.
    const double referenceMoreXRatio = 0.30;
    const double referenceMoreYRatio = 0.876;
    const double referenceRadiusWidthRatio = 0.735;
    const double referenceChordWidthRatio = 0.17;
    const double referenceStartAngle = 25.0 * M_PI / 180.0;
    const double nearLeftMoreCenterX = MFInteractionClamp(
        screenBounds.x + screenBounds.width * referenceMoreXRatio,
        minimumCenterX,
        maximumCenterX
    );
    const double moreCenterY = MFInteractionClamp(
        screenBounds.y + screenBounds.height * referenceMoreYRatio,
        minimumCenterY,
        maximumCenterY
    );
    const double desiredRadius = fmax(
        itemExtent * 4.0,
        screenBounds.width * referenceRadiusWidthRatio
    );
    const double maximumRadius = fmax(
        desiredRadius,
        screenBounds.width * 1.25
    );
    const double desiredChord = fmax(
        itemExtent + 6.0,
        fmin(itemExtent + 28.0,
             screenBounds.width * referenceChordWidthRatio)
    );
    const double minimumChord = itemExtent;
    const unsigned long intervalCount = itemCount - 1;

    double selectedRadius = desiredRadius;
    double selectedAngleStep = 0.0;
    bool foundCurve = intervalCount == 0;
    if (!foundCurve) {
        // Prefer the measured radius and spacing. Higher item counts first
        // tighten the chord, then increase the radius only when a compact
        // display cannot contain non-overlapping 40pt visuals. Every accepted
        // item remains on one circle and before its 90-degree apex.
        unsigned int maximumRadiusSteps = (unsigned int)ceil(
            fmax(0.0, maximumRadius - desiredRadius)
        );
        unsigned int maximumChordSteps = (unsigned int)ceil(
            fmax(0.0, (desiredChord - minimumChord) / 0.5)
        );
        for (unsigned int radiusStep = 0;
             radiusStep <= maximumRadiusSteps && !foundCurve;
             radiusStep += 1) {
            double radius = fmin(
                maximumRadius,
                desiredRadius + (double)radiusStep
            );
            for (unsigned int chordStep = 0;
                 chordStep <= maximumChordSteps;
                 chordStep += 1) {
                double chord = fmax(
                    minimumChord,
                    desiredChord - (double)chordStep * 0.5
                );
                if (chord > radius * 2.0) {
                    continue;
                }
                double angleStep = 2.0 * asin(chord / (radius * 2.0));
                double finalAngle = referenceStartAngle +
                    angleStep * (double)intervalCount;
                if (finalAngle > M_PI * 0.5 + 0.000001) {
                    continue;
                }
                double circleCenterX = nearLeftMoreCenterX +
                    radius * cos(referenceStartAngle);
                double circleCenterY = moreCenterY +
                    radius * sin(referenceStartAngle);
                bool allItemsFit = true;
                for (unsigned long candidateIndex = 0;
                     candidateIndex < itemCount;
                     candidateIndex += 1) {
                    double candidateAngle = referenceStartAngle +
                        angleStep * (double)candidateIndex;
                    double candidateX = circleCenterX -
                        radius * cos(candidateAngle);
                    double candidateY = circleCenterY -
                        radius * sin(candidateAngle);
                    if (candidateX < minimumCenterX - 0.000001 ||
                        candidateX > maximumCenterX + 0.000001 ||
                        candidateY < minimumCenterY - 0.000001 ||
                        candidateY > maximumCenterY + 0.000001) {
                        allItemsFit = false;
                        break;
                    }
                }
                if (allItemsFit) {
                    selectedRadius = radius;
                    selectedAngleStep = angleStep;
                    foundCurve = true;
                    break;
                }
            }
        }
    }
    if (!foundCurve) {
        return empty;
    }

    double circleCenterX = nearLeftMoreCenterX +
        selectedRadius * cos(referenceStartAngle);
    double circleCenterY = moreCenterY +
        selectedRadius * sin(referenceStartAngle);
    double angle = referenceStartAngle +
        selectedAngleStep * (double)itemIndex;
    double nearLeftCenterX = circleCenterX -
        selectedRadius * cos(angle);
    // Flyme expands across the display rather than away from the triggering
    // corner: a right-bottom gesture starts with More near the left and bends
    // toward the upper-right; a left-bottom gesture is its exact mirror.
    double centerX = leftSide
        ? usableBounds.x + usableBounds.width -
            (nearLeftCenterX - usableBounds.x)
        : nearLeftCenterX;
    double centerY = circleCenterY - selectedRadius * sin(angle);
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
