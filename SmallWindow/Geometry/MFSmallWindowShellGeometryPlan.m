#import "MFSmallWindowShellGeometryPlan.h"

#import "MFSmallWindowNativeLandscapeGeometry.h"
#import "MFSmallWindowPresentationMetrics.h"

#include <math.h>

static CGRect MFShellPlanIndicatorFrame(CGSize contentSize,
                                         BOOL landscapeWorkspace) {
    static CGFloat const indicatorWidth = 48.0;
    BOOL rightEdge = MFSmallWindowUsesRightSideChrome(
        landscapeWorkspace, contentSize.width > contentSize.height);
    if (rightEdge) {
        return CGRectMake(
            contentSize.width +
                MF_SMALL_WINDOW_LIGHTWEIGHT_INDICATOR_TOP_SPACING,
            (contentSize.height -
                indicatorWidth) * 0.5,
            MF_SMALL_WINDOW_LIGHTWEIGHT_INDICATOR_HEIGHT,
            indicatorWidth);
    }
    return CGRectMake(
        floor((contentSize.width - indicatorWidth) * 0.5),
        contentSize.height +
            MF_SMALL_WINDOW_LIGHTWEIGHT_INDICATOR_TOP_SPACING,
        indicatorWidth,
        MF_SMALL_WINDOW_LIGHTWEIGHT_INDICATOR_HEIGHT);
}

@interface MFSmallWindowShellGeometryPlan ()

@property (nonatomic, assign, readwrite) BOOL valid;
@property (nonatomic, assign, readwrite) CGSize targetContentSize;
@property (nonatomic, assign, readwrite) CGRect displayBounds;
@property (nonatomic, assign, readwrite) CGRect physicalSafeBounds;
@property (nonatomic, assign, readwrite) BOOL displayLandscape;
@property (nonatomic, assign, readwrite) BOOL targetLandscape;
@property (nonatomic, assign, readwrite) BOOL landscapeWorkspaceActive;
@property (nonatomic, assign, readwrite) BOOL portraitLandscapeCardActive;
@property (nonatomic, copy, readwrite) NSString *miniProfileKey;
@property (nonatomic, assign, readwrite) MFSmallWindowLightweightGeometry
    lightweightGeometry;
@property (nonatomic, assign, readwrite) MFSmallWindowPresentationGeometry
    presentationGeometry;
@property (nonatomic, assign, readwrite) MFSmallWindowLandscapeWorkspaceGeometry
    landscapeWorkspaceGeometry;
@property (nonatomic, assign, readwrite) CGSize contentSize;
@property (nonatomic, assign, readwrite) CGSize shellSize;
@property (nonatomic, assign, readwrite) CGFloat scale;
@property (nonatomic, assign, readwrite) CGFloat miniScale;
@property (nonatomic, assign, readwrite) CGPoint center;
@property (nonatomic, assign, readwrite) CGPoint miniLeftCenter;
@property (nonatomic, assign, readwrite) CGPoint miniRightCenter;
@property (nonatomic, assign, readwrite) CGRect contentFrame;
@property (nonatomic, assign, readwrite) CGRect shellFrame;
@property (nonatomic, assign, readwrite) CGRect indicatorFrame;

@end

@implementation MFSmallWindowShellGeometryPlan

+ (instancetype)planWithInput:(MFSmallWindowShellGeometryPlanInput)input {
    MFSmallWindowShellGeometryPlan *plan = [self new];
    plan.targetContentSize = input.targetContentSize;
    plan.displayBounds = input.displayBounds;
    plan.physicalSafeBounds = input.physicalSafeBounds;
    plan.displayLandscape = CGRectGetWidth(input.displayBounds) >
        CGRectGetHeight(input.displayBounds);
    plan.targetLandscape = input.targetContentSize.width >
        input.targetContentSize.height;
    plan.landscapeWorkspaceActive = input.landscapeWorkspaceActive;
    plan.portraitLandscapeCardActive = input.portraitLandscapeCardActive;
    plan.miniProfileKey = [input.miniProfileKey copy] ?: @"";

    MFSmallWindowGeometryRect sceneBounds = {
        input.sceneBounds.origin.x,
        input.sceneBounds.origin.y,
        input.sceneBounds.size.width,
        input.sceneBounds.size.height
    };
    MFSmallWindowGeometryRect displayBounds = {
        input.displayBounds.origin.x,
        input.displayBounds.origin.y,
        input.displayBounds.size.width,
        input.displayBounds.size.height
    };
    MFSmallWindowGeometryRect physicalSafeBounds = {
        input.physicalSafeBounds.origin.x,
        input.physicalSafeBounds.origin.y,
        input.physicalSafeBounds.size.width,
        input.physicalSafeBounds.size.height
    };
    MFSmallWindowGeometrySize targetSize = {
        input.targetContentSize.width,
        input.targetContentSize.height
    };
    plan.lightweightGeometry =
        input.portraitLandscapeCardActive
            ? MFSmallWindowCalculatePortraitLandscapeCardGeometry(
                sceneBounds, input.safeInsets)
            : MFSmallWindowCalculateLightweightGeometry(
                sceneBounds,
                input.safeInsets,
                targetSize,
                input.requestedScale,
                input.centerXRatio,
                input.centerYRatio);
    plan.presentationGeometry = MFSmallWindowCalculatePresentationGeometry(
        displayBounds,
        physicalSafeBounds,
        targetSize,
        input.requestedScale,
        input.centerXRatio,
        input.centerYRatio,
        input.miniCenterYRatio);
    plan.landscapeWorkspaceGeometry =
        MFSmallWindowCalculateLandscapeWorkspaceGeometry(
            displayBounds, targetSize);
    // The legacy wrapper has no requestedScale argument. In production use the
    // canonical presentation's rail-relative placement for the current scale.
    if (plan.presentationGeometry.valid && plan.landscapeWorkspaceGeometry.valid) {
        MFSmallWindowLandscapeWorkspaceGeometry aligned = plan.landscapeWorkspaceGeometry;
        aligned.shellSlotFrame = plan.presentationGeometry.availableSlotFrame;
        aligned.contentVisualFrame = plan.presentationGeometry.contentVisualFrame;
        aligned.shellVisualFrame = plan.presentationGeometry.shellVisualFrame;
        plan.landscapeWorkspaceGeometry = aligned;
    }

    BOOL geometryValid = plan.presentationGeometry.valid &&
        (input.landscapeWorkspaceActive
            ? plan.landscapeWorkspaceGeometry.valid
            : plan.lightweightGeometry.valid);
    plan.valid = geometryValid;
    if (!geometryValid) {
        return plan;
    }

    MFSmallWindowGeometrySize content = input.landscapeWorkspaceActive
        ? plan.landscapeWorkspaceGeometry.contentSize
        : plan.lightweightGeometry.contentSize;
    MFSmallWindowGeometrySize shell = input.landscapeWorkspaceActive
        ? plan.landscapeWorkspaceGeometry.shellSize
        : plan.lightweightGeometry.shellSize;
    plan.contentSize = CGSizeMake(content.width, content.height);
    plan.shellSize = CGSizeMake(shell.width, shell.height);
    plan.scale = input.landscapeWorkspaceActive
        ? 1.0 : (CGFloat)plan.lightweightGeometry.scale;
    plan.miniScale = (CGFloat)plan.presentationGeometry.miniRoleScale;
    plan.center = input.landscapeWorkspaceActive
        ? CGPointMake(
            plan.landscapeWorkspaceGeometry.shellVisualFrame.x +
                plan.landscapeWorkspaceGeometry.shellVisualFrame.width * 0.5,
            plan.landscapeWorkspaceGeometry.shellVisualFrame.y +
                plan.landscapeWorkspaceGeometry.shellVisualFrame.height * 0.5)
        : CGPointMake(plan.lightweightGeometry.shellCenterX,
                      plan.lightweightGeometry.shellCenterY);
    plan.miniLeftCenter = CGPointMake(
        plan.presentationGeometry.miniLeftCenter.x,
        plan.presentationGeometry.miniLeftCenter.y);
    plan.miniRightCenter = CGPointMake(
        plan.presentationGeometry.miniRightCenter.x,
        plan.presentationGeometry.miniRightCenter.y);
    plan.contentFrame = CGRectMake(0.0, 0.0,
                                   plan.contentSize.width,
                                   plan.contentSize.height);
    plan.shellFrame = CGRectMake(0.0, 0.0,
                                 plan.shellSize.width,
                                 plan.shellSize.height);
    plan.indicatorFrame = MFShellPlanIndicatorFrame(
        plan.contentSize, input.landscapeWorkspaceActive);
    return plan;
}

@end
