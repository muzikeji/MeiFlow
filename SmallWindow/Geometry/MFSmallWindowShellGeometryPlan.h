#ifndef MF_SMALL_WINDOW_SHELL_GEOMETRY_PLAN_H
#define MF_SMALL_WINDOW_SHELL_GEOMETRY_PLAN_H

#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>

#include "MFSmallWindowGeometryTypes.h"
#include "MFSmallWindowLandscapeWorkspaceGeometry.h"
#include "MFSmallWindowLightweightGeometry.h"
#include "MFSmallWindowPresentationGeometry.h"

NS_ASSUME_NONNULL_BEGIN

// Cross-boundary names are declared here so composition roots can reference
// the geometry plan beside the input facts/evaluation without importing UIKit.
@class MFSmallWindowShellInputFacts;
@class MFSmallWindowShellInputContractEvaluation;

// All values are observations or policy inputs supplied by the UIKit owner.
// The plan copies them and owns only value results; constructing a plan never
// touches a view, window, preference store, or dispatch queue.
typedef struct {
    CGRect sceneBounds;
    CGRect displayBounds;
    CGRect physicalSafeBounds;
    MFSmallWindowGeometryInsets safeInsets;
    CGSize targetContentSize;
    CGFloat requestedScale;
    CGFloat centerXRatio;
    CGFloat centerYRatio;
    CGFloat miniCenterYRatio;
    BOOL landscapeWorkspaceActive;
    BOOL portraitLandscapeCardActive;
    __unsafe_unretained NSString * _Nullable miniProfileKey;
} MFSmallWindowShellGeometryPlanInput;

@interface MFSmallWindowShellGeometryPlan : NSObject

@property (nonatomic, assign, readonly) BOOL valid;
@property (nonatomic, assign, readonly) CGSize targetContentSize;
@property (nonatomic, assign, readonly) CGRect displayBounds;
@property (nonatomic, assign, readonly) CGRect physicalSafeBounds;
@property (nonatomic, assign, readonly) BOOL displayLandscape;
@property (nonatomic, assign, readonly) BOOL targetLandscape;
@property (nonatomic, assign, readonly) BOOL landscapeWorkspaceActive;
@property (nonatomic, assign, readonly) BOOL portraitLandscapeCardActive;
@property (nonatomic, copy, readonly) NSString *miniProfileKey;

@property (nonatomic, assign, readonly) MFSmallWindowLightweightGeometry
    lightweightGeometry;
@property (nonatomic, assign, readonly) MFSmallWindowPresentationGeometry
    presentationGeometry;
@property (nonatomic, assign, readonly) MFSmallWindowLandscapeWorkspaceGeometry
    landscapeWorkspaceGeometry;

@property (nonatomic, assign, readonly) CGSize contentSize;
@property (nonatomic, assign, readonly) CGSize shellSize;
@property (nonatomic, assign, readonly) CGFloat scale;
@property (nonatomic, assign, readonly) CGFloat miniScale;
@property (nonatomic, assign, readonly) CGPoint center;
@property (nonatomic, assign, readonly) CGPoint miniLeftCenter;
@property (nonatomic, assign, readonly) CGPoint miniRightCenter;
// Frames are in the shell's untransformed local coordinate space.
@property (nonatomic, assign, readonly) CGRect contentFrame;
@property (nonatomic, assign, readonly) CGRect shellFrame;
@property (nonatomic, assign, readonly) CGRect indicatorFrame;

- (instancetype)init NS_UNAVAILABLE;
+ (instancetype)planWithInput:(MFSmallWindowShellGeometryPlanInput)input;

@end

NS_ASSUME_NONNULL_END

#endif
