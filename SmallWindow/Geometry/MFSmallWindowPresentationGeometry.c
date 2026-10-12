#include "MFSmallWindowPresentationGeometry.h"

#include "MFSmallWindowInteractionGeometry.h"
#include "MFSmallWindowPresentationMetrics.h"
#include "MFSmallWindowAccessoryLayout.h"

#include <math.h>

static double MFPresentationClamp(double value,
                                  double minimum,
                                  double maximum) {
    return fmin(fmax(value, minimum), maximum);
}

static bool MFPresentationRectValid(MFSmallWindowGeometryRect rect) {
    return isfinite(rect.x) && isfinite(rect.y) &&
        isfinite(rect.width) && isfinite(rect.height) &&
        rect.width > 0.0 && rect.height > 0.0;
}

static bool MFPresentationSizeValid(MFSmallWindowGeometrySize size) {
    return isfinite(size.width) && isfinite(size.height) &&
        size.width > 0.0 && size.height > 0.0 &&
        fabs(size.width - size.height) >= 0.5;
}

MFSmallWindowLandscapeRestoredPlacement MFSmallWindowResolveLandscapeRestoredPlacement(
    MFSmallWindowPresentationGeometry geometry,
    double savedCenterXRatio,
    double roleScale,
    double horizontalGapRevision
) {
    MFSmallWindowLandscapeRestoredPlacement result = {0};
    if (!geometry.valid || !geometry.displayLandscape ||
        !MFPresentationRectValid(geometry.displayBounds) ||
        !isfinite(roleScale) || roleScale <= 0 ||
        !isfinite(geometry.shellSize.width) || geometry.shellSize.width <= 0) return result;
    MFSmallWindowGeometryRect display = geometry.displayBounds;
    bool saved = isfinite(savedCenterXRatio) && savedCenterXRatio >= 0 && savedCenterXRatio <= 1;
    result.valid = true;
    double halfWidth = geometry.shellSize.width * roleScale * .5;
    // A new/default placement anchors the visible left edge. Reusing the
    // unscaled center would silently enlarge the requested gap at a saved scale.
    result.centerX = saved ? display.x + display.width * savedCenterXRatio :
        geometry.shellVisualFrame.x + halfWidth;
    double avatarRight = geometry.quickDockRailFrame.x +
        (geometry.quickDockRailFrame.width + geometry.landscapeDockAvatarDiameter) * .5;
    result.previousVisibleGap = result.centerX - halfWidth - avatarRight;
    result.visibleGap = result.previousVisibleGap;
    if (!saved || (isfinite(horizontalGapRevision) && horizontalGapRevision >= 348)) return result;

    double uniform = fmin(display.width / 852.0, display.height / 393.0);
    double legacyCenter = display.x + 122.0 * display.width / 852.0 + geometry.availableSlotFrame.width * .5;
    // The 346 physical default can have sub-point rounding. Do not reset
    // arbitrary saved X values merely because the app upgraded.
    if (fabs(result.centerX - legacyCenter) > fmax(.75 * uniform, .5) ||
        result.previousVisibleGap <= 0) return result;
    double minLeft = geometry.quickDockRailFrame.x + geometry.quickDockRailFrame.width + 2.0 * uniform;
    double newLeft = fmin(result.centerX - halfWidth,
        fmax(avatarRight + result.previousVisibleGap * .5, minLeft));
    result.centerX = newLeft + halfWidth;
    result.visibleGap = newLeft - avatarRight;
    result.migratedLegacyDefault = result.visibleGap < result.previousVisibleGap;
    return result;
}

bool MFSmallWindowDisplayWorkspaceContractSatisfied(
    MFSmallWindowDisplayWorkspaceContractState state
) {
    if (!state.displayBasisStable || !state.geometryValid ||
        !state.presentationCanvasReady ||
        state.deferredReflowPending ||
        state.landscapeWorkspaceActive != state.displayLandscape) {
        return false;
    }
    bool expectedPortraitLandscapeCard = state.targetConstrained &&
        state.targetLandscape && !state.displayLandscape;
    return state.portraitLandscapeCardActive ==
        expectedPortraitLandscapeCard;
}

bool MFSmallWindowShouldReplayDeferredDisplayWorkspaceReflow(
    bool transitionWasActive,
    bool transitionIsActive,
    bool deferredReflowPending
) {
    return transitionWasActive && !transitionIsActive &&
        deferredReflowPending;
}

bool MFSmallWindowShouldAwaitStableDisplayBasisBeforeBootstrapCommit(
    bool bootstrapHandoffActive,
    bool displayBasisStable
) {
    return bootstrapHandoffActive && !displayBasisStable;
}

bool MFSmallWindowShouldUseProvisionalColdLandscapeWorkspace(
    bool directColdStartup,
    bool displayBasisStable,
    bool displayLandscape,
    bool displayCoordinateMappingReady,
    bool landscapeGeometryValid
) {
    return directColdStartup && !displayBasisStable && displayLandscape &&
        displayCoordinateMappingReady && landscapeGeometryValid;
}

MFSmallWindowPresentationGeometry MFSmallWindowCalculatePresentationGeometry(
    MFSmallWindowGeometryRect displayBounds,
    MFSmallWindowGeometryRect physicalSafeBounds,
    MFSmallWindowGeometrySize nativeContentSize,
    double requestedLightweightScale,
    double centerXRatio,
    double centerYRatio,
    double miniCenterYRatio
) {
    MFSmallWindowPresentationGeometry result = {0};
    if (!MFPresentationRectValid(displayBounds) ||
        !MFPresentationSizeValid(nativeContentSize)) {
        return result;
    }
    if (!MFPresentationRectValid(physicalSafeBounds)) {
        physicalSafeBounds = displayBounds;
    }

    bool displayLandscape = displayBounds.width > displayBounds.height;
    bool targetLandscape = nativeContentSize.width > nativeContentSize.height;
    bool rightChrome = MFSmallWindowUsesRightSideChrome(displayLandscape, targetLandscape);
    double xReference = displayLandscape ? 852.0 : 393.0;
    double yReference = displayLandscape ? 393.0 : 852.0;
    double xScale = displayBounds.width / xReference;
    double yScale = displayBounds.height / yReference;
    double uniformScale = fmin(xScale, yScale);
    double chromeHeight =
        (MF_SMALL_WINDOW_LIGHTWEIGHT_INDICATOR_TOP_SPACING +
         MF_SMALL_WINDOW_LIGHTWEIGHT_INDICATOR_HEIGHT +
         MF_SMALL_WINDOW_LIGHTWEIGHT_INDICATOR_BOTTOM_SPACING) *
        uniformScale;

    MFSmallWindowGeometryRect slot = {0};
    MFSmallWindowGeometryRect pandaRail = {0};
    MFSmallWindowGeometryRect launcherRail = {0};
    double lightweightScale = 1.0;
    double requestedCenterX = 0.0;
    double requestedCenterY = 0.0;
    if (displayLandscape) {
        double top = displayBounds.y + 5.0 * yScale;
        double workspaceHeight = displayBounds.height - 10.0 * yScale;
        slot = (MFSmallWindowGeometryRect){
            displayBounds.x + 122.0 * xScale,
            top,
            targetLandscape ? fmin(floor(displayBounds.width*0.66),displayBounds.width-134.0*xScale) :
                fmin(workspaceHeight*nativeContentSize.width/nativeContentSize.height+chromeHeight,
                     displayBounds.width-134.0*xScale),
            workspaceHeight
        };
        pandaRail = (MFSmallWindowGeometryRect){
            displayBounds.x,
            top,
            32.0 * uniformScale,
            workspaceHeight
        };
        launcherRail = (MFSmallWindowGeometryRect){
            displayBounds.x + 58.0 * xScale,
            top,
            52.0 * uniformScale,
            workspaceHeight
        };
        requestedCenterX = slot.x + slot.width * 0.5;
        requestedCenterY = slot.y + slot.height * 0.5;
    } else {
        double maximumWidth = targetLandscape
            ? fmin(380.0 * xScale,
                   physicalSafeBounds.width - 12.0 * uniformScale)
            : fmin(floor(displayBounds.width * 0.66),
                   physicalSafeBounds.width - 16.0 * uniformScale);
        double maximumHeight = fmin(
            displayBounds.height * 0.70,
            physicalSafeBounds.height - chromeHeight -
                16.0 * uniformScale);
        slot = (MFSmallWindowGeometryRect){
            physicalSafeBounds.x +
                (physicalSafeBounds.width - maximumWidth) * 0.5,
            physicalSafeBounds.y,
            maximumWidth,
            maximumHeight + chromeHeight
        };
        lightweightScale = MFPresentationClamp(
            isfinite(requestedLightweightScale)
                ? requestedLightweightScale : 1.0,
            MF_SMALL_WINDOW_LIGHTWEIGHT_MINIMUM_SCALE,
            MF_SMALL_WINDOW_LIGHTWEIGHT_MAXIMUM_SCALE);
        double xRatio = MFPresentationClamp(
            isfinite(centerXRatio) ? centerXRatio : 0.5, 0.0, 1.0);
        double yRatio = MFPresentationClamp(
            isfinite(centerYRatio) ? centerYRatio : 0.5, 0.0, 1.0);
        requestedCenterX = displayBounds.x + displayBounds.width * xRatio;
        requestedCenterY = targetLandscape
            ? displayBounds.y + 380.0 * yScale
            : displayBounds.y + displayBounds.height * yRatio;
    }

    double availableContentWidth = slot.width -
        (rightChrome ? chromeHeight : 0.0);
    double availableContentHeight = slot.height -
        (rightChrome ? 0.0 : chromeHeight);
    double nativeToCardScale = fmin(
        availableContentWidth / nativeContentSize.width,
        availableContentHeight / nativeContentSize.height);
    double contentWidth = nativeContentSize.width * nativeToCardScale;
    double contentHeight = nativeContentSize.height * nativeToCardScale;
    double shellWidth = contentWidth + (rightChrome ? chromeHeight : 0.0);
    double shellHeight = contentHeight + (rightChrome ? 0.0 : chromeHeight);
    if (!isfinite(nativeToCardScale) || nativeToCardScale <= 0.0 ||
        contentWidth < 2.0 || contentHeight < 2.0 || shellHeight < 2.0) {
        return result;
    }

    double halfVisualWidth = shellWidth * lightweightScale * 0.5;
    double halfVisualHeight = shellHeight * lightweightScale * 0.5;
    double margin = 8.0 * uniformScale;
    double minimumCenterX = physicalSafeBounds.x + halfVisualWidth * 0.72;
    double maximumCenterX = physicalSafeBounds.x +
        physicalSafeBounds.width - halfVisualWidth * 0.72;
    double minimumCenterY = displayLandscape
        ? physicalSafeBounds.y + margin + halfVisualHeight * 0.72
        : physicalSafeBounds.y + fmax(margin, MF_SMALL_WINDOW_TOP_MOVE_OUTSIDE_DEPTH * lightweightScale) + halfVisualHeight;
    double maximumCenterY = physicalSafeBounds.y +
        physicalSafeBounds.height - margin - halfVisualHeight * 0.72;
    double centerX = MFPresentationClamp(
        requestedCenterX, minimumCenterX, fmax(minimumCenterX, maximumCenterX));
    double centerY = MFPresentationClamp(
        requestedCenterY, minimumCenterY, fmax(minimumCenterY, maximumCenterY));

    double dockAvatarDiameter = 0.0;
    double dockVisibleGap = 0.0;
    if (displayLandscape) {
        // Reuse the portrait geometry's scale/size contract, not a guessed px
        // inset. This is a portrait call, so recursion terminates immediately.
        MFSmallWindowGeometryRect portrait = {0,0,displayBounds.height,displayBounds.width};
        MFSmallWindowPresentationGeometry reference = MFSmallWindowCalculatePresentationGeometry(
            portrait,portrait,(MFSmallWindowGeometrySize){portrait.width,portrait.height},
            requestedLightweightScale,0.5,0.5,-1.0);
        double pitch = MFSmallWindowVerticalSlotPitch(launcherRail.width,launcherRail.height);
        double desiredAvatar = reference.valid ? reference.shellVisualFrame.width / 5.0 * 0.8 : launcherRail.width * 0.8;
        dockAvatarDiameter = fmin(desiredAvatar,fmin(launcherRail.width,pitch));
        double avatarRight = launcherRail.x + (launcherRail.width + dockAvatarDiameter) * 0.5;
        double oldLeft = centerX - halfVisualWidth;
        double oldGap = fmax(0.0,oldLeft-avatarRight);
        // Half the visible avatar-to-card gap. Keep hit rectangles disjoint at
        // unusually small portrait scales; this is not a resize of App content.
        double newLeft = fmax(avatarRight + oldGap * 0.5,
                              launcherRail.x + launcherRail.width + uniformScale);
        newLeft = fmin(oldLeft,newLeft);
        slot.x += newLeft-oldLeft;
        centerX += newLeft-oldLeft;
        dockVisibleGap = newLeft-avatarRight;
    }

    bool portraitLandscapeMini = !displayLandscape && targetLandscape;
    double miniScale = displayLandscape ? MF_SMALL_WINDOW_LANDSCAPE_MINI_SCALE : portraitLandscapeMini
        ? MF_SMALL_WINDOW_PORTRAIT_LANDSCAPE_MINI_SCALE
        : MF_SMALL_WINDOW_MINI_SCALE;
    double miniHalfWidth = shellWidth * miniScale * 0.5;
    double miniHalfHeight = shellHeight * miniScale * 0.5;
    double miniMinimumY = physicalSafeBounds.y + miniHalfHeight +
        12.0 * uniformScale;
    double miniMaximumY = physicalSafeBounds.y + physicalSafeBounds.height -
        miniHalfHeight - 12.0 * uniformScale;
    double defaultMiniRequestedY = portraitLandscapeMini
        ? displayBounds.y + displayBounds.height *
            MF_SMALL_WINDOW_PORTRAIT_LANDSCAPE_MINI_DEFAULT_CENTER_Y_RATIO
        : miniMinimumY;
    double miniRequestedY = isfinite(miniCenterYRatio) &&
            miniCenterYRatio >= 0.0 && miniCenterYRatio <= 1.0
        ? displayBounds.y + displayBounds.height * miniCenterYRatio
        : defaultMiniRequestedY;
    double miniY = MFPresentationClamp(
        miniRequestedY, miniMinimumY, fmax(miniMinimumY, miniMaximumY));

    result.valid = true;
    result.displayLandscape = displayLandscape;
    result.targetLandscape = targetLandscape;
    result.displayBounds = displayBounds;
    result.physicalSafeBounds = physicalSafeBounds;
    result.nativeContentSize = nativeContentSize;
    result.availableSlotFrame = slot;
    result.pandaRailFrame = pandaRail;
    result.launcherRailFrame = launcherRail;
    result.quickDockRailFrame = launcherRail;
    result.contentSize = (MFSmallWindowGeometrySize){
        contentWidth, contentHeight
    };
    result.shellSize = (MFSmallWindowGeometrySize){
        shellWidth, shellHeight
    };
    result.lightweightCenter = (MFSmallWindowGeometryPoint){centerX, centerY};
    result.contentVisualFrame = (MFSmallWindowGeometryRect){
        centerX - shellWidth * lightweightScale * 0.5,
        centerY - shellHeight * lightweightScale * 0.5,
        contentWidth * lightweightScale,
        contentHeight * lightweightScale
    };
    result.shellVisualFrame = (MFSmallWindowGeometryRect){
        centerX - shellWidth * lightweightScale * 0.5,
        centerY - shellHeight * lightweightScale * 0.5,
        shellWidth * lightweightScale,
        shellHeight * lightweightScale
    };
    result.miniLeftCenter = (MFSmallWindowGeometryPoint){
        displayBounds.x + miniHalfWidth + 10.0 * uniformScale,
        miniY
    };
    result.miniRightCenter = (MFSmallWindowGeometryPoint){
        displayBounds.x + displayBounds.width - miniHalfWidth -
            10.0 * uniformScale,
        miniY
    };
    result.nativeToCardScale = nativeToCardScale;
    result.lightweightRoleScale = lightweightScale;
    result.miniRoleScale = miniScale;
    result.chromeHeight = chromeHeight;
    result.landscapeDockAvatarDiameter = dockAvatarDiameter;
    result.landscapeDockVisibleGap = dockVisibleGap;
    return result;
}
