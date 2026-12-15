#import "MFSmallWindowShellPresenter.h"
#import "Runtime/MFLiveObjects.h"
#import "MFOpenTimeline.h"
#import "MFFullscreenHandoffCurtain.h"
#import "MFWorkspaceVisualHandoff.h"
#import "MFWorkspaceVisualTransferMonitor.h"

#import <objc/message.h>
#import <objc/runtime.h>
#import <QuartzCore/QuartzCore.h>
#include <math.h>

#import "MFHostedSceneSession.h"
#import "MFKeyboardCarrierController.h"
#import "MFPassThroughWindow.h"
#import "MFSceneSurfaceContainerView.h"
#import "Runtime/MFContentLayout.h"
#import "Runtime/MFPresentationContinuityDiagnostics.h"
#import "Runtime/MFVerboseLogging.h"
#import "MFSmallWindowInterfaceOrientation.h"
#import "MFSmallWindowEnvironment.h"
#import "MFSmallWindowDisplayCoordinateMapper.h"
#import "MFSmallWindowInstalledOrientationPolicy.h"
#import "MFSmallWindowInteractionGeometry.h"
#import "MFSmallWindowLandscapeWorkspaceGeometry.h"
#import "MFSmallWindowLightweightGeometry.h"
#import "MFSmallWindowVisualTransition.h"
#import "MFSmallWindowInteractiveShrink.h"
#import "MFSmallWindowNativeLandscapeGeometry.h"
#import "MFSmallWindowPresentationGeometry.h"
#import "MFSmallWindowShellGeometryPlan.h"
#import "MFSmallWindowShellInputContractPolicy.h"
#import "MFSmallWindowOrientationGeometry.h"
#import "MFSmallWindowRequest.h"
#import "MFSystemMiniGestureRecognizer.h"
#import "MFSystemLightweightGestureRecognizer.h"
#import "QuickReply/SpringBoard/MFQuickSessionDockView.h"

static NSErrorDomain const MFSmallWindowShellErrorDomain =
    @"com.xcode.meiflow.flyme-shell";
static CGFloat const MFSmallWindowMinimumScale =
    MF_SMALL_WINDOW_LIGHTWEIGHT_MINIMUM_SCALE;
static CGFloat const MFSmallWindowMaximumScale =
    MF_SMALL_WINDOW_LIGHTWEIGHT_MAXIMUM_SCALE;
static CGFloat const MFSmallWindowCompactScale = MF_SMALL_WINDOW_MINI_SCALE;
static CGFloat const MFSmallWindowBottomIndicatorWidth = 48.0;
static CGFloat const MFSmallWindowBottomIndicatorHeight =
    MF_SMALL_WINDOW_LIGHTWEIGHT_INDICATOR_HEIGHT;
static CGFloat const MFSmallWindowBottomIndicatorTopSpacing =
    MF_SMALL_WINDOW_LIGHTWEIGHT_INDICATOR_TOP_SPACING;
// The two content shapes have different default slots. Never migrate the
// former mixed LandscapeWorkspace profile into either new shape profile.
static NSString *MFShellLandscapeGeometryComponent(NSString *component, CGSize contentSize) {
    return [NSString stringWithFormat:@"LandscapeWorkspace%@%@",
        contentSize.width > contentSize.height ? @"LandscapeContent" : @"PortraitContent", component];
}

static CGRect MFShellIndicatorFrame(CGSize contentSize, BOOL landscapeWorkspace) {
    BOOL rightEdge = MFSmallWindowUsesRightSideChrome(landscapeWorkspace, contentSize.width > contentSize.height);
    return rightEdge
        ? CGRectMake(contentSize.width+MFSmallWindowBottomIndicatorTopSpacing,
            (contentSize.height-MFSmallWindowBottomIndicatorWidth)*0.5,
            MFSmallWindowBottomIndicatorHeight,MFSmallWindowBottomIndicatorWidth)
        : CGRectMake(floor((contentSize.width-MFSmallWindowBottomIndicatorWidth)*0.5),
            contentSize.height+MFSmallWindowBottomIndicatorTopSpacing,
            MFSmallWindowBottomIndicatorWidth,MFSmallWindowBottomIndicatorHeight);
}
static CGFloat const MFSmallWindowEdgeHandleHitWidth = 44.0;
static CGFloat const MFSmallWindowEdgeHandleHitHeight = 80.0;
static CGFloat const MFSmallWindowEdgeCapsuleWidth = 24.0;
static CGFloat const MFSmallWindowEdgeCapsuleHeight = 60.0;
// Mounted keeps only a tiny relative lead over Interactive so taps reach
// Mini/Edge when both roles coexist. Their shared base comes from the same
// system-overlay-safe policy used by the cold-start representation.
static CGFloat const MFSmallWindowMountedShellLevelOffset = 0.02;
static NSString * const MFSmallWindowShellWindowAccessibilityIdentifier =
    @"com.xcode.meiflow.flyme-small-window-shell";
typedef NS_ENUM(NSUInteger, MFSmallWindowBottomThresholdState) {
    MFSmallWindowBottomThresholdStateNone = 0,
    MFSmallWindowBottomThresholdStateFullscreen,
    MFSmallWindowBottomThresholdStateMini
};

static NSError *MFShellError(NSInteger code, NSString *description) {
    return [NSError errorWithDomain:MFSmallWindowShellErrorDomain
                               code:code
                           userInfo:@{NSLocalizedDescriptionKey: description}];
}

static NSTimeInterval MFShellAnimationDuration(NSTimeInterval duration) {
    return UIAccessibilityIsReduceMotionEnabled() ? 0.0 : duration;
}

// The physical display's own corner radius, so a card landing in fullscreen
// meets the screen's corners instead of morphing to a square (0: unknown).
static CGFloat MFShellDisplayCornerRadius(UIScreen *screen) {
    SEL selector = NSSelectorFromString(@"_displayCornerRadius");
    Method method = screen == nil ? NULL : class_getInstanceMethod(screen.class, selector);
    const char *types = method == NULL ? NULL : method_getTypeEncoding(method);
    if (types == NULL || strcmp(types, "d16@0:8") != 0) return 0;
    double (*send)(id, SEL) = (void *)objc_msgSend;
    double radius = send(screen, selector);
    return isfinite(radius) && radius > 0 && radius < 200 ? radius : 0;
}

static CGFloat MFClamp(CGFloat value, CGFloat minimum, CGFloat maximum) {
    return MIN(MAX(value, minimum), maximum);
}

static BOOL MFGestureRecognizerIsInActiveTransition(
    UIGestureRecognizer *gesture
) {
    return gesture.state == UIGestureRecognizerStateBegan ||
        gesture.state == UIGestureRecognizerStateChanged;
}

@interface MFSmallWindowShellRootController : UIViewController

@property (nonatomic, copy, nullable) void
    (^sizeTransitionHandler)(CGSize size, NSString *reason);
@property (nonatomic, assign) BOOL layoutPassScheduled;

@end

@implementation MFSmallWindowShellRootController
MF_LIVE_OBJECTS_TRACK(MFSmallWindowShellRootController)

- (void)viewWillTransitionToSize:(CGSize)size
       withTransitionCoordinator:(id<UIViewControllerTransitionCoordinator>)coordinator {
    [super viewWillTransitionToSize:size withTransitionCoordinator:coordinator];
    void (^handler)(CGSize, NSString *) = self.sizeTransitionHandler;
    if (handler == nil) {
        return;
    }
    [coordinator animateAlongsideTransition:nil
        completion:^(__unused id<UIViewControllerTransitionCoordinatorContext>
                         context) {
            handler(size, @"transition-completion");
        }];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    if (self.sizeTransitionHandler == nil || self.layoutPassScheduled) {
        return;
    }
    self.layoutPassScheduled = YES;
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        __strong typeof(weakSelf) self = weakSelf;
        if (self == nil) {
            return;
        }
        self.layoutPassScheduled = NO;
        void (^handler)(CGSize, NSString *) = self.sizeTransitionHandler;
        if (handler != nil) {
            handler(self.view.bounds.size, @"root-layout-pass");
        }
    });
}
// 461 (B34): the overlay window never rotates with UIKit (the launcher window
// has been portrait-locked since 458). A 180° flip of a landscape App rotated
// this window in two 90° parts through the portrait size: that animation was
// the black canvas with a shell open, and each part re-laid the shell out.
// The window stays in the screen's fixed coordinate space; the landscape
// placement already goes through the display-space helpers (physical points,
// safe bounds, basis transforms, resize vectors), so a flip repositions the
// shell through the front-display and bridge events without any window
// animation.
- (UIInterfaceOrientationMask)supportedInterfaceOrientations {
    return UIInterfaceOrientationMaskPortrait;
}
- (BOOL)shouldAutorotate {
    return NO;
}

@end

#import "MFSmallWindowSurfaceReader.h"
#import <UIKit/UIGestureRecognizerSubclass.h>

// Diagnostic only: sees every touch that reaches the hosted client and never
// claims one (it fails at once), so the log shows when the App took a touch
// relative to the role switch.
@interface MFClientTouchObserver : UIGestureRecognizer
@property (nonatomic, copy, nullable) void (^touchHandler)(CGPoint point);
@end
@implementation MFClientTouchObserver
- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    [super touchesBegan:touches withEvent:event];
    UITouch *touch = touches.anyObject;
    if (self.touchHandler && touch != nil) self.touchHandler([touch locationInView:self.view]);
    self.state = UIGestureRecognizerStateFailed;
}
@end

@interface MFSmallWindowShellPresenter () <UIGestureRecognizerDelegate>
@property (nonatomic, weak) id<MFHostedSceneSession> interactiveShrinkReadinessSession;
@property (nonatomic, copy) NSString *preparedHandoffRequestIdentifier;
- (MFSmallWindowTransitionPose)interactiveShrinkSourcePoseForTarget:(MFSmallWindowTransitionPose)target;
@property (nonatomic, assign) NSUInteger edgeRestorationGeneration;

@property (nonatomic, strong, nullable) MFPassThroughWindow *overlayWindow;
@property (nonatomic, strong, nullable) UIView *shellView;
@property (nonatomic, strong, nullable) UILabel *notificationFailureLabel;
@property (nonatomic, strong, nullable) UIView *contentCardView;
@property (nonatomic, strong, nullable) UIView *bottomIndicatorView;
@property (nonatomic, strong, nullable) MFQuickSessionDockView
    *quickSessionDockView;
@property (nonatomic, copy, nullable) MFQuickSessionDockSnapshot
    *quickSessionDockSnapshot;
@property (nonatomic, strong, nullable) UIView *topInteractionView;
@property (nonatomic, strong, nullable) UIView *bottomInteractionView;
@property (nonatomic, strong, nullable) UIView *bottomLeftResizeInteractionView;
@property (nonatomic, strong, nullable) UIView
    *bottomLeftResizeHorizontalInteractionView;
@property (nonatomic, strong, nullable) UIView *bottomRightResizeInteractionView;
@property (nonatomic, strong, nullable) UIView
    *bottomRightResizeHorizontalInteractionView;
@property (nonatomic, strong, nullable) UIPanGestureRecognizer *topDragGesture;
@property (nonatomic, strong, nullable) UIPanGestureRecognizer *bottomLeftResizeGesture;
@property (nonatomic, strong, nullable) UIPanGestureRecognizer *bottomRightResizeGesture;
@property (nonatomic, strong, nullable) UIControl *edgeHiddenControl;
@property (nonatomic, strong, nullable) UIView *edgeHiddenCapsuleView;
@property (nonatomic, strong, nullable) UIView *edgeHiddenBarView;
@property (nonatomic, strong, nullable) UITapGestureRecognizer *edgeHiddenTapGesture;
@property (nonatomic, strong, nullable) UIPanGestureRecognizer *edgeHiddenPanGesture;
@property (nonatomic, weak, nullable) UIView *hostView;
@property (nonatomic, strong, nullable) UIView *frozenSnapshotView;
@property (nonatomic, assign) NSUInteger sceneWindowCountBeforeAttach;
@property (nonatomic, assign) CGFloat currentScale;
@property (nonatomic, assign) CGPoint dragStartCenter;
@property (nonatomic, assign) CGPoint normalCenter;
@property (nonatomic, assign) CGPoint compactCenter;
@property (nonatomic, assign) CGPoint compactDragStartCenter;
@property (nonatomic, assign) CGPoint edgeHiddenDragStartCenter;
@property (nonatomic, assign) CGFloat resizeStartScale;
@property (nonatomic, assign) CGPoint resizeStartCenter;
@property (nonatomic, assign) CGPoint resizeAnchor;
@property (nonatomic, assign) BOOL pendingCompactSideValid;
@property (nonatomic, assign) BOOL pendingCompactOnLeft;
@property (nonatomic, assign) BOOL pendingMiniEntryRestoresExistingCenter;
@property (nonatomic, assign) BOOL persistedCompactSideValid;
@property (nonatomic, assign) MFSmallWindowBottomThresholdState
    bottomThresholdState;
@property (nonatomic, assign) BOOL edgeRestoreIntentLatched;
@property (nonatomic, strong, nullable) UIImpactFeedbackGenerator
    *bottomThresholdFeedback;
@property (nonatomic, assign) BOOL edgeHidden;
@property (nonatomic, assign) BOOL compact;
@property (nonatomic, assign) BOOL compactOnLeft;
@property (nonatomic, assign) BOOL clientLayerRevealAuthorized;
@property (nonatomic, assign) BOOL hostRevealed;
@property (nonatomic, assign) BOOL clientSurfaceFrozen;
@property (nonatomic, assign) NSUInteger presentationTransitionGeneration;
// The role transition whose growing card keeps the hosted client
// non-interactive (0: none). Any later transition supersedes it.
@property (nonatomic, assign) NSUInteger clientInputSettleGeneration;
@property (nonatomic, assign) CFTimeInterval clientInputSettleBeganAt;
@property (nonatomic, strong, nullable) MFClientTouchObserver *clientTouchObserver;
// The landscape the App last had on screen (the shrink's source rotation),
// for a card that must turn back to it without the device saying which.
@property (nonatomic, assign) double lastLandscapeSourceRotation;
@property (nonatomic, copy) NSString *geometryBundleIdentifier;
@property (nonatomic, copy) NSString *lastInteraction;
@property (nonatomic, strong, nullable) MFSystemMiniGestureRecognizer
    *miniSystemGestureRecognizer;
@property (nonatomic, copy) NSString *miniSystemTargetIdentity;
@property (nonatomic, assign) NSUInteger miniSystemTargetGeneration;
@property (nonatomic, copy) NSDictionary<NSString *, id>
    *miniSystemRegistrationDetails;
@property (nonatomic, assign) BOOL miniSystemInputFailClosed;
@property (nonatomic, assign, readwrite) BOOL
    systemSwitcherVisuallyOccluded;
@property (nonatomic, assign) BOOL switcherOcclusionWindowStateCaptured;
@property (nonatomic, assign) CGFloat switcherOcclusionSavedWindowAlpha;
@property (nonatomic, assign) BOOL
    switcherOcclusionSavedWindowInteractionEnabled;
@property (nonatomic, strong, nullable) MFSystemLightweightGestureRecognizer *lightweightSystemGestureRecognizer;
// 1.0.4-001: a single tap outside the window yields (-> Mini) after the tap-pair
// window when "双击窗外关闭小窗" is on; a second tap in that window closes instead.
@property (nonatomic, assign) NSUInteger pendingOutsideYieldGeneration;
@property (nonatomic, assign) BOOL whiteBarPreviewActive;
@property (nonatomic, assign) CFTimeInterval lastLightweightProgressLogTime;
@property (nonatomic, assign) CGFloat lastLightweightDirectedVelocity;
@property (nonatomic, assign) CGPoint whiteBarGrabOffset;
@property (nonatomic, assign) CGFloat whiteBarAxisLength, whiteBarTravelDistance;
@property (nonatomic, assign) MFSmallWindowTransitionPose whiteBarTargetPose;
@property (nonatomic, assign) NSUInteger whiteBarVisualGeneration;
@property (nonatomic, assign) BOOL whiteBarReleasePending;
@property (nonatomic, copy) NSString *lightweightSystemTargetIdentity;
@property (nonatomic, assign) NSUInteger lightweightSystemTargetGeneration;
@property (nonatomic, copy) NSDictionary<NSString *, id> *lightweightSystemRegistrationDetails;
@property (nonatomic, assign, readwrite) BOOL landscapeWorkspaceActive;
@property (nonatomic, assign, readwrite) BOOL landscapeWorkspaceEverActive;
@property (nonatomic, assign) UIInterfaceOrientation
    landscapeWorkspaceOrientation;
@property (nonatomic, assign) CGRect landscapeDisplayBounds;
@property (nonatomic, strong) MFSmallWindowVisualTransition *visualTransition;
@property (nonatomic, strong) UIView *nativeStartupContentView;
@property (nonatomic, copy) NSString *nativeStartupRequestIdentifier;
@property (nonatomic, assign) NSUInteger roleInputPublicationDepth;
@property (nonatomic, assign) MFSmallWindowTransitionPose whiteBarSourcePose;
@property (nonatomic, assign, readwrite) BOOL liveDismissalStarted;
@property (nonatomic, assign, readwrite) BOOL liveFullscreenPresentation;
@property (nonatomic, assign) BOOL fullscreenCanvasYielded;
@property (nonatomic, strong) MFWorkspaceVisualTransferMonitor *fullscreenTransferMonitor;
@property (nonatomic, assign) CGRect fullscreenDisplayBounds;
@property (nonatomic, assign) MFSmallWindowTransitionPose fullscreenReturnPose;
// Chrome follows fullness only while the card moves to or from fullscreen.
@property (nonatomic, assign) BOOL fullscreenChromeActive;
// The Dock's snapshot waits for an idle main thread: 275 avatar controls are
// 45 ms, which the commit-to-hand-over window and a held card cannot spend.
@property (nonatomic, assign) BOOL quickSessionDockSnapshotApplyPending;
@property (nonatomic, strong, nullable) UIView *fullscreenBackdropView;
@property (nonatomic, weak) MFSmallWindowInteractiveShrink *interactiveShrinkPreviewOwner;
@property (nonatomic, assign) MFSmallWindowTransitionPose interactiveShrinkPreviewSource, interactiveShrinkPreviewTarget;
@property (nonatomic, assign) CGSize interactiveShrinkPreviewContentSize, interactiveShrinkPreviewShellSize;
@property (nonatomic, assign) NSUInteger interactiveShrinkPreviewGeneration;
@property (nonatomic, assign) MFSmallWindowLandscapeWorkspaceGeometry
    landscapeWorkspaceGeometry;
@property (nonatomic, assign) MFSmallWindowPresentationGeometry
    presentationGeometry;
@property (nonatomic, assign) BOOL lastPublishedQuickDockVisibility;
@property (nonatomic, copy) NSString *landscapeDockGeometrySignature;
@property (nonatomic, copy) NSDictionary<NSString *, id>
    *targetOrientationPolicy;
@property (nonatomic, assign) CGSize targetContentSize;
@property (nonatomic, copy) NSDictionary *pendingContentLayout;
@property (nonatomic, copy) NSDictionary *appliedContentLayout;
@property (nonatomic, strong) NSMutableDictionary<NSString *,NSDictionary *> *contentLayoutProfiles;
@property (nonatomic, assign) BOOL contentLayoutDrainScheduled;
@property (nonatomic, assign) BOOL portraitLandscapeCardActive;
@property (nonatomic, copy) NSDictionary<NSString *, id>
    *displayCoordinateMappingDetails;
@property (nonatomic, assign) BOOL displayWorkspaceReflowInProgress;
@property (nonatomic, assign) BOOL displayWorkspaceReflowPending;
// 460 (B34): mapping of the last committed landscape layout; a different
// mapping at the next scene-size update forces a relayout.
@property (nonatomic, assign) CGAffineTransform committedDisplayMappingTransform;
@property (nonatomic, assign) BOOL committedDisplayMappingValid;
@property (nonatomic, assign) BOOL hiddenBootstrapDisplayReflowAuthorized;
@property (nonatomic, copy) NSString *displayWorkspaceEvidenceSignature;

- (CGPoint)compactCenterForLeft:(BOOL)left;
- (CGPoint)compactCenterForLeft:(BOOL)left preferredPhysicalY:(CGFloat)preferredY;
- (CGPoint)miniEntryCenterForLeft:(BOOL)left;
- (CGPoint)clampedCompactPhysicalCenter:(CGPoint)center;
- (CGFloat)minimumCompactPhysicalCenterY;
- (void)reloadGlobalLightweightGeometry;
- (void)reloadGlobalMiniAnchor;
- (void)persistLightweightGeometry;
- (void)persistMiniAnchor;
- (CGRect)bottomIndicatorDoubleTapLocalHitFrame;
- (CGRect)bottomIndicatorDoubleTapHitFrame;
- (BOOL)lightweightPanTransitionActive;
- (void)handleBottomCornerResize:(UIPanGestureRecognizer *)gesture;
- (void)applyWindowLevelForCurrentPresentationRole;
- (void)updateCompactInputControlFrame;
- (void)updateInputOwnership;
- (CGRect)currentMiniVisualFrame;
- (void)updateLightweightSystemInputPublication;
- (void)relinquishLightweightSystemInputOwnership;
- (CGRect)inputRectForView:(UIView *)view;
- (CGRect)inputRect:(CGRect)rect inView:(UIView *)view;
- (void)handleLightweightSystemGesture:(MFSystemLightweightGestureRecognizer *)gesture;
- (void)animateLiveToCenter:(CGPoint)center scale:(CGFloat)scale alpha:(CGFloat)alpha
                   duration:(NSTimeInterval)duration
            initialVelocity:(CGFloat)initialVelocity
                 completion:(nullable dispatch_block_t)completion;
- (void)updateMiniSystemInputPublication;
- (void)applySystemSwitcherVisualOcclusion;
- (void)handleSystemMiniGesture:
            (MFSystemMiniGestureRecognizer *)gesture
                     identity:(NSString *)identity
                   generation:(NSUInteger)generation;
- (void)handleMiniSystemInputContractFailureIdentity:(NSString *)identity
                                           generation:(NSUInteger)generation
                                               reason:(NSString *)reason;
- (BOOL)shouldShowQuickSessionDock;
- (void)updateQuickSessionDockVisibilityAndLayout;
- (CGRect)quickSessionDockHitFrame;
- (BOOL)quickSessionDockOwnsPointInOverlay:(CGPoint)point;
- (void)reconcileQuickSessionDockJointEnvelopeAnimated:(BOOL)animated;
- (CGAffineTransform)shellTransformForScale:(CGFloat)scale;
- (void)updateForSceneSize:(CGSize)size reason:(NSString *)reason;
- (void)recordDisplayWorkspaceReflowOutcome:(NSString *)outcome
                                     reason:(NSString *)reason
                                    details:(NSDictionary<NSString *, id> *)details;
- (void)schedulePendingContentLayout;
- (void)rememberContentLayoutProfile;
- (MFSmallWindowPresentationGeometry)currentPresentationGeometryForDisplayBounds:
    (CGRect)displayBounds nativeContentSize:(CGSize)nativeContentSize;
- (CGPoint)overlayPointForPhysicalPoint:(MFSmallWindowGeometryPoint)point;
- (CGFloat)physicalMiniCenterYRatio;
- (BOOL)continueWhiteBarTransitionToPose:(MFSmallWindowTransitionPose)target
                            completion:(nullable dispatch_block_t)completion;

@end

@implementation MFSmallWindowShellPresenter
MF_LIVE_OBJECTS_TRACK(MFSmallWindowShellPresenter)

- (BOOL)whiteBarOnRight {
    CGSize contentSize = self.contentCardView.bounds.size;
    return MFSmallWindowUsesRightSideChrome(self.landscapeWorkspaceActive,
        contentSize.width > contentSize.height);
}


@synthesize quickSessionDockTransitionActive =
    _quickSessionDockTransitionActive;

- (CGAffineTransform)shellTransformForScale:(CGFloat)scale {
    CGAffineTransform base = CGAffineTransformIdentity;
    if (self.landscapeWorkspaceActive) {
        UIScreen *screen = self.overlayWindow.screen ?: UIScreen.mainScreen;
        NSDictionary<NSString *, id> *details = nil;
        BOOL resolved = MFSmallWindowResolveDisplayTransformForView(
            self.overlayWindow.rootViewController.view,
            screen,
            &base,
            &details);
        self.displayCoordinateMappingDetails = details ?: @{};
        if (!resolved) {
            base = CGAffineTransformIdentity;
        }
    }
    return CGAffineTransformScale(base, scale, scale);
}

- (MFSmallWindowTransitionPose)visualPoseForCenter:(CGPoint)center
                                        transform:(CGAffineTransform)transform
                                            alpha:(CGFloat)alpha {
    UIView *root = self.overlayWindow.rootViewController.view;
    id<UICoordinateSpace> fixed = self.overlayWindow.screen.fixedCoordinateSpace;
    CGPoint fixedCenter = [root convertPoint:center toCoordinateSpace:fixed];
    CGPoint origin = [root convertPoint:CGPointZero toCoordinateSpace:fixed];
    CGPoint x = [root convertPoint:CGPointMake(transform.a,transform.b) toCoordinateSpace:fixed];
    return (MFSmallWindowTransitionPose){fixedCenter.x,fixedCenter.y,
        hypot(x.x-origin.x,x.y-origin.y),atan2(x.y-origin.y,x.x-origin.x),
        MF_SMALL_WINDOW_CONTENT_CORNER_RADIUS,alpha};
}

- (MFSmallWindowTransitionPose)currentVisiblePose {
    CALayer *layer = self.shellView.layer.presentationLayer ?: self.shellView.layer;
    MFSmallWindowTransitionPose pose = [self visualPoseForCenter:layer.position transform:layer.affineTransform alpha:layer.opacity];
    CALayer *content = self.contentCardView.layer.presentationLayer ?: self.contentCardView.layer;
    pose.cornerRadius = content.cornerRadius;
    return pose;
}

- (void)applyVisualPose:(MFSmallWindowTransitionPose)pose {
    if (self.overlayWindow == nil || !MFSmallWindowTransitionPoseIsValid(pose)) return;
    UIView *root = self.overlayWindow.rootViewController.view;
    id<UICoordinateSpace> fixed = self.overlayWindow.screen.fixedCoordinateSpace;
    CGPoint origin = [root convertPoint:CGPointZero fromCoordinateSpace:fixed];
    double a=cos(pose.rotation)*pose.scale,b=sin(pose.rotation)*pose.scale;
    CGPoint x=[root convertPoint:CGPointMake(a,b) fromCoordinateSpace:fixed];
    CGPoint y=[root convertPoint:CGPointMake(-b,a) fromCoordinateSpace:fixed];
    self.shellView.center=[root convertPoint:CGPointMake(pose.centerX,pose.centerY) fromCoordinateSpace:fixed];
    self.shellView.transform=CGAffineTransformMake(x.x-origin.x,x.y-origin.y,y.x-origin.x,y.y-origin.y,0,0);
    self.shellView.alpha=pose.alpha;self.contentCardView.layer.cornerRadius=pose.cornerRadius;
    [self applyMotionChromeForPose:pose];
    [self updateInteractionRegions];
}

- (void)ensureVisualTransition {
    if (self.visualTransition != nil) return;
    __weak typeof(self) weakSelf=self;
    self.visualTransition=[[MFSmallWindowVisualTransition alloc] initWithApply:^(MFSmallWindowTransitionPose pose) {
        [weakSelf applyVisualPose:pose];
    }];
    self.visualTransition.trajectoryHandler=^(NSArray<NSValue *> *poses, NSTimeInterval duration, CFTimeInterval startedAt) {
        [weakSelf playVisualTrajectory:poses duration:duration startingAt:startedAt];
    };
    self.visualTransition.trajectoryEndHandler=^{
        [weakSelf removeVisualTrajectory];
    };
    self.visualTransition.trajectoryInterruptHandler=^MFSmallWindowTransitionPose{
        __strong typeof(weakSelf) self=weakSelf;
        if (self == nil) return (MFSmallWindowTransitionPose){0};
        MFSmallWindowTransitionPose drawn=[self currentVisiblePose];
        [self removeVisualTrajectory];
        if (MFSmallWindowTransitionPoseIsValid(drawn)) [self applyVisualPose:drawn];
        return drawn;
    };
}

static NSString *const MFShellTrajectoryPositionKey = @"mf-trajectory-position";
static NSString *const MFShellTrajectoryTransformKey = @"mf-trajectory-transform";
static NSString *const MFShellTrajectoryOpacityKey = @"mf-trajectory-opacity";
static NSString *const MFShellTrajectoryCornerKey = @"mf-trajectory-corner";
static NSString *const MFShellTrajectoryShadowKey = @"mf-trajectory-shadow";
static NSString *const MFShellTrajectoryBackdropKey = @"mf-trajectory-backdrop";

- (void)removeVisualTrajectory {
    for (NSString *key in @[MFShellTrajectoryPositionKey, MFShellTrajectoryTransformKey,
                            MFShellTrajectoryOpacityKey, MFShellTrajectoryShadowKey]) {
        [self.shellView.layer removeAnimationForKey:key];
    }
    [self.contentCardView.layer removeAnimationForKey:MFShellTrajectoryCornerKey];
    [self.fullscreenBackdropView.layer removeAnimationForKey:MFShellTrajectoryBackdropKey];
}

// Plays a trajectory in the render server: identical poses to the main-thread
// ticks (same mapping as applyVisualPose), but they keep moving while
// SpringBoard's main thread is busy - which is when cards land. Pinned to
// `startedAt` on the media clock, so a late commit shows the pose planned for
// that moment and the model's own timing never drifts from the screen.
- (void)playVisualTrajectory:(NSArray<NSValue *> *)poses duration:(NSTimeInterval)duration
                  startingAt:(CFTimeInterval)startedAt {
    UIView *root = self.overlayWindow.rootViewController.view;
    id<UICoordinateSpace> fixed = self.overlayWindow.screen.fixedCoordinateSpace;
    if (root == nil || fixed == nil || self.shellView == nil || poses.count < 2 || duration <= 0) return;
    CFTimeInterval beginTime = startedAt > 0 ? [self.shellView.layer convertTime:startedAt fromLayer:nil] : 0;
    CGPoint origin = [root convertPoint:CGPointZero fromCoordinateSpace:fixed];
    BOOL chrome = self.fullscreenChromeActive;
    double fullscreenScale = chrome ? [self fullscreenContentScale] : 0;
    NSMutableArray *positions=[NSMutableArray array], *transforms=[NSMutableArray array], *opacities=[NSMutableArray array];
    NSMutableArray *corners=[NSMutableArray array], *shadows=[NSMutableArray array], *backdrops=[NSMutableArray array];
    for (NSValue *value in poses) {
        MFSmallWindowTransitionPose pose;[value getValue:&pose];
        double a=cos(pose.rotation)*pose.scale,b=sin(pose.rotation)*pose.scale;
        CGPoint x=[root convertPoint:CGPointMake(a,b) fromCoordinateSpace:fixed];
        CGPoint y=[root convertPoint:CGPointMake(-b,a) fromCoordinateSpace:fixed];
        CGAffineTransform transform=CGAffineTransformMake(x.x-origin.x,x.y-origin.y,y.x-origin.x,y.y-origin.y,0,0);
        [positions addObject:[NSValue valueWithCGPoint:[root convertPoint:CGPointMake(pose.centerX,pose.centerY) fromCoordinateSpace:fixed]]];
        [transforms addObject:[NSValue valueWithCATransform3D:CATransform3DMakeAffineTransform(transform)]];
        [opacities addObject:@(pose.alpha)];
        [corners addObject:@(pose.cornerRadius)];
        double fullness=chrome ? MFSmallWindowMotionFullness(pose.scale,self.currentScale,fullscreenScale) : 0;
        [shadows addObject:@(MFSmallWindowMotionShadowOpacity(fullness))];
        [backdrops addObject:@(MFSmallWindowMotionBackdropAlpha(fullness))];
    }
    CAKeyframeAnimation *(^keyframes)(NSString *, NSArray *) = ^CAKeyframeAnimation *(NSString *path, NSArray *values) {
        CAKeyframeAnimation *animation=[CAKeyframeAnimation animationWithKeyPath:path];
        animation.values=values;animation.duration=duration;animation.calculationMode=kCAAnimationLinear;
        animation.beginTime=beginTime;
        return animation;
    };
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    [self.shellView.layer addAnimation:keyframes(@"position",positions) forKey:MFShellTrajectoryPositionKey];
    [self.shellView.layer addAnimation:keyframes(@"transform",transforms) forKey:MFShellTrajectoryTransformKey];
    [self.shellView.layer addAnimation:keyframes(@"opacity",opacities) forKey:MFShellTrajectoryOpacityKey];
    [self.contentCardView.layer addAnimation:keyframes(@"cornerRadius",corners) forKey:MFShellTrajectoryCornerKey];
    if (chrome) {
        [self.shellView.layer addAnimation:keyframes(@"shadowOpacity",shadows) forKey:MFShellTrajectoryShadowKey];
        [self.fullscreenBackdropView.layer addAnimation:keyframes(@"opacity",backdrops) forKey:MFShellTrajectoryBackdropKey];
    }
    [CATransaction commit];
}

- (MFSmallWindowTransitionPose)interruptVisualTransition {
    MFSmallWindowTransitionPose visible=[self currentVisiblePose];
    [self.visualTransition stopPreservingCurrentPose];
    [self.shellView.layer removeAllAnimations];
    [self removeVisualTrajectory];
    if (MFSmallWindowTransitionPoseIsValid(visible)) [self applyVisualPose:visible];
    return visible;
}

- (void)animateLiveToCenter:(CGPoint)center scale:(CGFloat)scale alpha:(CGFloat)alpha
                   duration:(NSTimeInterval)duration completion:(dispatch_block_t)completion {
    [self animateLiveToCenter:center scale:scale alpha:alpha duration:duration
               initialVelocity:0 completion:completion];
}

- (void)animateLiveToCenter:(CGPoint)center scale:(CGFloat)scale alpha:(CGFloat)alpha
                   duration:(NSTimeInterval)duration
            initialVelocity:(CGFloat)initialVelocity
                 completion:(dispatch_block_t)completion {
    MFSmallWindowTransitionPose target=[self visualPoseForCenter:center transform:[self shellTransformForScale:scale] alpha:alpha];
    if ([self continueWhiteBarTransitionToPose:target completion:completion]) return;
    self.fullscreenChromeActive=NO;
    MFSmallWindowTransitionPose source=[self interruptVisualTransition];
    [self ensureVisualTransition];
    if (![self.visualTransition beginFromPose:source toPose:target]) {
        self.shellView.center=center;self.shellView.transform=[self shellTransformForScale:scale];self.shellView.alpha=alpha;
        [self updateInteractionRegions];if(completion)completion();return;
    }
    [self.visualTransition settleToProgress:1
                                    duration:MFShellAnimationDuration(duration)
                             initialVelocity:initialVelocity
                                  completion:completion];
}

- (MFSmallWindowTransitionPose)fullscreenTargetPose {
    UIView *root=self.overlayWindow.rootViewController.view;
    UIScreen *screen=self.overlayWindow.screen;
    CGRect display=screen.coordinateSpace.bounds;
    CGSize content=self.contentCardView.bounds.size;
    if(content.width<=0||content.height<=0)return (MFSmallWindowTransitionPose){0};
    double turn=[self portraitLandscapeFullscreenTurn];
    CGFloat scale=[self fullscreenContentScale];
    CGRect frame=self.contentCardView.frame;
    CGPoint offset=CGPointMake(CGRectGetMidX(self.shellView.bounds)-CGRectGetMidX(frame),
                               CGRectGetMidY(self.shellView.bounds)-CGRectGetMidY(frame));
    // The content card lands on the display's centre; the shell's own offset
    // from it turns with the card.
    CGPoint turned=CGPointMake(cos(turn)*offset.x-sin(turn)*offset.y,sin(turn)*offset.x+cos(turn)*offset.y);
    CGPoint physical=CGPointMake(CGRectGetMidX(display)+turned.x*scale,CGRectGetMidY(display)+turned.y*scale);
    CGPoint center=[root convertPoint:physical fromCoordinateSpace:screen.coordinateSpace];
    CGAffineTransform basis=CGAffineTransformIdentity;
    if(!MFSmallWindowResolveDisplayTransformForView(root,screen,&basis,NULL))return (MFSmallWindowTransitionPose){0};
    MFSmallWindowTransitionPose target=[self visualPoseForCenter:center
        transform:CGAffineTransformScale(CGAffineTransformRotate(basis,turn),scale,scale) alpha:1.0];
    // The content card remains curved during the Workspace handoff. The
    // system-owned fullscreen surface supplies its own screen clipping after
    // the floating shell has detached; forcing this value to zero creates the
    // visible corner-to-square morph captured in the 330 video. Landing on the
    // display's own corner radius makes the card become the screen exactly.
    CGFloat displayRadius=MFShellDisplayCornerRadius(screen);
    target.cornerRadius=displayRadius>0 ? displayRadius/MAX(scale,0.01) : MF_SMALL_WINDOW_CONTENT_CORNER_RADIUS;
    return target;
}

- (void)installClientTouchObserver {
    UIView *host = self.hostView;
    if (host == nil) return;
    if (self.clientTouchObserver == nil) {
        MFClientTouchObserver *observer = [[MFClientTouchObserver alloc] initWithTarget:nil action:NULL];
        observer.cancelsTouchesInView = NO;
        observer.delaysTouchesBegan = NO;
        observer.delaysTouchesEnded = NO;
        __weak typeof(self) weakSelf = self;
        observer.touchHandler = ^(CGPoint point) {
            __strong typeof(weakSelf) self = weakSelf;
            if (self == nil) return;
            CFTimeInterval since = self.clientInputSettleBeganAt > 0 ? CACurrentMediaTime() - self.clientInputSettleBeganAt : -1;
            NSLog(@"[MeiFlow] client-touch-v379 bundle=%@ point=(%.0f,%.0f) sinceRestoreMs=%.0f settling=%d hostInput=%d mode=%lu",
                  self.geometryBundleIdentifier ?: @"", point.x, point.y, since * 1000.0, self.clientInputSettling,
                  self.hostView.userInteractionEnabled, (unsigned long)self.presentationMode);
        };
        self.clientTouchObserver = observer;
    }
    if (self.clientTouchObserver.view != host) [host addGestureRecognizer:self.clientTouchObserver];
}

// A landscape App's card on the portrait Home screen (portraitLandscapeCard)
// becomes fullscreen by turning a quarter to the landscape the App will take
// and filling the physical screen; SpringBoard's own turn of the display then
// changes nothing on screen. The landscape this card's App was last seen in
// decides (the shrink's source rotation), else the one the main display was
// last turned to. 0 for every other card.
// This turns the shell's transition pose only; the hosted client layer keeps
// its own layout (MFSmallWindowLandscapeWorkspaceSourceTests).
- (double)portraitLandscapeFullscreenTurn {
    if (!self.portraitLandscapeCardActive) return 0;
    CGRect display=(self.overlayWindow.screen ?: UIScreen.mainScreen).coordinateSpace.bounds;
    if (display.size.width > display.size.height) return 0;
    double quarter = M_PI * 0.5;
    double last = self.lastLandscapeSourceRotation;
    if (fabs(last) > 0.1) return last > 0 ? quarter : -quarter;
    // Interface LandscapeRight (3; home indicator on the right): content up
    // is the portrait screen's +x, a positive quarter turn.
    NSInteger front = MFLastLandscapeMainDisplayInterfaceOrientation();
    if (front == UIInterfaceOrientationLandscapeLeft) return -quarter;
    return quarter;
}

// Content scale at which the card fills the display (aspect fit, after the
// quarter turn a landscape card takes).
- (CGFloat)fullscreenContentScale {
    CGRect display=(self.overlayWindow.screen ?: UIScreen.mainScreen).coordinateSpace.bounds;
    CGSize content=self.contentCardView.bounds.size;
    if(content.width<=0||content.height<=0)return 0;
    BOOL turned=[self portraitLandscapeFullscreenTurn]!=0;
    CGFloat fitWidth=turned ? display.size.height : display.size.width;
    CGFloat fitHeight=turned ? display.size.width : display.size.height;
    return MIN(fitWidth/content.width,fitHeight/content.height);
}

// A card growing toward fullscreen sheds its floating shadow and lets what is
// behind it recede; every other motion keeps the floating chrome.
- (void)applyMotionChromeForPose:(MFSmallWindowTransitionPose)pose {
    double fullness=self.fullscreenChromeActive ?
        MFSmallWindowMotionFullness(pose.scale,self.currentScale,[self fullscreenContentScale]) : 0;
    self.shellView.layer.shadowOpacity=MFSmallWindowMotionShadowOpacity(fullness);
    self.fullscreenBackdropView.alpha=MFSmallWindowMotionBackdropAlpha(fullness);
}

// Before Workspace adopts the Scene, a still of this fullscreen card covers
// the screen: neither the floating canvas losing its layers nor SpringBoard's
// canvas before its first frame can show (the black flash).
- (BOOL)raiseFullscreenHandoffCurtain {
    return [self raiseFullscreenHandoffCurtainCoveringStatusBar:NO];
}

- (BOOL)raiseFullscreenHandoffCurtainCoveringStatusBar:(BOOL)coversStatusBar {
    if(!self.liveFullscreenPresentation||self.overlayWindow==nil||self.visualTransition.active)return NO;
    CGRect cardFrame=[self.contentCardView convertRect:self.contentCardView.bounds toView:self.overlayWindow];
    return [[MFFullscreenHandoffCurtain sharedCurtain] raiseWithStillOfWindow:self.overlayWindow
                                                                 contentFrame:cardFrame
                                                              coversStatusBar:coversStatusBar
                                                                       reason:@"workspace-issue"];
}

- (BOOL)animateLiveContentToFullscreenWithCompletion:(dispatch_block_t)completion {
    if(!self.hostRevealed||self.hostView==nil||self.compact||self.edgeHidden||self.clientSurfaceFrozen)return NO;
    MFSmallWindowTransitionPose source=[self currentVisiblePose];
    MFSmallWindowTransitionPose target=[self fullscreenTargetPose];
    if(!MFSmallWindowTransitionPoseIsValid(source)||!MFSmallWindowTransitionPoseIsValid(target))return NO;
    self.fullscreenReturnPose=[self visualPoseForCenter:self.normalCenter transform:[self shellTransformForScale:self.currentScale] alpha:1];
    NSLog(@"[MeiFlow] small-window fullscreen stage=target-v379 bundle=%@ turn=%.2f scale=%.2f rotation=%.2f center=(%.0f,%.0f) portraitLandscapeCard=%d frontLandscape=%ld lastSourceRotation=%.2f",
          self.geometryBundleIdentifier ?: @"", [self portraitLandscapeFullscreenTurn], target.scale, target.rotation,
          target.centerX, target.centerY, self.portraitLandscapeCardActive,
          (long)MFLastLandscapeMainDisplayInterfaceOrientation(), self.lastLandscapeSourceRotation);
    self.fullscreenCanvasYielded=NO;
    self.liveFullscreenPresentation=YES;self.fullscreenDisplayBounds=self.overlayWindow.screen.coordinateSpace.bounds;
    [self relinquishLightweightSystemInputOwnership];[self setPrimaryInteractionRegionsHidden:YES];
    self.quickSessionDockView.hidden=YES;
    self.fullscreenChromeActive=YES;
    if ([self continueWhiteBarTransitionToPose:target completion:completion]) return YES;
    source=[self interruptVisualTransition];
    [self ensureVisualTransition];[self.visualTransition beginFromPose:source toPose:target];
    [self.visualTransition settleToProgress:1 duration:MFShellAnimationDuration(MF_SMALL_WINDOW_MOTION_EXPAND_DURATION) completion:completion];
    return YES;
}

- (void)performWorkspaceVisualTransfer:(dispatch_block_t)transfer {
    NSAssert(NSThread.isMainThread,@"Workspace visual transfer must be serialized on main.");
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    @try { if (transfer) transfer(); }
    @finally { [CATransaction commit]; }
}

- (BOOL)yieldEmptyFullscreenCanvasToNativeTarget {
    if (!NSThread.isMainThread || !self.liveFullscreenPresentation || self.fullscreenCanvasYielded) return NO;
    self.fullscreenCanvasYielded=YES;
    [self applySystemSwitcherVisualOcclusion];
    // SpringBoard's canvas is structurally ready; give it frames to draw.
    [[MFFullscreenHandoffCurtain sharedCurtain] lowerAfterDelay:0.08 reason:@"canvas-yielded"];
    [self setPrimaryInteractionRegionsHidden:YES];
    return YES;
}

- (void)observeFullscreenVisualTransferUntil:(NSTimeInterval)uptimeDeadline evaluate:(BOOL (^)(void))evaluate {
    [self.fullscreenTransferMonitor invalidate];
    self.fullscreenTransferMonitor = [[MFWorkspaceVisualTransferMonitor alloc]
        initWithDeadline:uptimeDeadline evaluate:evaluate];
}

- (BOOL)fullscreenVisualReady {
    if(!self.liveFullscreenPresentation||self.visualTransition.active)return NO;
    // The native content may letterbox in the final workspace. Compare the
    // actual pose to its aspect-fit target, not both content edges to the screen.
    MFSmallWindowTransitionPose current = [self currentVisiblePose];
    MFSmallWindowTransitionPose target = [self fullscreenTargetPose];
    return MFSmallWindowTransitionPoseMatches(current, target);

}

- (void)restoreLiveLightweightAfterFullscreenFailureWithCompletion:(dispatch_block_t)completion {
    [self.fullscreenTransferMonitor invalidate];
    self.fullscreenTransferMonitor = nil;
    self.fullscreenCanvasYielded=NO;
    [[MFFullscreenHandoffCurtain sharedCurtain] dropWithReason:@"fullscreen-live-recovery"];
    if (self.overlayWindow && !self.systemSwitcherVisuallyOccluded) {
        self.overlayWindow.alpha=1;
        self.overlayWindow.userInteractionEnabled=YES;
    }
    MFSmallWindowTransitionPose current=[self interruptVisualTransition];
    MFSmallWindowTransitionPose target=self.fullscreenReturnPose;
    self.liveFullscreenPresentation=NO;
    target.cornerRadius=MF_SMALL_WINDOW_CONTENT_CORNER_RADIUS;
    [self ensureVisualTransition];
    if(![self.visualTransition beginFromPose:current toPose:target]){if(completion)completion();return;}
    [self.visualTransition settleToProgress:1 duration:MFShellAnimationDuration(MF_SMALL_WINDOW_MOTION_EXPAND_DURATION) completion:^{
        [self reconcileDisplayWorkspaceForReason:@"fullscreen-live-recovery"];
        [self updateInteractionRegions];if(completion)completion();
    }];
}

- (MFSmallWindowPresentationGeometry)currentPresentationGeometryForDisplayBounds:
        (CGRect)displayBounds nativeContentSize:(CGSize)nativeContentSize {
    CGRect safeBounds = displayBounds;
    if (CGRectGetWidth(displayBounds) < CGRectGetHeight(displayBounds) &&
        self.overlayWindow != nil) {
        UIEdgeInsets safeInsets = self.overlayWindow.safeAreaInsets;
        safeBounds = UIEdgeInsetsInsetRect(displayBounds, safeInsets);
    }
    BOOL usesPortraitLandscapeMiniProfile =
        CGRectGetWidth(displayBounds) < CGRectGetHeight(displayBounds) &&
        nativeContentSize.width > nativeContentSize.height;
    NSString *miniCenterYComponent = CGRectGetWidth(displayBounds) > CGRectGetHeight(displayBounds)
        ? MFShellLandscapeGeometryComponent(@"MiniCenterYRatio", nativeContentSize) : usesPortraitLandscapeMiniProfile
        ? @"LandscapeMiniCenterYRatio" : @"MiniCenterYRatio";
    return MFSmallWindowCalculatePresentationGeometry(
        (MFSmallWindowGeometryRect){
            displayBounds.origin.x,
            displayBounds.origin.y,
            displayBounds.size.width,
            displayBounds.size.height
        },
        (MFSmallWindowGeometryRect){
            safeBounds.origin.x,
            safeBounds.origin.y,
            safeBounds.size.width,
            safeBounds.size.height
        },
        (MFSmallWindowGeometrySize){
            nativeContentSize.width,
            nativeContentSize.height
        },
        MFSmallWindowGlobalGeometryPreferenceCGFloat(
            @"Scale", self.geometryBundleIdentifier, 1.0),
        MFSmallWindowGlobalGeometryPreferenceCGFloat(
            @"CenterXRatio", self.geometryBundleIdentifier, 0.50),
        MFSmallWindowGlobalGeometryPreferenceCGFloat(
            @"CenterYRatio", self.geometryBundleIdentifier, 0.50),
        MFSmallWindowGlobalGeometryPreferenceCGFloat(
            miniCenterYComponent, self.geometryBundleIdentifier, -1.0));
}

- (CGPoint)overlayPointForPhysicalPoint:(MFSmallWindowGeometryPoint)point {
    UIView *root = self.overlayWindow.rootViewController.view;
    UIScreen *screen = self.overlayWindow.screen ?: UIScreen.mainScreen;
    if (root == nil || self.overlayWindow == nil) {
        return CGPointMake(point.x, point.y);
    }
    return [root convertPoint:CGPointMake(point.x, point.y)
          fromCoordinateSpace:screen.coordinateSpace];
}

- (CGFloat)physicalMiniCenterYRatio {
    UIView *root = self.overlayWindow.rootViewController.view;
    UIScreen *screen = self.overlayWindow.screen ?: UIScreen.mainScreen;
    CGRect displayBounds = screen.coordinateSpace.bounds;
    if (root == nil || CGRectGetHeight(displayBounds) <= 0.0) {
        return -1.0;
    }
    CGPoint physical = [root convertPoint:self.compactCenter
                        toCoordinateSpace:screen.coordinateSpace];
    return MFClamp(
        (physical.y - CGRectGetMinY(displayBounds)) /
            CGRectGetHeight(displayBounds),
        0.0,
        1.0);
}

static CGRect MFCGRectFromInteractionRect(MFSmallWindowInteractionRect rect) {
    return CGRectMake((CGFloat)rect.x,
                      (CGFloat)rect.y,
                      (CGFloat)rect.width,
                      (CGFloat)rect.height);
}

static NSString *MFSmallWindowPresentationModeName(
    MFSmallWindowShellPresentationMode mode
) {
    switch (mode) {
        case MFSmallWindowShellPresentationModeDetached:
            return @"detached";
        case MFSmallWindowShellPresentationModeStaged:
            return @"staged";
        case MFSmallWindowShellPresentationModeLightweight:
            return @"lightweight";
        case MFSmallWindowShellPresentationModeMini:
            return @"mini";
        case MFSmallWindowShellPresentationModeEdgeHidden:
            return @"edge-hidden";
        case MFSmallWindowShellPresentationModeTransition:
            return @"transition";
        case MFSmallWindowShellPresentationModeFrozenHandoff:
            return @"frozen-handoff";
    }
    return @"detached";
}

static NSString *MFSmallWindowInputContractName(
    MFSmallWindowShellInputContract contract
) {
    switch (contract) {
        case MFSmallWindowShellInputContractNone:
            return @"none";
        case MFSmallWindowShellInputContractLightweightClientAndShell:
            return @"lightweight-client-and-shell";
        case MFSmallWindowShellInputContractMiniShield:
            return @"mini-system-global-owner";
        case MFSmallWindowShellInputContractEdgeCapsule:
            return @"edge-capsule";
        case MFSmallWindowShellInputContractTransitionShield:
            return @"transition-shield";
        case MFSmallWindowShellInputContractPassThrough:
            return @"pass-through";
    }
    return @"none";
}

- (MFSmallWindowShellPresentationMode)presentationMode {
    if (self.overlayWindow == nil || self.shellView == nil) {
        return MFSmallWindowShellPresentationModeDetached;
    }
    if (self.clientSurfaceFrozen) {
        return MFSmallWindowShellPresentationModeFrozenHandoff;
    }
    if (self.edgeHidden) {
        return MFSmallWindowShellPresentationModeEdgeHidden;
    }
    if (self.compact) {
        return MFSmallWindowShellPresentationModeMini;
    }
    if (!self.hostRevealed) {
        return MFSmallWindowShellPresentationModeStaged;
    }
    return MFSmallWindowShellPresentationModeLightweight;
}

- (MFSmallWindowShellInputContract)inputContract {
    return [MFSmallWindowShellInputContractPolicy
        inputContractForPresentationMode:self.presentationMode
        nativeStartupVisible:self.nativeStartupContentView != nil
        liveDismissalStarted:self.liveDismissalStarted];
}

// Restored from Mini by a tap, the card grows for a moment before the client
// takes touches: the restoring tap must not land in the App, nor a second one
// on a card that is still moving.
- (BOOL)clientInputSettling {
    return self.clientInputSettleGeneration != 0 &&
        self.clientInputSettleGeneration == self.presentationTransitionGeneration &&
        self.presentationMode == MFSmallWindowShellPresentationModeLightweight;
}

- (void)finishClientInputSettleForGeneration:(NSUInteger)generation reason:(NSString *)reason {
    if (generation == 0 || self.clientInputSettleGeneration != generation) return;
    self.clientInputSettleGeneration = 0;
    if (self.presentationTransitionGeneration != generation) return;
    [self updateInteractionRegions];
    [self emitInteractionEvent:@"lightweight-client-input-settled" details:@{
        @"reason": reason ?: @"",
        @"settleMs": @((CACurrentMediaTime() - self.clientInputSettleBeganAt) * 1000.0),
        @"hostInteractionEnabled": @(self.hostView.userInteractionEnabled)
    }];
}

- (NSDictionary<NSString *, id> *)inputContractDiagnosticSnapshot {
    MFSmallWindowShellInputContract contract = self.inputContract;
    BOOL hostInteractionEnabled = self.hostView != nil &&
        self.hostView.userInteractionEnabled;
    BOOL shellInteractionEnabled = self.shellView != nil &&
        self.shellView.userInteractionEnabled;
    BOOL miniSystemOwnerArmed =
        self.miniSystemGestureRecognizer != nil &&
        [self.miniSystemGestureRecognizer
            isArmedForTargetIdentity:self.miniSystemTargetIdentity ?: @""
                           generation:self.miniSystemTargetGeneration];
    BOOL edgeCapsuleReady = self.edgeHiddenControl != nil &&
        !self.edgeHiddenControl.hidden &&
        self.edgeHiddenControl.userInteractionEnabled;
    BOOL edgeCapsuleOwnsCenterHit = NO;
    if (edgeCapsuleReady) {
        UIView *root = self.overlayWindow.rootViewController.view;
        CGPoint center = CGPointMake(
            CGRectGetMidX(self.edgeHiddenControl.bounds),
            CGRectGetMidY(self.edgeHiddenControl.bounds));
        CGPoint point = [self.edgeHiddenControl convertPoint:center toView:root];
        UIView *hitView = [self.overlayWindow hitTest:point withEvent:nil];
        edgeCapsuleOwnsCenterHit = hitView == self.edgeHiddenControl ||
            [hitView isDescendantOfView:self.edgeHiddenControl];
    }
    BOOL lightweightSystemOwnerArmed = self.lightweightSystemGestureRecognizer != nil &&
        [self.lightweightSystemGestureRecognizer isArmedForTargetIdentity:
            self.lightweightSystemTargetIdentity ?: @"" generation:self.lightweightSystemTargetGeneration];
    BOOL bottomIndicatorDoubleTapArmed = lightweightSystemOwnerArmed;
    CGRect bottomIndicatorDoubleTapLocalHitFrame =
        [self bottomIndicatorDoubleTapLocalHitFrame];
    CGRect bottomIndicatorDoubleTapHitFrame =
        [self bottomIndicatorDoubleTapHitFrame];
    CGRect contentVisualFrame = self.contentCardView == nil ? CGRectNull :
        [self.contentCardView convertRect:self.contentCardView.bounds
                                   toView:self.overlayWindow];
    CGRect contentLocalFrame = self.contentCardView == nil ? CGRectNull :
        [self.contentCardView convertRect:self.contentCardView.bounds
                                   toView:self.shellView];
    // Author both visible chrome and input in the same untransformed shell
    // space; display conversion happens only after the edge is resolved.
    BOOL bottomIndicatorDoubleTapStaysOutsideContent =
        !CGRectIsNull(bottomIndicatorDoubleTapLocalHitFrame) &&
        !CGRectIsEmpty(bottomIndicatorDoubleTapLocalHitFrame) &&
        !CGRectIsNull(contentLocalFrame) &&
        (self.whiteBarOnRight ?
            CGRectGetMinX(bottomIndicatorDoubleTapLocalHitFrame) >= CGRectGetMaxX(contentLocalFrame)-0.5 :
            CGRectGetMinY(bottomIndicatorDoubleTapLocalHitFrame) >= CGRectGetMaxY(contentLocalFrame)-0.5);
    BOOL outsideTouchPassesThrough = NO;
    NSUInteger outsideCandidateCount = 0;
    NSUInteger ownedInteractionCandidateCount = 0;
    NSString *outsideFailurePoint = @"";
    NSString *outsideFailureHitClass = @"";
    if (self.overlayWindow != nil && self.shellView != nil) {
        CGRect bounds = self.overlayWindow.bounds;
        CGFloat minX = CGRectGetMinX(bounds) + 2.0;
        CGFloat midX = CGRectGetMidX(bounds);
        CGFloat maxX = CGRectGetMaxX(bounds) - 2.0;
        CGFloat minY = CGRectGetMinY(bounds) + 2.0;
        CGFloat midY = CGRectGetMidY(bounds);
        CGFloat maxY = CGRectGetMaxY(bounds) - 2.0;
        NSArray<NSValue *> *candidates = @[
            [NSValue valueWithCGPoint:CGPointMake(minX, minY)],
            [NSValue valueWithCGPoint:CGPointMake(midX, minY)],
            [NSValue valueWithCGPoint:CGPointMake(maxX, minY)],
            [NSValue valueWithCGPoint:CGPointMake(minX, midY)],
            [NSValue valueWithCGPoint:CGPointMake(maxX, midY)],
            [NSValue valueWithCGPoint:CGPointMake(minX, maxY)],
            [NSValue valueWithCGPoint:CGPointMake(midX, maxY)],
            [NSValue valueWithCGPoint:CGPointMake(maxX, maxY)]
        ];
        outsideTouchPassesThrough = YES;
        for (NSValue *candidateValue in candidates) {
            CGPoint candidate = candidateValue.CGPointValue;
            CGPoint chromePoint = [self.overlayWindow.rootViewController.view
                convertPoint:candidate fromView:self.overlayWindow];
            BOOL primaryChromeOwnsPoint =
                (self.topInteractionView != nil &&
                 !self.topInteractionView.hidden &&
                 self.topInteractionView.userInteractionEnabled &&
                 CGRectContainsPoint(self.topInteractionView.frame,
                                     chromePoint)) ||
                (self.bottomLeftResizeGesture.enabled &&
                 ((self.bottomLeftResizeInteractionView != nil &&
                   !self.bottomLeftResizeInteractionView.hidden &&
                   CGRectContainsPoint(
                       self.bottomLeftResizeInteractionView.frame,
                       chromePoint)) ||
                  (self.bottomLeftResizeHorizontalInteractionView != nil &&
                   !self.bottomLeftResizeHorizontalInteractionView.hidden &&
                   CGRectContainsPoint(
                       self.bottomLeftResizeHorizontalInteractionView.frame,
                       chromePoint)))) ||
                (self.bottomRightResizeGesture.enabled &&
                 ((self.bottomRightResizeInteractionView != nil &&
                   !self.bottomRightResizeInteractionView.hidden &&
                   CGRectContainsPoint(
                       self.bottomRightResizeInteractionView.frame,
                       chromePoint)) ||
                  (self.bottomRightResizeHorizontalInteractionView != nil &&
                   !self.bottomRightResizeHorizontalInteractionView.hidden &&
                   CGRectContainsPoint(
                       self.bottomRightResizeHorizontalInteractionView.frame,
                       chromePoint)))) ||
                (lightweightSystemOwnerArmed &&
                 !CGRectIsNull(bottomIndicatorDoubleTapHitFrame) &&
                 CGRectContainsPoint(bottomIndicatorDoubleTapHitFrame,
                                     candidate)) ||
                (self.edgeHiddenControl != nil &&
                 !self.edgeHiddenControl.hidden &&
                 self.edgeHiddenControl.userInteractionEnabled &&
                 CGRectContainsPoint(self.edgeHiddenControl.frame,
                                     chromePoint));
            if (CGRectContainsPoint(self.shellView.frame, chromePoint) ||
                [self quickSessionDockOwnsPointInOverlay:candidate] ||
                primaryChromeOwnsPoint) {
                if (primaryChromeOwnsPoint) {
                    ownedInteractionCandidateCount += 1;
                }
                continue;
            }
            outsideCandidateCount += 1;
            UIView *hitView = [self.overlayWindow hitTest:candidate
                                                 withEvent:nil];
            if (hitView != nil) {
                outsideTouchPassesThrough = NO;
                outsideFailurePoint = NSStringFromCGPoint(candidate);
                outsideFailureHitClass = NSStringFromClass(hitView.class);
                break;
            }
        }
        outsideTouchPassesThrough = outsideTouchPassesThrough &&
            outsideCandidateCount > 0;
    }
    BOOL windowsNeverMadeKey = !self.overlayWindow.isKeyWindow;
    BOOL switcherOcclusionApplied =
        self.systemSwitcherVisuallyOccluded &&
        self.overlayWindow != nil && !self.overlayWindow.hidden &&
        self.overlayWindow.alpha <= 0.01 &&
        !self.overlayWindow.userInteractionEnabled;
    BOOL normalWindowDeliveryReady = self.overlayWindow != nil &&
        !self.overlayWindow.hidden && self.overlayWindow.alpha > 0.01 &&
        self.overlayWindow.userInteractionEnabled;
    BOOL windowVisualContractSatisfied = self.overlayWindow == nil ? YES :
        (self.systemSwitcherVisuallyOccluded ?
            switcherOcclusionApplied : normalWindowDeliveryReady);
    MFSmallWindowShellInputFacts *inputFacts =
        [[MFSmallWindowShellInputFacts alloc]
            initWithContract:contract
            hostRevealed:self.hostRevealed
            hostInteractionEnabled:hostInteractionEnabled
            shellInteractionEnabled:shellInteractionEnabled
            miniTargetEmpty:self.miniSystemTargetIdentity.length == 0
            miniSystemOwnerArmed:miniSystemOwnerArmed
            edgeCapsuleReady:edgeCapsuleReady
            edgeCapsuleOwnsCenterHit:edgeCapsuleOwnsCenterHit
            bottomDoubleTapArmed:bottomIndicatorDoubleTapArmed &&
                lightweightSystemOwnerArmed
            bottomDoubleTapOutsideContent:
                bottomIndicatorDoubleTapStaysOutsideContent
            outsideTouchPassesThrough:outsideTouchPassesThrough
            windowsNeverMadeKey:windowsNeverMadeKey
            switcherVisuallyOccluded:self.systemSwitcherVisuallyOccluded
            windowVisualContractSatisfied:windowVisualContractSatisfied
            clientInputSettling:self.clientInputSettling];
    MFSmallWindowShellInputContractEvaluation *inputEvaluation =
        [MFSmallWindowShellInputContractPolicy evaluateFacts:inputFacts];
    // EdgeHidden preserves the occlusion exception from the old inline gate:
    // self.systemSwitcherVisuallyOccluded || edgeCapsuleOwnsCenterHit is
    // evaluated by the pure policy after UIKit facts are sampled here.
    BOOL satisfied = inputEvaluation.satisfied;
    return @{
        @"contract": MFSmallWindowInputContractName(contract),
        @"contractValue": @(contract),
        @"hostRevealed": @(self.hostRevealed),
        @"hostInteractionEnabled": @(hostInteractionEnabled),
        @"shellInteractionEnabled": @(shellInteractionEnabled),
        @"clientInputSettling": @(self.clientInputSettling),
        @"miniTargetEmpty": @(self.miniSystemTargetIdentity.length == 0),
        @"miniSystemOwnerArmed": @(miniSystemOwnerArmed),
        @"edgeCapsuleReady": @(edgeCapsuleReady),
        @"edgeCapsuleOwnsCenterHit": @(edgeCapsuleOwnsCenterHit),
        @"bottomDoubleTapArmed": @(bottomIndicatorDoubleTapArmed),
        @"bottomDoubleTapBelowContent": @(
            bottomIndicatorDoubleTapStaysOutsideContent),
        @"bottomDoubleTapOutsideContent": @(
            bottomIndicatorDoubleTapStaysOutsideContent),
        @"bottomDoubleTapGeometrySpace": @"shell-local-then-overlay",
        @"bottomDoubleTapPhysicalEdge": self.whiteBarOnRight ?
            @"right" : @"bottom",
        @"bottomDoubleTapLocalHitFrame": NSStringFromCGRect(
            bottomIndicatorDoubleTapLocalHitFrame),
        @"bottomDoubleTapHitFrame": NSStringFromCGRect(
            bottomIndicatorDoubleTapHitFrame),
        @"contentVisualFrame": CGRectIsNull(contentVisualFrame) ? @"" :
            NSStringFromCGRect(contentVisualFrame),
        @"outsideTouchPassesThrough": @(outsideTouchPassesThrough),
        @"outsideTouchConsumedBySystemOwner": @(lightweightSystemOwnerArmed),
        @"lightweightSystemRegistration": self.lightweightSystemRegistrationDetails ?: @{},
        @"outsideCandidateCount": @(outsideCandidateCount),
        @"ownedInteractionCandidateCount": @(
            ownedInteractionCandidateCount),
        @"outsideFailurePoint": outsideFailurePoint,
        @"outsideFailureHitClass": outsideFailureHitClass,
        @"windowsNeverMadeKey": @(windowsNeverMadeKey),
        @"switcherOccluded": @(self.systemSwitcherVisuallyOccluded),
        @"switcherOcclusionApplied": @(switcherOcclusionApplied),
        @"normalWindowDeliveryReady": @(normalWindowDeliveryReady),
        @"windowVisualContractSatisfied": @(
            windowVisualContractSatisfied),
        @"failureMask": @(inputEvaluation.failureMask),
        @"overlayHidden": @(self.overlayWindow == nil ? YES :
            self.overlayWindow.hidden),
        @"overlayAlpha": @(self.overlayWindow == nil ? -1.0 :
            self.overlayWindow.alpha),
        @"overlayInteractionEnabled": @(self.overlayWindow != nil &&
            self.overlayWindow.userInteractionEnabled),
        @"satisfied": @(satisfied)
    };
}

- (BOOL)inputContractSatisfied {
    return [[self inputContractDiagnosticSnapshot][@"satisfied"] boolValue];
}

- (void)applySystemSwitcherVisualOcclusion {
    if (self.overlayWindow == nil) {
        return;
    }
    if (self.fullscreenCanvasYielded) {
        self.overlayWindow.alpha=0;
        self.overlayWindow.userInteractionEnabled=NO;
        return;
    }
    if (self.systemSwitcherVisuallyOccluded) {
        if (!self.switcherOcclusionWindowStateCaptured) {
            self.switcherOcclusionSavedWindowAlpha = self.overlayWindow.alpha;
            self.switcherOcclusionSavedWindowInteractionEnabled =
                self.overlayWindow.userInteractionEnabled;
            self.switcherOcclusionWindowStateCaptured = YES;
        }
        self.overlayWindow.alpha = 0.0;
        self.overlayWindow.userInteractionEnabled = NO;
        return;
    }
    if (!self.switcherOcclusionWindowStateCaptured) {
        return;
    }
    self.overlayWindow.alpha = self.switcherOcclusionSavedWindowAlpha;
    self.overlayWindow.userInteractionEnabled =
        self.switcherOcclusionSavedWindowInteractionEnabled;
    self.switcherOcclusionWindowStateCaptured = NO;
}

- (void)setSystemSwitcherVisuallyOccluded:(BOOL)occluded
                                   reason:(NSString *)reason {
    NSAssert([NSThread isMainThread],
             @"AppSwitcher visual occlusion must run on the main thread.");
    BOOL changed = self.systemSwitcherVisuallyOccluded != occluded;
    if (occluded) [self clearNotificationFailureMessage];
    self.systemSwitcherVisuallyOccluded = occluded;
    [self applySystemSwitcherVisualOcclusion];
    [self updateQuickSessionDockVisibilityAndLayout];
    if (self.overlayWindow == nil) {
        return;
    }
    [self emitInteractionEvent:(occluded ?
        @"switcher-visual-occlusion-applied" :
        @"switcher-visual-occlusion-cleared")
                       details:@{
        @"reason": reason ?: @"unspecified",
        @"changed": @(changed),
        @"overlayToken": MFSmallWindowSurfaceObjectToken(self.overlayWindow),
        @"overlayHidden": @(self.overlayWindow.hidden),
        @"overlayAlpha": @(self.overlayWindow.alpha),
        @"overlayInteractionEnabled": @(
            self.overlayWindow.userInteractionEnabled),
        @"presentationMode": MFSmallWindowPresentationModeName(
            self.presentationMode),
        @"presentationTransitionGeneration": @(
            self.presentationTransitionGeneration),
        @"shellFrame": self.shellView == nil ? @"" :
            NSStringFromCGRect(self.shellView.frame),
        @"miniTargetIdentity": self.miniSystemTargetIdentity ?: @"",
        @"miniTargetGeneration": @(self.miniSystemTargetGeneration)
    }];
}

- (void)updateCompactInputControlFrame {
    // Kept as the existing animation call-site helper. The system recognizer
    // evaluates the current presentation-layer frame through this publication;
    // no UIKit input window or shield exists anymore.
    [self updateMiniSystemInputPublication];
}

- (void)updateInputOwnership {
    MFSmallWindowShellInputContract contract = self.inputContract;
    BOOL lightweightInput = contract ==
        MFSmallWindowShellInputContractLightweightClientAndShell;

    self.hostView.userInteractionEnabled = lightweightInput && !self.clientInputSettling;
    self.shellView.userInteractionEnabled = lightweightInput;
    [self installClientTouchObserver];
    [self updateMiniSystemInputPublication];
    [self updateLightweightSystemInputPublication];
}

- (void)beginRoleInputTransition {
    self.roleInputPublicationDepth += 1;
    if (self.roleInputPublicationDepth != 1) return;
    [self relinquishMiniSystemInputOwnership];
    [self relinquishLightweightSystemInputOwnership];
    [self emitInteractionEvent:@"role-input-publication-paused" details:@{
        @"bundleIdentifier": self.geometryBundleIdentifier ?: @""
    }];
}

- (void)endRoleInputTransition {
    if (self.roleInputPublicationDepth == 0) return;
    self.roleInputPublicationDepth -= 1;
    if (self.roleInputPublicationDepth != 0) return;
    [self updateInteractionRegions];
    [self emitInteractionEvent:@"role-input-publication-committed" details:@{
        @"bundleIdentifier": self.geometryBundleIdentifier ?: @""
    }];
}

- (void)setQuickSessionDockTransitionActive:(BOOL)transitionActive {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            self.quickSessionDockTransitionActive = transitionActive;
        });
        return;
    }
    BOOL transitionWasActive = _quickSessionDockTransitionActive;
    if (transitionWasActive == transitionActive) {
        return;
    }
    _quickSessionDockTransitionActive = transitionActive;
    if (MFSmallWindowShouldReplayDeferredDisplayWorkspaceReflow(
            transitionWasActive,
            transitionActive,
            self.displayWorkspaceReflowPending)) {
        [self reconcileDisplayWorkspaceForReason:
            @"transition-deferral-cleared"];
    }
    [self updateQuickSessionDockVisibilityAndLayout];
}

- (void)applyQuickSessionDockSnapshot:
            (MFQuickSessionDockSnapshot *)snapshot
                               animated:(BOOL)animated {
    if (![NSThread isMainThread]) {
        MFQuickSessionDockSnapshot *snapshotCopy = [snapshot copy];
        dispatch_async(dispatch_get_main_queue(), ^{
            [self applyQuickSessionDockSnapshot:snapshotCopy
                                       animated:animated];
        });
        return;
    }
    self.quickSessionDockSnapshot = [snapshot copy];
    if ([self quickSessionDockSnapshotApplyMustWait]) {
        self.quickSessionDockSnapshotApplyPending = YES;
        [self updateQuickSessionDockVisibilityAndLayout];
        return;
    }
    self.quickSessionDockSnapshotApplyPending = NO;
    [self.quickSessionDockView applySnapshot:self.quickSessionDockSnapshot
                                    animated:animated];
    [self reconcileQuickSessionDockJointEnvelopeAnimated:animated];
    [self updateQuickSessionDockVisibilityAndLayout];
    NSLog(@"[MeiFlow] quick-session-dock event=presentation-applied revision=%llu items=%lu renderable=%lu visible=%d hostRevealed=%d compact=%d edgeHidden=%d clientSurfaceFrozen=%d transitionActive=%d bottomGestureActive=%d switcherOccluded=%d shellHidden=%d identityLogged=0 avatarBytesLogged=0",
          (unsigned long long)self.quickSessionDockSnapshot.revision,
          (unsigned long)self.quickSessionDockSnapshot.items.count,
          (unsigned long)self.quickSessionDockView.renderableItemCount,
          self.quickSessionDockView != nil &&
              !self.quickSessionDockView.hidden,
          self.hostRevealed,
          self.compact,
          self.edgeHidden,
          self.clientSurfaceFrozen,
          self.quickSessionDockTransitionActive,
          (self.lightweightSystemGestureRecognizer.latchedRegion == MFSmallWindowInputRegionWhiteBar && MFGestureRecognizerIsInActiveTransition(self.lightweightSystemGestureRecognizer)),
          self.systemSwitcherVisuallyOccluded,
          self.shellView.hidden);
}

+ (void)announceNotificationWindowFailure {
    if (!NSThread.isMainThread) return;
    UINotificationFeedbackGenerator *feedback = [UINotificationFeedbackGenerator new];
    [feedback notificationOccurred:UINotificationFeedbackTypeError];
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification,
        @"暂时无法打开小窗，请重新打开这条消息重试。");
}

- (void)clearNotificationFailureMessage {
    [self.notificationFailureLabel removeFromSuperview];
    self.notificationFailureLabel = nil;
}

- (void)presentNotificationConversationFailure {
    // On the App's own card: a landscape display shows a portrait App with the
    // drag chrome to the card's right, so the shell is wider than the card.
    UIView *card = self.contentCardView;
    if (!NSThread.isMainThread ||
        self.presentationMode != MFSmallWindowShellPresentationModeLightweight ||
        self.systemSwitcherVisuallyOccluded || self.overlayWindow.hidden ||
        self.shellView.hidden || self.shellView.alpha <= 0.01 ||
        card == nil || card.superview != self.shellView ||
        CGRectGetWidth(card.bounds) < 64.0) return;
    [self clearNotificationFailureMessage];
    NSString *message = @"已打开应用，暂未定位到会话。\n请重新打开这条消息重试。";
    UILabel *label = [[UILabel alloc] initWithFrame:CGRectMake(16.0, 16.0,
        CGRectGetWidth(card.bounds) - 32.0, 76.0)];
    label.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    label.userInteractionEnabled = NO;
    label.numberOfLines = 3;
    label.textAlignment = NSTextAlignmentCenter;
    label.font = [UIFont systemFontOfSize:17.0 weight:UIFontWeightMedium];
    label.textColor = UIColor.whiteColor;
    label.backgroundColor = [UIColor.blackColor colorWithAlphaComponent:0.86];
    label.layer.cornerRadius = 12.0;
    label.layer.masksToBounds = YES;
    label.text = message;
    self.notificationFailureLabel = label;
    [card addSubview:label];
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, message);
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(4.0 * NSEC_PER_SEC)),
        dispatch_get_main_queue(), ^{
            if (weakSelf.notificationFailureLabel == label)
                [weakSelf clearNotificationFailureMessage];
        });
}

- (BOOL)isQuickSessionDockInteractionAvailable {
    return [self shouldShowQuickSessionDock] && !self.overlayWindow.hidden &&
        self.overlayWindow.alpha > 0.01 && !self.quickSessionDockView.hidden &&
        self.quickSessionDockView.userInteractionEnabled &&
        self.quickSessionDockView.superview != nil;
}

- (void)prepareForUserConversationSelection {
    [self clearNotificationFailureMessage];
    [self emitInteractionEvent:@"dock-user-conversation-selection" details:@{}];
}

- (void)presentQuickSessionBlacklistConfirmationForHandle:
            (NSString *)opaqueHandle {
    if (!NSThread.isMainThread || opaqueHandle.length == 0) {
        return;
    }
    UIViewController *rootController = self.overlayWindow.rootViewController;
    if (rootController == nil || rootController.presentedViewController != nil ||
        self.quickSessionBlacklistRequestHandler == nil) {
        return;
    }
    void (^requestHandler)(NSString *) = [self.quickSessionBlacklistRequestHandler copy];
    UIAlertController *alert = [UIAlertController
        alertControllerWithTitle:@"隐藏这个会话头像？"
                         message:@"确认后该会话不会再出现在头像 Dock；可在魅流设置的“会话黑名单”中恢复。"
                  preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消"
                                             style:UIAlertActionStyleCancel
                                           handler:nil]];
    NSString *handle = [opaqueHandle copy];
    [alert addAction:[UIAlertAction actionWithTitle:@"加入黑名单"
                                             style:UIAlertActionStyleDestructive
                                           handler:^(__unused UIAlertAction *action) {
        if (requestHandler != nil) {
            requestHandler(handle);
        }
    }]];
    [rootController presentViewController:alert animated:YES completion:nil];
    [self alignPresentedControllerWithDisplay:alert];
}

// 461 keeps the overlay window portrait-locked, and UIKit lays a controller
// presented from its root out in the window's space: on a landscape display
// the Dock's blacklist confirmation stood 90° off (user report, 2026-12-15).
// Its presentation container takes the display basis and the display size,
// like the shell; UIKit lays the dimming view and the alert out inside it.
- (void)alignPresentedControllerWithDisplay:(UIViewController *)controller {
    [self alignPresentedControllerWithDisplayForReason:@"presentation-began"];
    __weak typeof(self) weakSelf = self;
    [controller.transitionCoordinator animateAlongsideTransition:
        ^(__unused id<UIViewControllerTransitionCoordinatorContext> context) {
            [weakSelf alignPresentedControllerWithDisplayForReason:@"presentation-animating"];
        } completion:^(__unused id<UIViewControllerTransitionCoordinatorContext> context) {
            [weakSelf alignPresentedControllerWithDisplayForReason:@"presentation-completed"];
        }];
}

- (void)alignPresentedControllerWithDisplayForReason:(NSString *)reason {
    UIView *root = self.overlayWindow.rootViewController.view;
    UIViewController *presented =
        self.overlayWindow.rootViewController.presentedViewController;
    if (presented == nil || root == nil) {
        return;
    }
    UIView *container = presented.presentationController.containerView;
    UIScreen *screen = self.overlayWindow.screen ?: UIScreen.mainScreen;
    CGAffineTransform basis = CGAffineTransformIdentity;
    if (container.superview == nil || container.window != self.overlayWindow ||
        !MFSmallWindowResolveDisplayTransformForView(root, screen, &basis, NULL)) {
        return;
    }
    CGRect displayBounds = screen.coordinateSpace.bounds;
    CGPoint center = [container.superview
        convertPoint:CGPointMake(CGRectGetMidX(displayBounds),
                                 CGRectGetMidY(displayBounds))
        fromCoordinateSpace:screen.coordinateSpace];
    CGAffineTransform current = container.transform;
    if (MFSmallWindowRotationBasisAgrees(current.a, current.b, current.c, current.d,
                                         basis.a, basis.b, basis.c, basis.d) &&
        fabs(CGRectGetWidth(container.bounds) - CGRectGetWidth(displayBounds)) <= 0.5 &&
        fabs(CGRectGetHeight(container.bounds) - CGRectGetHeight(displayBounds)) <= 0.5 &&
        hypot(container.center.x - center.x, container.center.y - center.y) <= 0.5) {
        return;
    }
    [UIView performWithoutAnimation:^{
        container.transform = basis;
        container.bounds = (CGRect){CGPointZero, displayBounds.size};
        container.center = center;
    }];
    UIView *presentedView = presented.viewIfLoaded;
    CGPoint presentedXAxis = presentedView.window == nil ? CGPointZero :
        MFSmallWindowPhysicalVectorForView(presentedView, CGPointMake(1.0, 0.0));
    [self emitInteractionEvent:@"presented-controller-display-aligned" details:@{
        @"reason": reason ?: @"",
        @"presentedClass": NSStringFromClass(presented.class),
        @"containerClass": NSStringFromClass(container.class),
        @"displayBounds": NSStringFromCGRect(displayBounds),
        @"containerDisplayFrame": NSStringFromCGRect(
            [container convertRect:container.bounds
                 toCoordinateSpace:screen.coordinateSpace]),
        @"containerTransform": NSStringFromCGAffineTransform(basis),
        @"previousContainerTransform": NSStringFromCGAffineTransform(current),
        @"presentedXAxisInDisplay": NSStringFromCGPoint(presentedXAxis)
    }];
}

- (void)setLauncherAppSelectionExpanded:(BOOL)expanded {
    if (_launcherAppSelectionExpanded == expanded) return;
    _launcherAppSelectionExpanded = expanded;
    [self updateQuickSessionDockVisibilityAndLayout];
}

- (BOOL)shouldShowQuickSessionDock {
    return !(self.landscapeWorkspaceActive && self.launcherAppSelectionExpanded) &&
        self.quickSessionDockView != nil &&
        self.quickSessionDockView.hasRenderableItems &&
        self.overlayWindow != nil && self.shellView != nil &&
        self.hostRevealed && !self.compact && !self.edgeHidden &&
        !self.clientSurfaceFrozen && !self.liveFullscreenPresentation && !self.liveDismissalStarted &&
        !self.quickSessionDockTransitionActive &&
        !self.whiteBarPreviewActive &&
        !self.systemSwitcherVisuallyOccluded &&
        !self.shellView.hidden;
}

// A held or moving card, or a shell that is not revealed yet, must not pay
// for the Dock; the first idle visibility update after the landing does.
- (BOOL)quickSessionDockSnapshotApplyMustWait {
    MFSmallWindowInteractiveShrink *shrink = self.interactiveShrink;
    return self.quickSessionDockView == nil || self.overlayWindow == nil || !self.hostRevealed ||
        self.visualTransition.active || self.liveDismissalStarted ||
        (shrink.grabActive && !shrink.ended && !shrink.cancelled);
}

- (void)flushPendingQuickSessionDockSnapshot {
    if (!self.quickSessionDockSnapshotApplyPending || [self quickSessionDockSnapshotApplyMustWait]) return;
    self.quickSessionDockSnapshotApplyPending = NO;
    MFOpenTimelineMark(@"dock-snapshot-apply");
    [self.quickSessionDockView applySnapshot:self.quickSessionDockSnapshot animated:NO];
    [self reconcileQuickSessionDockJointEnvelopeAnimated:NO];
    MFOpenTimelineMark(@"dock-snapshot-applied");
}

- (void)commitQuickSessionDockVisibility:(BOOL)visible {
    visible = visible && [self isQuickSessionDockInteractionAvailable];
    self.quickSessionDockView.hidden = !visible;
    self.quickSessionDockView.userInteractionEnabled = visible;
    if (visible != self.lastPublishedQuickDockVisibility) {
        self.lastPublishedQuickDockVisibility = visible;
        if (self.quickSessionDockVisibilityHandler != nil) {
            self.quickSessionDockVisibilityHandler(visible);
        }
    }
}

- (void)updateQuickSessionDockVisibilityAndLayout {
    [self flushPendingQuickSessionDockSnapshot];
    MFQuickSessionDockView *dockView = self.quickSessionDockView;
    if (dockView == nil) {
        [self commitQuickSessionDockVisibility:NO];
        return;
    }
    BOOL visible = [self shouldShowQuickSessionDock];
    dockView.hidden = !visible;
    dockView.userInteractionEnabled = visible;
    if (!visible) {
        [self commitQuickSessionDockVisibility:NO];
        return;
    }
    if (self.landscapeWorkspaceActive) {
        MFSmallWindowGeometryRect rail =
            self.presentationGeometry.quickDockRailFrame;
        UIScreen *screen = self.overlayWindow.screen ?: UIScreen.mainScreen;
        dockView.verticalAvatarDiameter = self.presentationGeometry.landscapeDockAvatarDiameter;
        CGPoint physicalCenter = CGPointMake(
            rail.x + rail.width * 0.5,
            rail.y + rail.height * 0.5);
        dockView.transform = CGAffineTransformIdentity;
        dockView.bounds = CGRectMake(
            0.0, 0.0, rail.width, rail.height);
        dockView.center = [self.overlayWindow.rootViewController.view
            convertPoint:physicalCenter
            fromCoordinateSpace:screen.coordinateSpace];
        dockView.layoutAxis = MFQuickSessionDockLayoutAxisVertical;
        CGAffineTransform displayTransform = CGAffineTransformIdentity;
        NSDictionary<NSString *, id> *mappingDetails = nil;
        if (!MFSmallWindowResolveDisplayTransformForView(
                self.overlayWindow.rootViewController.view,
                screen,
                &displayTransform,
                &mappingDetails)) {
            dockView.hidden = YES;
            dockView.userInteractionEnabled = NO;
            self.displayCoordinateMappingDetails = mappingDetails ?: @{};
            [self commitQuickSessionDockVisibility:NO];
            return;
        }
        self.displayCoordinateMappingDetails = mappingDetails ?: @{};
        dockView.transform = displayTransform;
        [dockView setNeedsLayout];
        [dockView layoutIfNeeded];
        CGRect actualContent = [self.contentCardView convertRect:self.contentCardView.bounds toCoordinateSpace:screen.coordinateSpace];
        CGFloat avatarRight = rail.x + (rail.width + dockView.verticalAvatarDiameter) * .5;
        CGFloat visibleGap = CGRectGetMinX(actualContent) - avatarRight;
        NSString *signature = [NSString stringWithFormat:@"%.3f/%.3f/%.3f/%.3f/%.3f",CGRectGetMinX(actualContent),rail.x,rail.width,dockView.verticalAvatarDiameter,visibleGap];
        if (isfinite(visibleGap) && ![signature isEqualToString:self.landscapeDockGeometrySignature]) {
            self.landscapeDockGeometrySignature = signature;
            NSLog(@"[MeiFlow] landscape-dock-spacing-v348 bundle=%@ contentLeftPt=%.4f avatarRightPt=%.4f visibleGapPt=%.4f visibleGapPx=%.4f screenScale=%.2f roleScale=%.4f defaultGapPt=%.4f",
                self.geometryBundleIdentifier,CGRectGetMinX(actualContent),avatarRight,visibleGap,visibleGap*screen.scale,screen.scale,self.currentScale,self.presentationGeometry.landscapeDockVisibleGap);
        }
        [self commitQuickSessionDockVisibility:YES];
        return;
    }
    dockView.transform = CGAffineTransformIdentity;
    dockView.layoutAxis = MFQuickSessionDockLayoutAxisHorizontal;
    CGRect shellVisualFrame = self.shellView.frame;
    CGFloat dockWidth = CGRectGetWidth(shellVisualFrame);
    CGFloat pitch = MFQuickSessionDockSlotPitch(dockWidth);
    CGFloat avatarDiameter = MFQuickSessionDockAvatarDiameter(dockWidth);
    if (dockWidth <= 0.0 || pitch <= 0.0 ||
        CGRectIsEmpty(shellVisualFrame) || CGRectIsNull(shellVisualFrame) ||
        CGRectIsInfinite(shellVisualFrame)) {
        dockView.hidden = YES;
        dockView.userInteractionEnabled = NO;
        [self commitQuickSessionDockVisibility:NO];
        return;
    }
    // The shell already contains 10pt top spacing + 4pt white bar + 10pt
    // bottom spacing. Offset the slot envelope upward only by its avatar inset,
    // so the avatar's visual top (not the hit envelope) equals shellVisualFrame.maxY.
    CGFloat avatarInset = (pitch - avatarDiameter) * 0.5;
    dockView.frame = CGRectMake(
        CGRectGetMinX(shellVisualFrame),
        CGRectGetMaxY(shellVisualFrame) - avatarInset,
        dockWidth,
        pitch
    );
    [dockView setNeedsLayout];
    [dockView layoutIfNeeded];
    [self commitQuickSessionDockVisibility:YES];
}

- (CGRect)quickSessionDockHitFrame {
    if (self.quickSessionDockView == nil ||
        self.quickSessionDockView.hidden ||
        !self.quickSessionDockView.userInteractionEnabled ||
        self.quickSessionDockView.superview == nil) {
        return CGRectNull;
    }
    return [self.quickSessionDockView
        convertRect:self.quickSessionDockView.bounds
             toView:self.overlayWindow];
}

- (BOOL)quickSessionDockOwnsPointInOverlay:(CGPoint)point {
    CGRect hitFrame = [self quickSessionDockHitFrame];
    if (CGRectIsNull(hitFrame) || !CGRectContainsPoint(hitFrame, point)) {
        return NO;
    }
    CGPoint localPoint = [self.quickSessionDockView
        convertPoint:point fromView:self.overlayWindow];
    return [self.quickSessionDockView pointInside:localPoint withEvent:nil];
}

- (BOOL)hasStableGeometryCoordinateSpace {
    UIView *root = self.overlayWindow.rootViewController.view;
    CGRect display = self.overlayWindow.screen.coordinateSpace.bounds;
    return root != nil && root.window == self.overlayWindow &&
        isfinite(display.origin.x) && isfinite(display.origin.y) &&
        isfinite(display.size.width) && isfinite(display.size.height) &&
        display.size.width > 0 && display.size.height > 0 &&
        self.landscapeWorkspaceActive == (display.size.width > display.size.height);
}

- (void)reconcileQuickSessionDockJointEnvelopeAnimated:(BOOL)animated {
    if (![self hasStableGeometryCoordinateSpace] || [self lightweightPanTransitionActive] ||
        self.visualTransition.active || self.liveFullscreenPresentation ||
        self.liveDismissalStarted || self.clientSurfaceFrozen) return;
    if (self.overlayWindow == nil || self.shellView == nil) {
        return;
    }
    if (self.landscapeWorkspaceActive) {
        [self updateQuickSessionDockVisibilityAndLayout];
        return;
    }
    CGPoint sourceCenter = self.normalCenter;
    CGPoint clamped = [self clampedCenter:sourceCenter
                                    scale:self.currentScale];
    self.normalCenter = clamped;
    if (self.compact || self.edgeHidden ||
        CGPointEqualToPoint(self.shellView.center, clamped)) {
        return;
    }
    void (^changes)(void) = ^{
        self.shellView.center = clamped;
        [self updateQuickSessionDockVisibilityAndLayout];
    };
    if (animated && self.hostRevealed) {
        [UIView animateWithDuration:MFShellAnimationDuration(MF_SMALL_WINDOW_MOTION_SETTLE_DURATION)
                              delay:0.0
             usingSpringWithDamping:1.0
              initialSpringVelocity:0.0
                            options:UIViewAnimationOptionBeginFromCurrentState |
                                UIViewAnimationOptionAllowUserInteraction
                         animations:changes
                         completion:nil];
    } else {
        changes();
    }
    [self persistGeometry];
}

- (CGRect)currentMiniVisualFrame {
    if (self.shellView == nil || self.overlayWindow == nil ||
        self.shellView.superview == nil) {
        return CGRectZero;
    }
    UIView *visualRoot = self.shellView.superview;
    CALayer *visibleLayer = self.shellView.layer.presentationLayer ?:
        self.shellView.layer;
    CGRect frameInVisualRoot = visibleLayer.frame;
    if (CGRectIsEmpty(frameInVisualRoot) || CGRectIsNull(frameInVisualRoot) ||
        CGRectIsInfinite(frameInVisualRoot)) {
        return CGRectZero;
    }
    return [visualRoot convertRect:frameInVisualRoot
                            toView:self.overlayWindow];
}

- (CGRect)inputRect:(CGRect)rect inView:(UIView *)view {
    if (view.window!=self.overlayWindow) return CGRectZero;
    return MFSmallWindowPhysicalRectForView(view,rect);
}

- (CGRect)inputRectForView:(UIView *)view {
    if (view == nil || view.window == nil || view.hidden || view.alpha <= 0.01) return CGRectZero;
    return [self inputRect:view.bounds inView:view];
}

- (BOOL)hasPresentedInteraction {
    return self.overlayWindow!=nil && !self.overlayWindow.hidden &&
        self.overlayWindow.rootViewController.presentedViewController!=nil;
}

- (NSArray<NSValue *> *)globalManagementInputRects {
    if (self.overlayWindow == nil || self.overlayWindow.hidden || self.systemSwitcherVisuallyOccluded) return @[];
    if ([self hasPresentedInteraction]) {
        UIWindowScene *scene=MFMainSpringBoardWindowScene();
        if (scene!=nil) return @[[NSValue valueWithCGRect:self.overlayWindow.screen.coordinateSpace.bounds]];
    }
    UIView *view=self.edgeHidden ? self.edgeHiddenControl : self.shellView;
    CGRect rect=[self inputRectForView:view];
    return CGRectIsEmpty(rect) ? @[] : @[[NSValue valueWithCGRect:rect]];
}

- (void)relinquishLightweightSystemInputOwnership {
    if (self.lightweightSystemTargetIdentity.length > 0) {
        [self.lightweightSystemGestureRecognizer withdrawTargetIdentity:self.lightweightSystemTargetIdentity
            generation:self.lightweightSystemTargetGeneration];
    }
    self.bottomThresholdState=MFSmallWindowBottomThresholdStateNone;
    self.whiteBarPreviewActive=NO;
    self.lightweightSystemTargetIdentity=@"";
    self.lightweightSystemTargetGeneration=0;
}

- (void)updateLightweightSystemInputPublication {
    if (self.roleInputPublicationDepth > 0) return;
    BOOL active=self.hostRevealed && !self.compact && !self.edgeHidden && !self.clientSurfaceFrozen && !self.liveFullscreenPresentation && !self.liveDismissalStarted &&
        !self.systemSwitcherVisuallyOccluded && self.shellView!=nil && self.overlayWindow!=nil;
    if (!active) {[self relinquishLightweightSystemInputOwnership];return;}
    MFSystemLightweightGestureRecognizer *recognizer=[MFSystemLightweightGestureRecognizer sharedRecognizer];
    self.lightweightSystemGestureRecognizer=recognizer;
    if (!recognizer.systemRegistrationAvailable || !recognizer.assertionContractAvailable || !recognizer.lockContractAvailable) {
        NSDictionary *details=nil;
        BOOL available=[recognizer ensureSystemRegistrationWithDetails:&details];
        self.lightweightSystemRegistrationDetails=details ?: @{};
        if (!available) {[self relinquishLightweightSystemInputOwnership];return;}
    }
    NSString *identity=[self currentMiniSystemTargetIdentity];
    NSUInteger generation=self.presentationTransitionGeneration;
    __weak typeof(self) weakSelf=self;
    BOOL published=[recognizer publishTargetIdentity:identity generation:generation targetProvider:^MFSystemMiniGestureTarget *{
        __strong typeof(weakSelf) self=weakSelf;
        if (self==nil || !self.hostRevealed || self.compact || self.edgeHidden || self.clientSurfaceFrozen ||
            self.systemSwitcherVisuallyOccluded || self.presentationTransitionGeneration!=generation ||
            ![[self currentMiniSystemTargetIdentity] isEqualToString:identity]) return nil;
        UIWindowScene *scene=MFMainSpringBoardWindowScene();
        if (scene==nil) return nil;
        id<UICoordinateSpace> physicalSpace=self.overlayWindow.screen.coordinateSpace;
        CGRect bounds=physicalSpace.bounds;
        CGRect shell=[self inputRectForView:self.shellView];
        CGRect content=[self inputRect:self.contentCardView.bounds inView:self.contentCardView];
        CGRect localBar=[self bottomIndicatorDoubleTapLocalHitFrame];
        CGRect bar=[self inputRect:localBar inView:self.shellView];
        if (CGRectIsEmpty(shell) || CGRectIsNull(bar) || CGRectIsEmpty(bar) || CGRectIsEmpty(content)) return nil;
        MFSystemLightweightGestureTarget *target=[[MFSystemLightweightGestureTarget alloc]
            initWithIdentity:identity generation:generation visualFrame:shell displayBounds:bounds anchoredLeft:NO anchoredAtTop:NO];
        target.allowsOffscreenTransition = self.visualTransition.active;
        target.contentFrame=content;target.whiteBarFrame=bar;
        target.outsideDoubleTapCloses=MFSmallWindowPreferenceBool(@"OutsideDoubleTapCloseEnabled", NO);
        CGPoint normalOrigin=[self.shellView convertPoint:CGPointZero toCoordinateSpace:physicalSpace];
        CGPoint normalEnd=[self.shellView convertPoint:
            (self.whiteBarOnRight ? CGPointMake(1,0) : CGPointMake(0,1))
            toCoordinateSpace:physicalSpace];
        target.whiteBarOutwardNormal=CGPointMake(normalEnd.x-normalOrigin.x,normalEnd.y-normalOrigin.y);
        UIEdgeInsets safe=self.overlayWindow.safeAreaInsets;
        safe.top=MAX(safe.top,20);safe.bottom=MAX(safe.bottom,34);safe.left=MAX(safe.left,8);safe.right=MAX(safe.right,8);
        target.backgroundBounds=UIEdgeInsetsInsetRect(bounds,safe);
        NSMutableArray *excluded=[NSMutableArray array];
        if ([self hasPresentedInteraction]) [excluded addObject:[NSValue valueWithCGRect:bounds]];
        if (self.globalInputExclusionRectsProvider) [excluded addObjectsFromArray:self.globalInputExclusionRectsProvider() ?: @[]];
        for (UIView *control in @[self.topInteractionView ?: (id)NSNull.null,
            self.bottomLeftResizeInteractionView ?: (id)NSNull.null,self.bottomLeftResizeHorizontalInteractionView ?: (id)NSNull.null,
            self.bottomRightResizeInteractionView ?: (id)NSNull.null,self.bottomRightResizeHorizontalInteractionView ?: (id)NSNull.null]) {
            if (![control isKindOfClass:UIView.class] || control.hidden || !control.userInteractionEnabled) continue;
            CGRect rect=[self inputRectForView:control];
            if (!CGRectIsEmpty(rect)) [excluded addObject:[NSValue valueWithCGRect:rect]];
        }
        target.excludedRects=excluded;
        target.pointExclusionHandler = ^BOOL(CGPoint point) {
            __strong typeof(weakSelf) owner = weakSelf;
            if (owner == nil || owner.overlayWindow == nil) return NO;
            CGPoint overlayPoint = [owner.overlayWindow convertPoint:point
                fromCoordinateSpace:physicalSpace];
            return [owner quickSessionDockOwnsPointInOverlay:overlayPoint];
        };
        return target;
    } interactionHandler:^(MFSystemMiniGestureRecognizer *gesture) {
        [weakSelf handleLightweightSystemGesture:(MFSystemLightweightGestureRecognizer *)gesture];
    }];
    if (published) {
        self.lightweightSystemTargetIdentity=identity;self.lightweightSystemTargetGeneration=generation;
        recognizer.eventHandler=^(NSString *event,NSDictionary *details){
            [weakSelf emitInteractionEvent:[@"lightweight-owner:" stringByAppendingString:event] details:details];
            if ([event isEqualToString:@"mini-system-input-contract-invalidated"]) {
                // Never mutate the Scene/UI hierarchy inline in a system
                // recognizer callback. A stale owner cannot close a replacement.
                dispatch_async(dispatch_get_main_queue(), ^{
                    __strong typeof(weakSelf) owner=weakSelf;
                    if (owner==nil || ![owner.lightweightSystemTargetIdentity isEqualToString:identity] ||
                        owner.lightweightSystemTargetGeneration!=generation ||
                        owner.presentationMode!=MFSmallWindowShellPresentationModeLightweight) return;
                    [owner relinquishLightweightSystemInputOwnership];
                    if (owner.closeRequestHandler) owner.closeRequestHandler();
                });
            }
        };
    }
}

- (void)captureWhiteBarTrackingForGesture:(MFSystemLightweightGestureRecognizer *)gesture {
    self.whiteBarSourcePose=[self interruptVisualTransition];
    id<UICoordinateSpace> display=self.overlayWindow.screen.coordinateSpace;
    id<UICoordinateSpace> fixed=self.overlayWindow.screen.fixedCoordinateSpace;
    CGPoint grab=[display convertPoint:gesture.displayStartPoint toCoordinateSpace:fixed];
    double dx=grab.x-self.whiteBarSourcePose.centerX,dy=grab.y-self.whiteBarSourcePose.centerY;
    double angle=self.whiteBarSourcePose.rotation,scale=MAX(.001,self.whiteBarSourcePose.scale);
    self.whiteBarGrabOffset=CGPointMake((cos(angle)*dx+sin(angle)*dy)/scale,
        (-sin(angle)*dx+cos(angle)*dy)/scale);
    CGPoint x=[gesture whiteBarProjectedVector:CGPointMake(CGRectGetWidth(gesture.latchedDisplayBounds),0)];
    CGPoint y=[gesture whiteBarProjectedVector:CGPointMake(0,CGRectGetHeight(gesture.latchedDisplayBounds))];
    self.whiteBarAxisLength=fabs(x.y)+fabs(y.y);
    self.whiteBarTravelDistance=0;
    self.whiteBarTargetPose=(MFSmallWindowTransitionPose){0};
}

- (BOOL)updateWhiteBarPreviewForGesture:(MFSystemLightweightGestureRecognizer *)gesture {
    BOOL fullscreen=gesture.whiteBarTranslation.y>=0;
    MFSmallWindowTransitionPose target;
    if (fullscreen) self.fullscreenChromeActive=YES;
    if (fullscreen) {
        target=[self fullscreenTargetPose];
    } else {
        CGAffineTransform transform=[self shellTransformForScale:self.presentationGeometry.miniRoleScale];
        MFSmallWindowTransitionPose left=[self visualPoseForCenter:[self miniEntryCenterForLeft:YES] transform:transform alpha:1];
        MFSmallWindowTransitionPose right=[self visualPoseForCenter:[self miniEntryCenterForLeft:NO] transform:transform alpha:1];
        double width=CGRectGetWidth(gesture.latchedDisplayBounds);
        double side=fmin(fmax((gesture.displayPoint.x-CGRectGetMidX(gesture.latchedDisplayBounds))/MAX(1,width*.2)+.5,0),1);
        side=side*side*(3-2*side);
        // Blend only the preview target near the midpoint. The role still
        // commits to one legal left/right anchor at release.
        target=MFSmallWindowInterpolateTransitionPose(left,right,side);
    }
    double distance=MFSmallWindowInteractiveTravelDistance(self.whiteBarSourcePose,target,
        self.whiteBarGrabOffset.x,self.whiteBarGrabOffset.y,self.whiteBarAxisLength);
    if (distance<=0) return NO;
    self.whiteBarTravelDistance=distance;
    [self ensureVisualTransition];
    if (!self.visualTransition.active || self.visualTransition.generation!=self.whiteBarVisualGeneration) {
        if (![self.visualTransition beginFromPose:self.whiteBarSourcePose toPose:target]) return NO;
        self.whiteBarTargetPose=target;
        self.whiteBarVisualGeneration=self.visualTransition.generation;
    } else if (!MFSmallWindowTransitionPoseMatches(target,self.whiteBarTargetPose)) {
        // One writer, with a continuous preview target rather than a discrete
        // left/right jump or an intermediate write of the source pose.
        [self.visualTransition updateTrackingTargetPose:target];
        self.whiteBarTargetPose=target;
    }
    double translation=fabs(gesture.whiteBarTranslation.y);
    double velocity=[gesture whiteBarProjectedVector:gesture.displayVelocity].y*(fullscreen?1:-1);
    self.lastLightweightDirectedVelocity=velocity/distance;
    [self.visualTransition updateProgress:MFSmallWindowInteractiveTrackingProgress(translation,distance)];
    self.whiteBarPreviewActive=YES;
    [self updateBottomThresholdForTranslation:gesture.whiteBarTranslation];
    CFTimeInterval now=CACurrentMediaTime();
    BOOL terminal=gesture.state==UIGestureRecognizerStateEnded;
    if (terminal || self.lastLightweightProgressLogTime<=0 || now-self.lastLightweightProgressLogTime>=.05) {
        self.lastLightweightProgressLogTime=now;
        MFSmallWindowTransitionPose applied=self.visualTransition.currentPose;
        [self emitInteractionEvent:@"lightweight-progress" details:@{
            @"rawTranslation":NSStringFromCGPoint(gesture.whiteBarTranslation),
            @"displayVelocity":NSStringFromCGPoint(gesture.displayVelocity),
            @"travelDistance":@(distance),@"rawProgress":@(translation/distance),
            @"trackingProgress":@(self.visualTransition.progress),
            @"recognizerState":@(gesture.state),@"released":@(terminal),
            @"releaseVelocity":@(self.lastLightweightDirectedVelocity),
            @"intent":fullscreen?@"fullscreen":@"mini",
            @"appliedCenter":NSStringFromCGPoint(CGPointMake(applied.centerX,applied.centerY)),
            @"appliedScale":@(applied.scale),@"applyTimestamp":@(now),@"identityLogged":@NO
        }];
    }
    return YES;
}

- (BOOL)continueWhiteBarTransitionToPose:(MFSmallWindowTransitionPose)target
                            completion:(dispatch_block_t)completion {
    if (!self.whiteBarReleasePending || !self.visualTransition.active ||
        self.visualTransition.generation!=self.whiteBarVisualGeneration) return NO;
    if (!MFSmallWindowTransitionPoseMatches(target,self.whiteBarTargetPose)) {
        MFSmallWindowTransitionPose current=[self.visualTransition stopPreservingCurrentPose];
        double oldScaleSpan=self.whiteBarTargetPose.scale-self.whiteBarSourcePose.scale;
        double remainingScale=target.scale-current.scale;
        // The committed side can differ from the midpoint preview. Preserve
        // current scale velocity when rebasing the remaining path to 0...1.
        self.lastLightweightDirectedVelocity=fabs(remainingScale)>.0001 ?
            self.lastLightweightDirectedVelocity*oldScaleSpan/remainingScale : 0;
        if (![self.visualTransition beginFromPose:current toPose:target]) return NO;
        self.whiteBarTargetPose=target;
        self.whiteBarVisualGeneration=self.visualTransition.generation;
    }
    self.whiteBarReleasePending=NO;
    if (UIAccessibilityIsReduceMotionEnabled()) {
        [self.visualTransition settleToProgress:1 duration:0 completion:completion];
    } else {
        [self.visualTransition springToProgress:1 initialVelocity:self.lastLightweightDirectedVelocity
            completion:completion];
    }
    return YES;
}

- (void)handleLightweightSystemGesture:(MFSystemLightweightGestureRecognizer *)gesture {
    if (gesture!=self.lightweightSystemGestureRecognizer || self.compact || self.edgeHidden ||
        self.clientSurfaceFrozen || self.liveFullscreenPresentation || self.liveDismissalStarted || !self.hostRevealed ||
        ![gesture.latchedTargetIdentity isEqualToString:self.lightweightSystemTargetIdentity] ||
        gesture.latchedTargetGeneration!=self.lightweightSystemTargetGeneration) return;
    BOOL white=gesture.latchedRegion==MFSmallWindowInputRegionWhiteBar;
    if (gesture.state==UIGestureRecognizerStateBegan) {
        self.whiteBarPreviewActive=NO;self.whiteBarReleasePending=NO;
        self.lastLightweightProgressLogTime=0;self.lastLightweightDirectedVelocity=0;
        self.bottomThresholdState=MFSmallWindowBottomThresholdStateNone;
        if (white) {
            [self captureWhiteBarTrackingForGesture:gesture];
            [self.bottomThresholdFeedback prepare];
        }
        return;
    }
    if (gesture.state==UIGestureRecognizerStateChanged && white) {
        if (!self.whiteBarPreviewActive && hypot(gesture.displayTranslation.x,gesture.displayTranslation.y)<=MF_SMALL_WINDOW_WHITE_BAR_TAP_MAXIMUM_MOVEMENT) return;
        [self updateWhiteBarPreviewForGesture:gesture];
        return;
    }
    if (gesture.state!=UIGestureRecognizerStateEnded && gesture.state!=UIGestureRecognizerStateCancelled) return;
    // Include the final touch sample even if UIKit delivered no intermediate Changed.
    if (white && gesture.state==UIGestureRecognizerStateEnded &&
        (self.whiteBarPreviewActive || hypot(gesture.displayTranslation.x,gesture.displayTranslation.y)>MF_SMALL_WINDOW_WHITE_BAR_TAP_MAXIMUM_MOVEMENT)) {
        [self updateWhiteBarPreviewForGesture:gesture];
    }
    BOOL hadPreview=self.whiteBarPreviewActive;
    self.whiteBarPreviewActive=NO;
    self.bottomThresholdState=MFSmallWindowBottomThresholdStateNone;
    MFSystemMiniGestureIntent intent=gesture.state==UIGestureRecognizerStateEnded ? gesture.terminalIntent : MFSystemMiniGestureIntentNone;
    if (intent==MFSystemMiniGestureIntentMinimizeLightweight || intent==MFSystemMiniGestureIntentFullscreen) {
        BOOL directionMatches=(intent==MFSystemMiniGestureIntentFullscreen)==(gesture.whiteBarTranslation.y>=0);
        if (!hadPreview || !directionMatches || !MFSmallWindowInteractiveShouldFinish(
            fabs(gesture.whiteBarTranslation.y),self.lastLightweightDirectedVelocity*self.whiteBarTravelDistance,
            self.whiteBarTravelDistance)) intent=MFSystemMiniGestureIntentNone;
    }
    NSUInteger previewGeneration=self.visualTransition.generation;
    self.whiteBarReleasePending=white && hadPreview;
    if (intent==MFSystemMiniGestureIntentClose) {
        BOOL outside=gesture.latchedRegion==MFSmallWindowInputRegionBackground;
        if (outside) self.pendingOutsideYieldGeneration++;  // the first tap's deferred yield is dropped
        [self emitInteractionEvent:outside ? @"lightweight-outside-double-tap-close-keepalive-requested" :
            @"lightweight-white-bar-double-tap-close-keepalive-requested" details:@{@"systemInputOwner":@YES}];
        if (self.closeRequestHandler) self.closeRequestHandler();
    } else if (intent==MFSystemMiniGestureIntentYieldToWorkspace) {
        if (!white && MFSmallWindowPreferenceBool(@"OutsideDoubleTapCloseEnabled", NO)) {
            // Hold the single-tap yield for the pair window so a second tap can close instead.
            NSUInteger yieldGeneration=++self.pendingOutsideYieldGeneration;
            NSString *identity=self.lightweightSystemTargetIdentity;
            NSUInteger targetGeneration=self.lightweightSystemTargetGeneration;
            [self emitInteractionEvent:@"lightweight-outside-single-tap-yield-deferred"
                               details:@{@"delaySeconds":@(MF_SMALL_WINDOW_TAP_PAIR_MAXIMUM_INTERVAL)}];
            __weak typeof(self) weakSelf=self;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(MF_SMALL_WINDOW_TAP_PAIR_MAXIMUM_INTERVAL*NSEC_PER_SEC)),
                           dispatch_get_main_queue(),^{
                __strong typeof(weakSelf) self=weakSelf;
                if (self==nil || self.pendingOutsideYieldGeneration!=yieldGeneration) return;
                if (![identity isEqualToString:self.lightweightSystemTargetIdentity] ||
                    targetGeneration!=self.lightweightSystemTargetGeneration) return;
                if (self.keyboardDismissRequestHandler) self.keyboardDismissRequestHandler();
                if (self.yieldToWorkspaceRequestHandler) self.yieldToWorkspaceRequestHandler();
            });
        } else {
            if (self.keyboardDismissRequestHandler) self.keyboardDismissRequestHandler();
            if (self.yieldToWorkspaceRequestHandler) self.yieldToWorkspaceRequestHandler();
        }
    } else if (intent==MFSystemMiniGestureIntentMinimizeLightweight) {
        self.pendingCompactOnLeft=gesture.displayPoint.x<CGRectGetMidX(gesture.latchedDisplayBounds);
        self.pendingCompactSideValid=YES;
        if (self.minimizeRequestHandler) self.minimizeRequestHandler();
    } else if (intent==MFSystemMiniGestureIntentFullscreen) {
        if (self.fullscreenRequestHandler) self.fullscreenRequestHandler();
    }
    // A synchronous accepted action consumes whiteBarReleasePending. A queued
    // or rejected action returns along the same path and keeps business ownership.
    if (self.whiteBarReleasePending && self.visualTransition.generation==previewGeneration) {
        if (UIAccessibilityIsReduceMotionEnabled()) {
            [self.visualTransition settleToProgress:0 duration:0 completion:nil];
        } else {
            [self.visualTransition springToProgress:0
                initialVelocity:gesture.state==UIGestureRecognizerStateCancelled ? 0 : self.lastLightweightDirectedVelocity
                completion:nil];
        }
    }
    self.whiteBarReleasePending=NO;
    [self updateQuickSessionDockVisibilityAndLayout];
}

- (NSString *)currentMiniSystemTargetIdentity {
    if (self.hostView == nil || self.geometryBundleIdentifier.length == 0) {
        return @"";
    }
    return [NSString stringWithFormat:
        @"presenter=%@;host=%@;bundle=%@",
        MFSmallWindowSurfaceObjectToken(self),
        MFSmallWindowSurfaceObjectToken(self.hostView),
        self.geometryBundleIdentifier];
}

- (void)relinquishMiniSystemInputOwnership {
    NSString *identity = self.miniSystemTargetIdentity ?: @"";
    NSUInteger generation = self.miniSystemTargetGeneration;
    if (identity.length > 0 && self.miniSystemGestureRecognizer != nil) {
        [self.miniSystemGestureRecognizer
            withdrawTargetIdentity:identity
                        generation:generation];
    }
    self.miniSystemTargetIdentity = @"";
    self.miniSystemTargetGeneration = 0;
}

- (void)updateMiniSystemInputPublication {
    if (self.roleInputPublicationDepth > 0) return;
    BOOL shouldPublish = self.compact && !self.edgeHidden &&
        self.hostRevealed && !self.clientSurfaceFrozen && !self.liveDismissalStarted &&
        !self.miniSystemInputFailClosed &&
        self.overlayWindow != nil && self.shellView != nil &&
        self.hostView != nil;
    if (!shouldPublish) {
        [self relinquishMiniSystemInputOwnership];
        return;
    }

    MFSystemMiniGestureRecognizer *recognizer =
        [MFSystemMiniGestureRecognizer sharedRecognizer];
    NSDictionary<NSString *, id> *registrationDetails = nil;
    BOOL registrationAvailable = [recognizer
        ensureSystemRegistrationWithDetails:&registrationDetails];
    self.miniSystemGestureRecognizer = recognizer;
    self.miniSystemRegistrationDetails = registrationDetails ?: @{};
    if (!registrationAvailable) {
        [self relinquishMiniSystemInputOwnership];
        return;
    }

    NSString *identity = [self currentMiniSystemTargetIdentity];
    NSUInteger generation = self.presentationTransitionGeneration;
    if (identity.length == 0) {
        [self relinquishMiniSystemInputOwnership];
        return;
    }

    __weak typeof(self) weakSelf = self;
    MFSystemMiniGestureTargetProvider provider =
        ^MFSystemMiniGestureTarget *{
        __strong typeof(weakSelf) self = weakSelf;
        if (self == nil || !self.compact || self.edgeHidden ||
            !self.hostRevealed || self.clientSurfaceFrozen ||
            self.presentationTransitionGeneration != generation ||
            ![[self currentMiniSystemTargetIdentity]
                isEqualToString:identity]) {
            return nil;
        }
        CGRect visualFrame = MFSmallWindowPhysicalRectForView(self.shellView,self.shellView.bounds);
        CGRect displayBounds = self.overlayWindow.screen.coordinateSpace.bounds;
        BOOL anchoredAtTop = fabs(CGRectGetMidY(visualFrame) -
            [self minimumCompactPhysicalCenterY]) <= 2.0;
        MFSystemMiniGestureTarget *target = [[MFSystemMiniGestureTarget alloc]
            initWithIdentity:identity
                  generation:generation
                 visualFrame:visualFrame
               displayBounds:displayBounds
                anchoredLeft:self.compactOnLeft
                anchoredAtTop:anchoredAtTop];
        target.allowsOffscreenTransition = self.visualTransition.active;
        target.excludedRects=self.globalInputExclusionRectsProvider ? self.globalInputExclusionRectsProvider() : @[];
        return target;
    };
    MFSystemMiniGestureInteractionHandler interactionHandler =
        ^(MFSystemMiniGestureRecognizer *gesture) {
        [weakSelf handleSystemMiniGesture:gesture
                                 identity:identity
                               generation:generation];
    };
    BOOL published = [recognizer
        publishTargetIdentity:identity
                   generation:generation
               targetProvider:provider
           interactionHandler:interactionHandler];
    if (!published) {
        [self relinquishMiniSystemInputOwnership];
        return;
    }
    recognizer.eventHandler = ^(
        NSString *event,
        NSDictionary<NSString *, id> *details
    ) {
        [weakSelf emitInteractionEvent:event details:details];
        if ([event isEqualToString:@"mini-system-input-touch-rejected"] ||
            [event isEqualToString:
                @"mini-system-input-contract-invalidated"]) {
            [weakSelf handleMiniSystemInputContractFailureIdentity:identity
                                                         generation:generation
                                                             reason:event];
        }
    };
    self.miniSystemTargetIdentity = identity;
    self.miniSystemTargetGeneration = generation;
}

- (void)handleMiniSystemInputContractFailureIdentity:(NSString *)identity
                                           generation:(NSUInteger)generation
                                               reason:(NSString *)reason {
    BOOL exactOwner = self.compact && !self.edgeHidden &&
        !self.clientSurfaceFrozen &&
        !self.miniSystemInputFailClosed &&
        identity.length > 0 &&
        [identity isEqualToString:self.miniSystemTargetIdentity] &&
        generation == self.miniSystemTargetGeneration &&
        generation == self.presentationTransitionGeneration &&
        [[self currentMiniSystemTargetIdentity] isEqualToString:identity];
    if (!exactOwner) {
        return;
    }

    // A visible Mini without its verified process-wide input owner is not a
    // legal stable state. Revoke the exact publication synchronously so no
    // geometry reconciliation can re-arm it, then route the visual close on
    // the next main-loop turn to avoid re-entering a UIKit gesture callback.
    self.miniSystemInputFailClosed = YES;
    [self relinquishMiniSystemInputOwnership];
    self.lastInteraction = @"mini-system-input-contract-fail-closed";
    [self emitInteractionEvent:self.lastInteraction details:@{
        @"reason": reason ?: @"unspecified",
        @"targetIdentity": identity,
        @"targetGeneration": @(generation)
    }];

    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        __strong typeof(weakSelf) self = weakSelf;
        BOOL stillExactFailedMini = self != nil && self.compact &&
            !self.edgeHidden && !self.clientSurfaceFrozen &&
            self.miniSystemInputFailClosed &&
            [[self currentMiniSystemTargetIdentity]
                isEqualToString:identity];
        if (!stillExactFailedMini) {
            return;
        }
        if (self.closeRequestHandler != nil) {
            self.closeRequestHandler();
        }
    });
}

- (void)emitInteractionEvent:(NSString *)event
                      details:(NSDictionary<NSString *, id> *)details {
    if (event.length == 0) {
        return;
    }
    if ([event hasPrefix:@"native-startup-"] || [event isEqual:@"shell-revealed"] ||
        [event isEqual:@"client-surface-rebound"] || [event isEqual:@"interactive-shrink-live-preview"]) {
        NSMutableDictionary *expanded=[details mutableCopy] ?: [NSMutableDictionary new];
        NSDictionary *evidence=[self presentationContinuitySnapshot];
        expanded[@"presentationContinuity"]=evidence;
        details=expanded;
        MFLogPresentationContinuity(event,evidence);
    }
    NSLog(@"[MeiFlow] small-window interaction event=%@ details=%@",
          event,
          details ?: @{});
    MFSmallWindowInteractionEventHandler handler = self.interactionEventHandler;
    if (handler != nil) {
        handler(event, details ?: @{});
    }
    [self schedulePendingContentLayout];
}

- (NSDictionary<NSString *, id> *)presentationContinuitySnapshot {
    if (![NSThread isMainThread]) return @{@"available":@NO,@"targetFirstFrameProven":@NO};
    UIWindow *window=self.overlayWindow;
    UIView *root=window.rootViewController.view;
    UIScreen *screen=window.screen;
    BOOL attached=root != nil && root.window == window;
    BOOL mapped=attached && self.contentCardView.window==window;
    CGRect model=mapped ? [self.contentCardView convertRect:self.contentCardView.bounds toCoordinateSpace:screen.coordinateSpace] : CGRectNull;
    CGRect visible=mapped ? MFSmallWindowPhysicalRectForView(self.contentCardView,self.contentCardView.bounds) : CGRectNull;
    NSString *xKey=self.landscapeWorkspaceActive ? MFShellLandscapeGeometryComponent(@"CenterXRatio",self.targetContentSize) : @"CenterXRatio";
    NSString *yKey=self.landscapeWorkspaceActive ? MFShellLandscapeGeometryComponent(@"CenterYRatio",self.targetContentSize) : @"CenterYRatio";
    NSString *scaleKey=self.landscapeWorkspaceActive ? MFShellLandscapeGeometryComponent(@"Scale",self.targetContentSize) : @"Scale";
    double x=MFSmallWindowGlobalGeometryPreferenceCGFloat(xKey,self.geometryBundleIdentifier,NAN);
    double y=MFSmallWindowGlobalGeometryPreferenceCGFloat(yKey,self.geometryBundleIdentifier,NAN);
    double scale=MFSmallWindowGlobalGeometryPreferenceCGFloat(scaleKey,self.geometryBundleIdentifier,NAN);
    return @{@"available":@(window!=nil),@"targetFirstFrameProven":@NO,
        @"geometry":@{@"bundle":self.geometryBundleIdentifier ?: @"",
            @"generation":@(self.presentationTransitionGeneration),
            @"shell":MFSmallWindowSurfaceObjectToken(self.shellView),
            @"host":MFSmallWindowSurfaceObjectToken(self.hostView),
            @"display":NSStringFromCGRect(screen.coordinateSpace.bounds),
            @"nativeContent":NSStringFromCGSize(self.targetContentSize),
            @"modelPhysicalContent":NSStringFromCGRect(model),
            @"presentationPhysicalContent":NSStringFromCGRect(visible),
            @"plannedPhysicalContentX":@(self.presentationGeometry.contentVisualFrame.x),
            @"roleScale":@(self.currentScale),@"attached":@(attached),
            @"landscapeWorkspace":@(self.landscapeWorkspaceActive)},
        @"profile":@{@"bundle":self.geometryBundleIdentifier ?: @"",@"xKey":xKey,@"yKey":yKey,@"scaleKey":scaleKey,
            @"storedX":isfinite(x)?(id)@(x):@"unavailable",@"storedY":isfinite(y)?(id)@(y):@"unavailable",
            @"storedScale":isfinite(scale)?(id)@(scale):@"unavailable",
            @"lookupScope":@"global-then-legacy-bundle-then-default",
            @"placementOwner":self.landscapeWorkspaceActive?@"landscape-default-or-persisted":@"portrait-placement",
            @"storedValueProvesUserGesture":@NO},
        @"visibility":@{@"bundle":self.geometryBundleIdentifier ?: @"",@"hostRevealed":@(self.hostRevealed),
            @"nativeStartupVisible":@(self.nativeStartupContentView.superview!=nil),
            @"overlayAlpha":@(self.overlayWindow.alpha),@"overlayHidden":@(self.overlayWindow.hidden),
            @"fullscreenCanvasYielded":@(self.fullscreenCanvasYielded),
            @"shellHidden":@(self.shellView.hidden),@"shellAlpha":@(self.shellView.alpha),
            @"hostHidden":@(self.hostView.hidden),@"hostAlpha":@(self.hostView.alpha),
            @"hostHasWindow":@(self.hostView.window!=nil),@"fullscreen":@(self.liveFullscreenPresentation),
            @"clientInputAuthorized":@(self.clientLayerRevealAuthorized),
            @"surfaceEvidenceScope":@"MeiFlow-source-host-not-native-target",@"targetFirstFrameProven":@NO}};
}

- (NSString *)nameForBottomThresholdState:
        (MFSmallWindowBottomThresholdState)state {
    switch (state) {
        case MFSmallWindowBottomThresholdStateFullscreen:
            return @"fullscreen";
        case MFSmallWindowBottomThresholdStateMini:
            return @"mini";
        case MFSmallWindowBottomThresholdStateNone:
            return @"none";
    }
    return @"none";
}

- (MFSmallWindowBottomThresholdState)bottomThresholdStateForTranslation:
        (CGPoint)translation {
    return (MFSmallWindowBottomThresholdState)
        MFSmallWindowStickyBottomIntentForTranslation(
            MFSmallWindowBottomActionNone,
            translation.x,
            translation.y,
            self.whiteBarTravelDistance * 0.5
        );
}

- (void)updateBottomThresholdForTranslation:(CGPoint)translation {
    MFSmallWindowBottomThresholdState previous = self.bottomThresholdState;
    MFSmallWindowBottomThresholdState next =
        [self bottomThresholdStateForTranslation:translation];
    if (next == previous) {
        return;
    }
    self.bottomThresholdState = next;
    if (next == MFSmallWindowBottomThresholdStateNone) {
        return;
    }
    [self.bottomThresholdFeedback impactOccurred];
    [self.bottomThresholdFeedback prepare];
    [self emitInteractionEvent:@"bottom-intent-candidate"
                       details:@{
        @"action": [self nameForBottomThresholdState:next],
        @"translation": NSStringFromCGPoint(translation),
        @"travelDistance": @(self.whiteBarTravelDistance)
    }];
}

- (void)setPrimaryInteractionRegionsHidden:(BOOL)hidden {
    hidden = hidden || self.liveFullscreenPresentation || self.liveDismissalStarted;
    // The main interactive shell always owns the full top move edge, the
    // central mode-transition bar, and two independent diagonal resize corners.
    self.topInteractionView.hidden = hidden;
    // The bottom view is geometry-only. The registered lightweight owner
    // consumes the white-bar touch stream before it reaches underlying content.
    self.bottomInteractionView.hidden = YES;
    self.bottomLeftResizeInteractionView.hidden = hidden;
    self.bottomLeftResizeHorizontalInteractionView.hidden = hidden;
    self.bottomRightResizeInteractionView.hidden = hidden;
    self.bottomRightResizeHorizontalInteractionView.hidden = hidden;
    // The system-registered owner handles the white bar from touch-down,
    // including its first tap and vertical pan, on Home and over any App.
    self.topDragGesture.enabled = !hidden;
    self.bottomLeftResizeGesture.enabled = !hidden;
    self.bottomRightResizeGesture.enabled = !hidden;
    self.bottomIndicatorView.autoresizingMask = self.whiteBarOnRight
        ? UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleBottomMargin
        : UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin | UIViewAutoresizingFlexibleTopMargin;
    self.bottomIndicatorView.hidden = hidden;
}

- (void)updateEdgeHiddenControlFrame {
    if (self.edgeHiddenControl == nil || self.overlayWindow == nil) {
        return;
    }
    UIView *root=self.overlayWindow.rootViewController.view;
    CGRect bounds=self.overlayWindow.screen.coordinateSpace.bounds;
    CGRect safe=MFSmallWindowPhysicalSafeBoundsForView(root);
    CGFloat halfHeight=MFSmallWindowEdgeHandleHitHeight*0.5;
    CGPoint compactPhysical=MFSmallWindowPhysicalPointForView(root,self.compactCenter);
    CGFloat centerY=MFClamp(compactPhysical.y,CGRectGetMinY(safe)+halfHeight,
        MAX(CGRectGetMinY(safe)+halfHeight,CGRectGetMaxY(safe)-halfHeight));
    CGFloat physicalX=self.compactOnLeft ? CGRectGetMinX(bounds)+MFSmallWindowEdgeHandleHitWidth*0.5 : CGRectGetMaxX(bounds)-MFSmallWindowEdgeHandleHitWidth*0.5;
    CGAffineTransform basis=CGAffineTransformIdentity;
    MFSmallWindowResolveDisplayTransformForView(root,self.overlayWindow.screen,&basis,NULL);
    self.edgeHiddenControl.transform=basis;
    self.edgeHiddenControl.bounds=CGRectMake(0,0,MFSmallWindowEdgeHandleHitWidth,MFSmallWindowEdgeHandleHitHeight);
    self.edgeHiddenControl.center=MFSmallWindowViewPointForPhysicalPoint(root,CGPointMake(physicalX,centerY));

    // The hit target remains 44 points wide while the visual is partly tucked
    // beyond the physical edge, matching Flyme's independent edge affordance.
    CGFloat capsuleX = self.compactOnLeft
        ? -6.0 : MFSmallWindowEdgeHandleHitWidth - MFSmallWindowEdgeCapsuleWidth + 6.0;
    self.edgeHiddenCapsuleView.frame = CGRectMake(
        capsuleX,
        (MFSmallWindowEdgeHandleHitHeight - MFSmallWindowEdgeCapsuleHeight) * 0.5,
        MFSmallWindowEdgeCapsuleWidth,
        MFSmallWindowEdgeCapsuleHeight
    );
    self.edgeHiddenBarView.frame = CGRectMake(
        (MFSmallWindowEdgeCapsuleWidth - 3.0) * 0.5,
        (MFSmallWindowEdgeCapsuleHeight - 28.0) * 0.5,
        3.0,
        28.0
    );
}

- (void)updateInteractionRegions {
    if (self.overlayWindow == nil || self.shellView == nil ||
        self.contentCardView == nil) {
        [self setPrimaryInteractionRegionsHidden:YES];
        [self updateQuickSessionDockVisibilityAndLayout];
        [self updateInputOwnership];
        return;
    }
    BOOL hidden = !self.hostRevealed || self.compact || self.edgeHidden ||
        self.clientSurfaceFrozen;
    [self setPrimaryInteractionRegionsHidden:hidden];
    self.edgeHiddenControl.hidden = !self.edgeHidden || !self.hostRevealed ||
        self.clientSurfaceFrozen;
    self.edgeHiddenControl.userInteractionEnabled = !self.edgeHiddenControl.hidden;
    if (self.edgeHidden) {
        [self updateEdgeHiddenControlFrame];
    }
    [self updateQuickSessionDockVisibilityAndLayout];
    [self updateInputOwnership];
    if (hidden) {
        return;
    }
    CGRect visualFrame = MFSmallWindowPhysicalRectForView(self.shellView,self.shellView.bounds);
    CGRect contentVisualFrame = MFSmallWindowPhysicalRectForView(self.contentCardView,self.contentCardView.bounds);
    CGRect bounds = self.overlayWindow.screen.coordinateSpace.bounds;
    MFSmallWindowInteractionRect visual = {
        visualFrame.origin.x,
        visualFrame.origin.y,
        visualFrame.size.width,
        visualFrame.size.height
    };
    MFSmallWindowInteractionRect screen = {
        bounds.origin.x,
        bounds.origin.y,
        bounds.size.width,
        bounds.size.height
    };
    MFSmallWindowInteractionRect cornerVisual = {
        contentVisualFrame.origin.x,
        contentVisualFrame.origin.y,
        contentVisualFrame.size.width,
        contentVisualFrame.size.height
    };
    MFSmallWindowInteractionRegions regions =
        MFSmallWindowInteractionRegionsForVisualFrames(
            visual,
            cornerVisual,
            screen,
            self.currentScale
        );
    self.topInteractionView.frame = [self.overlayWindow.rootViewController.view convertRect:MFCGRectFromInteractionRect(regions.top) fromCoordinateSpace:self.overlayWindow.screen.coordinateSpace];
    self.bottomInteractionView.frame =
        [self.overlayWindow.rootViewController.view convertRect:MFCGRectFromInteractionRect(regions.bottom) fromCoordinateSpace:self.overlayWindow.screen.coordinateSpace];
    self.bottomLeftResizeInteractionView.frame =
        [self.overlayWindow.rootViewController.view convertRect:MFCGRectFromInteractionRect(regions.bottomLeftResizeVertical) fromCoordinateSpace:self.overlayWindow.screen.coordinateSpace];
    self.bottomLeftResizeHorizontalInteractionView.frame =
        [self.overlayWindow.rootViewController.view convertRect:MFCGRectFromInteractionRect(regions.bottomLeftResizeHorizontal) fromCoordinateSpace:self.overlayWindow.screen.coordinateSpace];
    self.bottomRightResizeInteractionView.frame =
        [self.overlayWindow.rootViewController.view convertRect:MFCGRectFromInteractionRect(regions.bottomRightResizeVertical) fromCoordinateSpace:self.overlayWindow.screen.coordinateSpace];
    self.bottomRightResizeHorizontalInteractionView.frame =
        [self.overlayWindow.rootViewController.view convertRect:MFCGRectFromInteractionRect(regions.bottomRightResizeHorizontal) fromCoordinateSpace:self.overlayWindow.screen.coordinateSpace];
    self.topInteractionView.layer.cornerRadius = 7.0 * self.currentScale;
    self.bottomLeftResizeInteractionView.layer.cornerRadius =
        CGRectGetWidth(self.bottomLeftResizeInteractionView.bounds) * 0.5;
    self.bottomLeftResizeHorizontalInteractionView.layer.cornerRadius =
        CGRectGetHeight(
            self.bottomLeftResizeHorizontalInteractionView.bounds) * 0.5;
    self.bottomRightResizeInteractionView.layer.cornerRadius =
        CGRectGetWidth(self.bottomRightResizeInteractionView.bounds) * 0.5;
    self.bottomRightResizeHorizontalInteractionView.layer.cornerRadius =
        CGRectGetHeight(
            self.bottomRightResizeHorizontalInteractionView.bounds) * 0.5;
}

- (void)reconcileInteractionOwnership {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self reconcileInteractionOwnership];
        });
        return;
    }
    [self updateInteractionRegions];
}

- (CGPoint)clampedCenter:(CGPoint)center scale:(CGFloat)scale {
    if (![self hasStableGeometryCoordinateSpace]) return center;
    CGRect bounds = self.overlayWindow.screen.coordinateSpace.bounds;
    center=MFSmallWindowPhysicalPointForView(self.overlayWindow.rootViewController.view,center);
    CGSize shellSize = self.shellView.bounds.size;
    CGFloat halfWidth = shellSize.width * scale * 0.5;
    CGFloat halfHeight = shellSize.height * scale * 0.5;
    CGRect safe=MFSmallWindowPhysicalSafeBoundsForView(self.overlayWindow.rootViewController.view);
    UIEdgeInsets safeInsets=UIEdgeInsetsMake(CGRectGetMinY(safe),CGRectGetMinX(safe),
        CGRectGetMaxY(bounds)-CGRectGetMaxY(safe),CGRectGetMaxX(bounds)-CGRectGetMaxX(safe));
    CGFloat minimumX = MAX(18.0, halfWidth * 0.72);
    CGFloat maximumX = MAX(minimumX, bounds.size.width - minimumX);
    CGFloat minimumY = self.landscapeWorkspaceActive
        ? MAX(safeInsets.top + 8.0, halfHeight * 0.72)
        : CGRectGetMinY(safe) + MAX(8.0, MF_SMALL_WINDOW_TOP_MOVE_OUTSIDE_DEPTH * scale) + halfHeight;
    CGFloat maximumY = MIN(bounds.size.height - safeInsets.bottom - 8.0,
                           bounds.size.height - halfHeight * 0.72);
    if (!self.landscapeWorkspaceActive &&
        self.quickSessionDockView.hasRenderableItems) {
        CGFloat dockWidth = shellSize.width * scale;
        CGFloat belowShellExtent =
            MFQuickSessionDockBelowShellExtent(dockWidth);
        maximumY = MIN(bounds.size.height - safeInsets.bottom - 8.0,
                       bounds.size.height -
                           (halfHeight + belowShellExtent) * 0.72);
        maximumY = MAX(minimumY, maximumY);
    }
    maximumY = MAX(minimumY, maximumY);
    return MFSmallWindowViewPointForPhysicalPoint(self.overlayWindow.rootViewController.view,
        CGPointMake(MFClamp(center.x,minimumX,maximumX),MFClamp(center.y,minimumY,maximumY)));
}

// Each window form has one stored position, whichever App holds it, so a
// window stores only the form it is in. Storing everything let a lightweight
// window rewrite the Mini position from where its own Mini once was, and a
// Mini rewrite the lightweight position, so each App kept its own places.
// An edge-hidden window stores nothing: its anchor was stored when it was
// pushed out, and the Mini position may have moved since.
- (void)persistGeometry {
    [self rememberContentLayoutProfile];
    if (self.edgeHidden) return;
    if (self.compact) {
        [self persistMiniAnchor];
    } else {
        [self persistLightweightGeometry];
    }
}

- (void)persistLightweightGeometry {
    // Window attachment and a stable display basis precede persistence. Save
    // the committed drag/resize destination, never an animation's current pose.
    if (![self hasStableGeometryCoordinateSpace]) return;
    CGRect displayBounds = self.overlayWindow.screen.coordinateSpace.bounds;
    CGSize boundsSize = displayBounds.size;
    if (boundsSize.width <= 0.0 || boundsSize.height <= 0.0 ||
        self.geometryBundleIdentifier.length == 0) {
        return;
    }
    CGPoint center = MFSmallWindowPhysicalPointForView(
        self.overlayWindow.rootViewController.view, self.normalCenter);
    CGFloat centerXRatio = (center.x - CGRectGetMinX(displayBounds)) / boundsSize.width;
    CGFloat centerYRatio = (center.y - CGRectGetMinY(displayBounds)) / boundsSize.height;
    if (self.landscapeWorkspaceActive) {
        MFSetSmallWindowGlobalGeometryPreferenceCGFloat(MFShellLandscapeGeometryComponent(@"CenterXRatio", self.targetContentSize), centerXRatio);
        MFSetSmallWindowGlobalGeometryPreferenceCGFloat(MFShellLandscapeGeometryComponent(@"CenterYRatio", self.targetContentSize), centerYRatio);
        MFSetSmallWindowGlobalGeometryPreferenceCGFloat(MFShellLandscapeGeometryComponent(@"Scale", self.targetContentSize), self.currentScale);
        return;
    }
    if (self.portraitLandscapeCardActive) {
        if(self.appliedContentLayout) {
            MFSetSmallWindowGlobalGeometryPreferenceCGFloat(@"PortraitLandscapeScale",self.currentScale);
            MFSetSmallWindowGlobalGeometryPreferenceCGFloat(@"PortraitLandscapeCenterXRatio",centerXRatio);
            MFSetSmallWindowGlobalGeometryPreferenceCGFloat(@"PortraitLandscapeCenterYRatio",centerYRatio);
        }
        return;
    }
    MFSetSmallWindowGlobalGeometryPreferenceCGFloat(@"CenterXRatio", centerXRatio);
    MFSetSmallWindowGlobalGeometryPreferenceCGFloat(@"CenterYRatio", centerYRatio);
    MFSetSmallWindowGlobalGeometryPreferenceCGFloat(
        @"Scale", MFClamp(self.currentScale,
                           MFSmallWindowMinimumScale,
                           MFSmallWindowMaximumScale));
}

// The side and height shared by the Mini and the edge capsule.
- (void)persistMiniAnchor {
    if (![self hasStableGeometryCoordinateSpace]) return;
    CGRect displayBounds = self.overlayWindow.screen.coordinateSpace.bounds;
    if (CGRectIsEmpty(displayBounds) || self.geometryBundleIdentifier.length == 0) return;
    if (self.landscapeWorkspaceActive) {
        if (!CGPointEqualToPoint(self.compactCenter, CGPointZero)) {
            MFSetSmallWindowGlobalGeometryPreferenceCGFloat(MFShellLandscapeGeometryComponent(@"MiniCenterYRatio", self.targetContentSize), [self physicalMiniCenterYRatio]);
        }
        if (self.persistedCompactSideValid) {
            MFSetSmallWindowGlobalGeometryPreferenceCGFloat(MFShellLandscapeGeometryComponent(@"MiniOnLeft", self.targetContentSize), self.compactOnLeft ? 1.0 : 0.0);
        }
        return;
    }
    NSString *miniCenterYComponent = self.presentationGeometry.valid &&
            !self.presentationGeometry.displayLandscape &&
            self.presentationGeometry.targetLandscape
        ? @"LandscapeMiniCenterYRatio" : @"MiniCenterYRatio";
    if (self.compactCenter.y > 0.0) {
        MFSetSmallWindowGlobalGeometryPreferenceCGFloat(
            miniCenterYComponent,
            [self physicalMiniCenterYRatio]);
    }
    if (self.persistedCompactSideValid) {
        MFSetSmallWindowGlobalGeometryPreferenceCGFloat(
            @"MiniOnLeft", self.compactOnLeft ? 1.0 : 0.0);
    }
}

- (void)reloadGlobalLightweightGeometry {
    if (self.overlayWindow == nil || self.shellView == nil ||
        self.geometryBundleIdentifier.length == 0) {
        return;
    }
    if (self.portraitLandscapeCardActive) return;
    if (self.landscapeWorkspaceActive) {
        // The root is not yet attached during the first attachHostView pass.
        // Its safe-area and conversion helpers then have no screen and used
        // to clamp the already valid plan to 0.70. Keep that plan until the
        // post-attachment pass can restore preferences in a real display basis.
        if (![self hasStableGeometryCoordinateSpace]) return;
        CGRect bounds = self.overlayWindow.screen.coordinateSpace.bounds;
        CGPoint defaultCenter = MFSmallWindowPhysicalPointForView(
            self.overlayWindow.rootViewController.view, self.normalCenter);
        CGRect safe = MFSmallWindowPhysicalSafeBoundsForView(self.overlayWindow.rootViewController.view);
        CGSize shellSize = self.shellView.bounds.size;
        // 451: the landscape workspace slot (display minus 5pt margins, the
        // same ceiling the geometry engine laid the shell out for) bounds the
        // scale. The safe area keeps the 21pt home-indicator inset, so clamping
        // to it shrank every restore to (372 - 10) / 383 = 0.945 and the
        // window never came back full height (device 2026-10-20). The safe
        // area stays the fallback while the geometry is not valid.
        MFSmallWindowGeometryRect slot = self.presentationGeometry.availableSlotFrame;
        BOOL slotValid = self.presentationGeometry.valid && slot.width > 0.0 && slot.height > 0.0;
        CGFloat ceilingWidth = slotValid ? slot.width : safe.size.width - 10.0;
        CGFloat ceilingHeight = slotValid ? slot.height : safe.size.height - 10.0;
        CGFloat maximumScale = MAX(MFSmallWindowMinimumScale,
            MIN(MFSmallWindowMaximumScale, MIN(ceilingWidth / shellSize.width,
                                               ceilingHeight / shellSize.height)));
        NSString *scaleComponent = MFShellLandscapeGeometryComponent(@"Scale", self.targetContentSize);
        NSString *scaleRevisionComponent = MFShellLandscapeGeometryComponent(@"ScaleRevision", self.targetContentSize);
        CGFloat storedScale = MFSmallWindowGlobalGeometryPreferenceCGFloat(scaleComponent, self.geometryBundleIdentifier, 1.0);
        CGFloat scaleRevision = MFSmallWindowGlobalGeometryPreferenceCGFloat(scaleRevisionComponent, self.geometryBundleIdentifier, 0);
        // The old clamp was persisted as if the user had chosen it, and the
        // safe area it was computed from is not reproducible at restore time
        // (device 2026-10-20: the layout guide was not laid out yet, so a
        // value-based match never fired). A stored scale from before this
        // revision therefore restores to the default once and the revision is
        // written; scales chosen after that are kept (user decision: the
        // landscape placement defaults to full height).
        BOOL legacyScale = (!isfinite(scaleRevision) || scaleRevision < 451) &&
            isfinite(storedScale) && fabs(storedScale - 1.0) > 0.0005;
        if (legacyScale) storedScale = 1.0;
        self.currentScale = MFClamp(storedScale, MFSmallWindowMinimumScale, maximumScale);
        if (legacyScale) {
            BOOL written = MFSetSmallWindowGlobalGeometryPreferenceValues(@{scaleComponent: @(self.currentScale),
                                                                             scaleRevisionComponent: @451});
            NSLog(@"[MeiFlow] landscape-scale-restore-v451 bundle=%@ legacyScale=%.4f restored=%.4f profileCommitted=%d",
                self.geometryBundleIdentifier, MFSmallWindowGlobalGeometryPreferenceCGFloat(scaleComponent, self.geometryBundleIdentifier, 1.0), self.currentScale, written);
        }
        NSString *xComponent = MFShellLandscapeGeometryComponent(@"CenterXRatio", self.targetContentSize);
        NSString *revisionComponent = MFShellLandscapeGeometryComponent(@"HorizontalGapRevision", self.targetContentSize);
        CGFloat savedX = MFSmallWindowGlobalGeometryPreferenceCGFloat(xComponent, self.geometryBundleIdentifier, NAN);
        CGFloat revision = MFSmallWindowGlobalGeometryPreferenceCGFloat(revisionComponent, self.geometryBundleIdentifier, 0);
        MFSmallWindowLandscapeRestoredPlacement placement = MFSmallWindowResolveLandscapeRestoredPlacement(
            self.presentationGeometry, savedX, self.currentScale, revision);
        CGFloat x = isfinite(savedX) ? savedX : (defaultCenter.x - CGRectGetMinX(bounds)) / CGRectGetWidth(bounds);
        // The new default must also win when no X was saved. In that case
        // placement accounts for the retained scale and anchors the left edge.
        if (placement.valid) x = (placement.centerX - CGRectGetMinX(bounds)) / CGRectGetWidth(bounds);
        CGFloat y = MFSmallWindowGlobalGeometryPreferenceCGFloat(MFShellLandscapeGeometryComponent(@"CenterYRatio", self.targetContentSize),
            self.geometryBundleIdentifier, (defaultCenter.y - CGRectGetMinY(bounds)) / CGRectGetHeight(bounds));
        CGPoint requested = MFSmallWindowViewPointForPhysicalPoint(self.overlayWindow.rootViewController.view,
            CGPointMake(CGRectGetMinX(bounds) + MFClamp(x, 0.0, 1.0) * CGRectGetWidth(bounds),
                        CGRectGetMinY(bounds) + MFClamp(y, 0.0, 1.0) * CGRectGetHeight(bounds)));
        self.normalCenter = [self clampedCenter:requested scale:self.currentScale];
        if (placement.valid && (!isfinite(revision) || revision < 348) && [self hasStableGeometryCoordinateSpace]) {
            // Only X and its version marker change, never Scale/Y/Mini/portrait.
            // The old value is retained for diagnosis rather than deleted.
            CGPoint actual = MFSmallWindowPhysicalPointForView(self.overlayWindow.rootViewController.view,self.normalCenter);
            // Commit X with its revision as one profile update even for an
            // empty or legacy per-bundle profile; a global revision alone must
            // not admit an old per-bundle X on the next App's first restore.
            NSMutableDictionary *updates = [@{revisionComponent:@348,
                xComponent:@((actual.x-CGRectGetMinX(bounds))/CGRectGetWidth(bounds))} mutableCopy];
            if (placement.migratedLegacyDefault) {
                updates[MFShellLandscapeGeometryComponent(@"LegacyCenterXBeforeGap348",self.targetContentSize)] = @(savedX);
            }
            BOOL written = MFSetSmallWindowGlobalGeometryPreferenceValues(updates);
            NSLog(@"[MeiFlow] landscape-placement-restore-v348 bundle=%@ migrated=%d oldGapPt=%.4f requestedGapPt=%.4f profileCommitted=%d scale=%.4f",
                self.geometryBundleIdentifier,placement.migratedLegacyDefault,placement.previousVisibleGap,placement.visibleGap,written,self.currentScale);
        }
        return;
    }
    CGRect bounds = self.overlayWindow.screen.coordinateSpace.bounds;
    self.currentScale = MFClamp(
        MFSmallWindowGlobalGeometryPreferenceCGFloat(
            @"Scale", self.geometryBundleIdentifier, self.currentScale),
        MFSmallWindowMinimumScale,
        MFSmallWindowMaximumScale);
    CGFloat centerXRatio = MFClamp(
        MFSmallWindowGlobalGeometryPreferenceCGFloat(
            @"CenterXRatio", self.geometryBundleIdentifier, 0.5),
        0.0,
        1.0);
    CGFloat centerYRatio = MFClamp(
        MFSmallWindowGlobalGeometryPreferenceCGFloat(
            @"CenterYRatio", self.geometryBundleIdentifier, 0.5),
        0.0,
        1.0);
    CGPoint requestedCenter = CGPointMake(
        CGRectGetMinX(bounds) + CGRectGetWidth(bounds) * centerXRatio,
        CGRectGetMinY(bounds) + CGRectGetHeight(bounds) * centerYRatio);
    CGPoint localCenter = MFSmallWindowViewPointForPhysicalPoint(
        self.overlayWindow.rootViewController.view, requestedCenter);
    self.normalCenter = [self clampedCenter:localCenter scale:self.currentScale];
}

- (BOOL)attachHostView:(UIView *)hostView
            forRequest:(MFSmallWindowRequest *)request
                 error:(NSError **)error {
    if (self.nativeStartupContentView != nil && self.overlayWindow != nil &&
        [self.nativeStartupRequestIdentifier isEqualToString:request.requestIdentifier]) {
        if (![self replaceHostView:hostView forRequest:request error:error]) return NO;
        // Keep the original system launch UIView above the real Surface until
        // native content readiness. The shell/window and final pose are reused.
        UIView *startup = self.nativeStartupContentView;
        [self layoutNativeStartupView];
        [self.contentCardView addSubview:startup];
        return YES;
    }
    if (self.overlayWindow != nil || hostView == nil) {
        if (error != NULL) {
            *error = MFShellError(1, @"The Flyme shell is busy or has no host view.");
        }
        return NO;
    }
    UIWindowScene *windowScene = MFMainSpringBoardWindowScene();
    if (windowScene == nil) {
        if (error != NULL) {
            *error = MFShellError(2, @"SpringBoard main UIWindowScene is unavailable.");
        }
        return NO;
    }
    // 459 (B34): SpringBoard's main scene coordinate space lagged the display
    // on the device (2026-10-20 17:47:11: scene 852×393 on a 393×852 home
    // screen), so the overlay window was built in the wrong space and the
    // portrait layout fell 90° off until the input contract failed.
    // 461: the window is portrait-locked and built in the screen's fixed
    // coordinate space; the lightweight (portrait-display) layout works in
    // that same space, the landscape workspace converts through the display.
    UIScreen *attachScreen = windowScene.screen ?: UIScreen.mainScreen;
    CGRect windowFixedBounds = attachScreen.fixedCoordinateSpace.bounds;
    if (CGRectIsEmpty(windowFixedBounds)) {
        windowFixedBounds = windowScene.coordinateSpace.bounds;
    }
    CGRect sceneBounds = windowFixedBounds;
    CGSize nativeHostSize = hostView.bounds.size;
    if (CGRectIsEmpty(sceneBounds) ||
        nativeHostSize.width <= 0.0 || nativeHostSize.height <= 0.0) {
        if (error != NULL) {
            *error = MFShellError(3, @"The Scene or native host geometry is invalid.");
        }
        return NO;
    }

    self.sceneWindowCountBeforeAttach = windowScene.windows.count;
    MFOpenTimelineMark(@"attach:start");
    MFPassThroughWindow *window = [[MFPassThroughWindow alloc]
        initWithWindowScene:windowScene];
    window.frame = windowFixedBounds;
    window.backgroundColor = UIColor.clearColor;
    // 455 (B32): same as the launcher window — an opaque-flagged transparent
    // window snapshots black while UIKit rotates it with SpringBoard's scene.
    window.opaque = NO;
    window.windowLevel = MFSmallWindowStablePresentationBaseWindowLevel();
    window.accessibilityIdentifier = MFSmallWindowShellWindowAccessibilityIdentifier;

    MFSmallWindowShellRootController *rootController = [MFSmallWindowShellRootController new];
    rootController.view.backgroundColor = UIColor.clearColor;
    rootController.view.opaque = NO;
    rootController.view.frame = window.bounds;
    window.rootViewController = rootController;
    window.passThroughBackgroundView = rootController.view;
    if (!CGSizeEqualToSize(window.bounds.size, windowFixedBounds.size)) {
        [self recordDisplayWorkspaceReflowOutcome:@"overlay-window-display-mismatch"
                                           reason:@"attach"
                                          details:@{
            @"windowBounds": NSStringFromCGRect(window.bounds),
            @"fixedBounds": NSStringFromCGRect(windowFixedBounds),
            @"displayBounds": NSStringFromCGRect(attachScreen.coordinateSpace.bounds),
            @"sceneBounds": NSStringFromCGRect(windowScene.coordinateSpace.bounds)
        }];
    }
    MFOpenTimelineMark(@"attach:window");

    NSString *geometryBundleIdentifier = request.bundleIdentifier ?: @"";
    NSInteger displayOrientationValue = UIInterfaceOrientationUnknown;
    BOOL displayOrientationResolved =
        MFResolveMainDisplayInterfaceOrientation(
            &displayOrientationValue, NULL);
    UIInterfaceOrientation displayOrientation =
        (UIInterfaceOrientation)displayOrientationValue;
    NSDictionary<NSString *, id> *targetOrientationPolicy =
        MFSmallWindowInstalledOrientationPolicy(
            geometryBundleIdentifier, displayOrientationValue);
    NSInteger nativeContentOrientation =
        [hostView isKindOfClass:MFSceneSurfaceContainerView.class] ?
            ((MFSceneSurfaceContainerView *)hostView).nativeContentOrientation :
            UIInterfaceOrientationUnknown;
    BOOL usesExistingNativeCanvas =
        MFSmallWindowInterfaceOrientationIsValid(nativeContentOrientation);
    if (usesExistingNativeCanvas) {
        BOOL landscape = UIInterfaceOrientationIsLandscape(nativeContentOrientation);
        targetOrientationPolicy = @{
            @"resolved": @YES, @"constrained": @YES,
            @"aspectValue": @(landscape ? MFSmallWindowOrientationAspectLandscape : MFSmallWindowOrientationAspectPortrait),
            @"aspect": landscape ? @"landscape" : @"portrait",
            @"source": @"existing-scene-native-contract",
            @"preferredOrientation": @(nativeContentOrientation)
        };
    }
    NSDictionary *retainedContentLayout=[hostView isKindOfClass:MFSceneSurfaceContainerView.class]?((MFSceneSurfaceContainerView *)hostView).contentLayout:nil;
    MFContentLayoutGeometry retainedContentGeometry=MFContentLayoutParse(retainedContentLayout);
    if(retainedContentGeometry.valid) {
        BOOL landscape=retainedContentGeometry.windowBounds.size.width>retainedContentGeometry.windowBounds.size.height;
        targetOrientationPolicy=@{@"resolved":@YES,@"constrained":@YES,
            @"aspectValue":@(landscape?MFSmallWindowOrientationAspectLandscape:MFSmallWindowOrientationAspectPortrait),
            @"aspect":landscape?@"landscape":@"portrait",@"source":@"retained-client-window-canvas"};
        self.appliedContentLayout=retainedContentLayout;
        if(!self.pendingContentLayout)self.pendingContentLayout=retainedContentLayout;
        usesExistingNativeCanvas=YES;
    }
    MFSmallWindowOrientationAspect targetAspect =
        (MFSmallWindowOrientationAspect)[
            targetOrientationPolicy[@"aspectValue"] integerValue];
    CGRect fixedBounds = UIScreen.mainScreen.fixedCoordinateSpace.bounds;
    CGSize targetContentSize = nativeHostSize;
    BOOL targetConstrained =
        [targetOrientationPolicy[@"constrained"] boolValue] &&
        targetAspect != MFSmallWindowOrientationAspectUnresolved;
    if (targetConstrained && !usesExistingNativeCanvas) {
        MFSmallWindowOrientationSize oriented =
            MFSmallWindowOrientationSizeForAspect(
                (MFSmallWindowOrientationSize){
                    fixedBounds.size.width, fixedBounds.size.height},
                targetAspect);
        if (oriented.width > 0.0 && oriented.height > 0.0) {
            targetContentSize = CGSizeMake(oriented.width, oriented.height);
        }
    }
    UIScreen *screen = window.screen ?: UIScreen.mainScreen;
    CGRect displayBounds = screen.coordinateSpace.bounds;
    CGRect physicalSafeBounds = CGRectGetWidth(displayBounds) >
            CGRectGetHeight(displayBounds)
        ? displayBounds
        : UIEdgeInsetsInsetRect(displayBounds, window.safeAreaInsets);
    MFSmallWindowLandscapeWorkspaceGeometry landscapeGeometry =
        MFSmallWindowCalculateLandscapeWorkspaceGeometry(
            (MFSmallWindowGeometryRect){
                displayBounds.origin.x,
                displayBounds.origin.y,
                displayBounds.size.width,
                displayBounds.size.height
            },
            (MFSmallWindowGeometrySize){
                targetContentSize.width,
                targetContentSize.height
            });
    BOOL displayBoundsUsable = !CGRectIsEmpty(displayBounds) &&
        CGRectGetWidth(displayBounds) > 0.0 &&
        CGRectGetHeight(displayBounds) > 0.0 &&
        fabs(CGRectGetWidth(displayBounds) -
             CGRectGetHeight(displayBounds)) > 0.5;
    BOOL displayLandscape = displayBoundsUsable &&
        CGRectGetWidth(displayBounds) > CGRectGetHeight(displayBounds);
    BOOL orientationLandscape = displayOrientationResolved &&
        UIInterfaceOrientationIsLandscape(displayOrientation);
    BOOL displayBasisStable = displayOrientationResolved &&
        displayBoundsUsable && orientationLandscape == displayLandscape;
    CGAffineTransform initialDisplayTransform = CGAffineTransformIdentity;
    NSDictionary<NSString *, id> *initialDisplayMapping = nil;
    BOOL displayCoordinateMappingReady = displayLandscape &&
        MFSmallWindowResolveDisplayTransformForView(
            rootController.view,
            screen,
            &initialDisplayTransform,
            &initialDisplayMapping);
    BOOL landscapeWorkspaceActive = displayBasisStable &&
        displayLandscape && landscapeGeometry.valid;
    BOOL provisionalColdLandscapeWorkspace =
        MFSmallWindowShouldUseProvisionalColdLandscapeWorkspace(
            self.initialRevealPreservesGeometry,
            displayBasisStable,
            displayLandscape,
            displayCoordinateMappingReady,
            landscapeGeometry.valid);
    landscapeWorkspaceActive = landscapeWorkspaceActive ||
        provisionalColdLandscapeWorkspace;
    BOOL portraitLandscapeCardActive = targetConstrained &&
        targetAspect == MFSmallWindowOrientationAspectLandscape &&
        !landscapeWorkspaceActive &&
        (!displayOrientationResolved ||
         UIInterfaceOrientationIsPortrait(displayOrientation));
    MFSmallWindowLightweightGeometry lightweightGeometry =
        portraitLandscapeCardActive && !retainedContentGeometry.valid ?
        MFSmallWindowCalculatePortraitLandscapeCardGeometry(
            (MFSmallWindowGeometryRect){
                sceneBounds.origin.x,
                sceneBounds.origin.y,
                sceneBounds.size.width,
                sceneBounds.size.height
            },
            (MFSmallWindowGeometryInsets){
                window.safeAreaInsets.top,
                window.safeAreaInsets.left,
                window.safeAreaInsets.bottom,
                window.safeAreaInsets.right
            }) : MFSmallWindowCalculateLightweightGeometry(
            (MFSmallWindowGeometryRect){
                sceneBounds.origin.x,
                sceneBounds.origin.y,
                sceneBounds.size.width,
                sceneBounds.size.height
            },
            (MFSmallWindowGeometryInsets){
                window.safeAreaInsets.top,
                window.safeAreaInsets.left,
                window.safeAreaInsets.bottom,
                window.safeAreaInsets.right
            },
            (MFSmallWindowGeometrySize){
                targetContentSize.width,
                targetContentSize.height
            },
            MFSmallWindowGlobalGeometryPreferenceCGFloat(
                @"Scale", geometryBundleIdentifier, 1.0),
            MFSmallWindowGlobalGeometryPreferenceCGFloat(
                @"CenterXRatio", geometryBundleIdentifier, 0.50),
            MFSmallWindowGlobalGeometryPreferenceCGFloat(
                @"CenterYRatio", geometryBundleIdentifier, 0.50)
        );
    if (!lightweightGeometry.valid) {
        if (error != NULL) {
            *error = MFShellError(
                3, @"The shared Lightweight geometry is invalid.");
        }
        return NO;
    }
    BOOL usesPortraitLandscapeMiniProfile =
        CGRectGetWidth(displayBounds) < CGRectGetHeight(displayBounds) &&
        targetContentSize.width > targetContentSize.height;
    NSString *miniCenterYComponent = CGRectGetWidth(displayBounds) > CGRectGetHeight(displayBounds)
        ? MFShellLandscapeGeometryComponent(@"MiniCenterYRatio", targetContentSize) : usesPortraitLandscapeMiniProfile
        ? @"LandscapeMiniCenterYRatio" : @"MiniCenterYRatio";
    MFSmallWindowPresentationGeometry presentationGeometry =
        MFSmallWindowCalculatePresentationGeometry(
            (MFSmallWindowGeometryRect){
                displayBounds.origin.x,
                displayBounds.origin.y,
                displayBounds.size.width,
                displayBounds.size.height
            },
            (MFSmallWindowGeometryRect){
                physicalSafeBounds.origin.x,
                physicalSafeBounds.origin.y,
                physicalSafeBounds.size.width,
                physicalSafeBounds.size.height
            },
            (MFSmallWindowGeometrySize){
                targetContentSize.width,
                targetContentSize.height
            },
            MFSmallWindowGlobalGeometryPreferenceCGFloat(
                @"Scale", geometryBundleIdentifier, 1.0),
            MFSmallWindowGlobalGeometryPreferenceCGFloat(
                @"CenterXRatio", geometryBundleIdentifier, 0.50),
            MFSmallWindowGlobalGeometryPreferenceCGFloat(
                @"CenterYRatio", geometryBundleIdentifier, 0.50),
            MFSmallWindowGlobalGeometryPreferenceCGFloat(
                miniCenterYComponent, geometryBundleIdentifier, -1.0));
    if (!presentationGeometry.valid) {
        if (error != NULL) {
            *error = MFShellError(
                3, @"The unified presentation geometry is invalid.");
        }
        return NO;
    }
    MFSmallWindowShellGeometryPlanInput shellPlanInput = {0};
    shellPlanInput.sceneBounds = sceneBounds;
    shellPlanInput.displayBounds = displayBounds;
    shellPlanInput.physicalSafeBounds = physicalSafeBounds;
    shellPlanInput.safeInsets = (MFSmallWindowGeometryInsets){
        window.safeAreaInsets.top,
        window.safeAreaInsets.left,
        window.safeAreaInsets.bottom,
        window.safeAreaInsets.right
    };
    shellPlanInput.targetContentSize = targetContentSize;
    shellPlanInput.requestedScale =
        MFSmallWindowGlobalGeometryPreferenceCGFloat(
            @"Scale", geometryBundleIdentifier, 1.0);
    shellPlanInput.centerXRatio =
        MFSmallWindowGlobalGeometryPreferenceCGFloat(
            @"CenterXRatio", geometryBundleIdentifier, 0.50);
    shellPlanInput.centerYRatio =
        MFSmallWindowGlobalGeometryPreferenceCGFloat(
            @"CenterYRatio", geometryBundleIdentifier, 0.50);
    shellPlanInput.miniCenterYRatio =
        MFSmallWindowGlobalGeometryPreferenceCGFloat(
            miniCenterYComponent, geometryBundleIdentifier, -1.0);
    shellPlanInput.landscapeWorkspaceActive = landscapeWorkspaceActive;
    shellPlanInput.portraitLandscapeCardActive = portraitLandscapeCardActive &&
        !retainedContentGeometry.valid;
    shellPlanInput.miniProfileKey = miniCenterYComponent;
    MFSmallWindowShellGeometryPlan *shellPlan =
        [MFSmallWindowShellGeometryPlan planWithInput:shellPlanInput];
    if (!shellPlan.valid) {
        if (error != NULL) {
            *error = MFShellError(
                3, @"The pure shell geometry plan is invalid.");
        }
        return NO;
    }
    MFOpenTimelineMark(@"attach:geometry");
    lightweightGeometry = shellPlan.lightweightGeometry;
    presentationGeometry = shellPlan.presentationGeometry;
    landscapeGeometry = shellPlan.landscapeWorkspaceGeometry;
    landscapeWorkspaceActive = shellPlan.landscapeWorkspaceActive;
    CGFloat contentWidth = landscapeWorkspaceActive
        ? landscapeGeometry.contentSize.width
        : lightweightGeometry.contentSize.width;
    CGFloat contentHeight = landscapeWorkspaceActive
        ? landscapeGeometry.contentSize.height
        : lightweightGeometry.contentSize.height;
    CGFloat shellWidth = landscapeWorkspaceActive
        ? landscapeGeometry.shellSize.width : lightweightGeometry.shellSize.width;
    CGFloat shellHeight = landscapeWorkspaceActive
        ? landscapeGeometry.shellSize.height
        : lightweightGeometry.shellSize.height;
    UIView *shell = [[UIView alloc]
        initWithFrame:CGRectMake(0.0, 0.0, shellWidth, shellHeight)];
    shell.backgroundColor = UIColor.clearColor;
    shell.layer.shadowColor = UIColor.blackColor.CGColor;
    shell.layer.shadowOpacity = MF_SMALL_WINDOW_MOTION_SHADOW_OPACITY;
    shell.layer.shadowRadius = 18.0;
    shell.layer.shadowOffset = CGSizeMake(0.0, 8.0);

    UIView *contentCard = [[UIView alloc]
        initWithFrame:CGRectMake(0.0, 0.0, contentWidth, contentHeight)];
    contentCard.backgroundColor = portraitLandscapeCardActive ?
        UIColor.blackColor : UIColor.systemBackgroundColor;
    contentCard.layer.cornerRadius = MF_SMALL_WINDOW_CONTENT_CORNER_RADIUS;
    contentCard.layer.cornerCurve = kCACornerCurveContinuous;
    contentCard.clipsToBounds = YES;

    CGFloat presentationScale = MIN(
        contentWidth / nativeHostSize.width,
        contentHeight / nativeHostSize.height);
    hostView.autoresizingMask = UIViewAutoresizingNone;
    hostView.center = CGPointMake(CGRectGetMidX(contentCard.bounds),
                                  CGRectGetMidY(contentCard.bounds));
    hostView.transform = CGAffineTransformMakeScale(
        presentationScale, presentationScale);
    [contentCard addSubview:hostView];
    [shell addSubview:contentCard];
    MFOpenTimelineMark(@"attach:views");

    UIView *bottomIndicator = [UIView new];
    bottomIndicator.frame = shellPlan.indicatorFrame;
    bottomIndicator.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin |
        UIViewAutoresizingFlexibleRightMargin |
        UIViewAutoresizingFlexibleTopMargin;
    bottomIndicator.backgroundColor = UIColor.whiteColor;
    bottomIndicator.layer.cornerRadius = MFSmallWindowBottomIndicatorHeight * 0.5;
    bottomIndicator.layer.shadowColor = UIColor.blackColor.CGColor;
    bottomIndicator.layer.shadowOpacity = 0.32;
    bottomIndicator.layer.shadowRadius = 2.0;
    bottomIndicator.layer.shadowOffset = CGSizeZero;
    bottomIndicator.userInteractionEnabled = NO;
    bottomIndicator.hidden = YES;
    [shell addSubview:bottomIndicator];

    UIPanGestureRecognizer *topPan = [[UIPanGestureRecognizer alloc]
        initWithTarget:self action:@selector(handleTopDrag:)];
    topPan.delegate = self;
    topPan.cancelsTouchesInView = YES;
    topPan.enabled = NO;

    UIPanGestureRecognizer *bottomLeftResizePan =
        [[UIPanGestureRecognizer alloc]
            initWithTarget:self action:@selector(handleBottomCornerResize:)];
    bottomLeftResizePan.delegate = self;
    bottomLeftResizePan.cancelsTouchesInView = YES;
    UIPanGestureRecognizer *bottomRightResizePan =
        [[UIPanGestureRecognizer alloc]
            initWithTarget:self action:@selector(handleBottomCornerResize:)];
    bottomRightResizePan.delegate = self;
    bottomRightResizePan.cancelsTouchesInView = YES;

    UIView *topInteractionView = [UIView new];
    UIView *bottomInteractionView = [UIView new];
    UIView *bottomLeftResizeInteractionView = [UIView new];
    UIView *bottomLeftResizeHorizontalInteractionView = [UIView new];
    UIView *bottomRightResizeInteractionView = [UIView new];
    UIView *bottomRightResizeHorizontalInteractionView = [UIView new];
    for (UIView *interactionView in @[
            topInteractionView,
            bottomInteractionView,
            bottomLeftResizeInteractionView,
            bottomLeftResizeHorizontalInteractionView,
            bottomRightResizeInteractionView,
            bottomRightResizeHorizontalInteractionView
        ]) {
        interactionView.backgroundColor = UIColor.clearColor;
        interactionView.opaque = NO;
        interactionView.layer.borderWidth = 0.0;
        interactionView.hidden = YES;
        interactionView.userInteractionEnabled = YES;
    }
    // The transparent top surface exclusively owns shell movement.  Keeping
    // the complete hit region prevents its outside half from passing through
    // and its inside half from racing App-owned pan recognizers.
    topInteractionView.layer.cornerRadius = 7.0;
    for (UIView *resizeInteractionView in @[
            bottomLeftResizeInteractionView,
            bottomLeftResizeHorizontalInteractionView,
            bottomRightResizeInteractionView,
            bottomRightResizeHorizontalInteractionView
        ]) {
        resizeInteractionView.layer.cornerCurve = kCACornerCurveContinuous;
    }
    topInteractionView.userInteractionEnabled = YES;
    bottomInteractionView.userInteractionEnabled = NO;
    [topInteractionView addGestureRecognizer:topPan];
    [rootController.view addGestureRecognizer:bottomLeftResizePan];
    [rootController.view addGestureRecognizer:bottomRightResizePan];
    UIControl *edgeHiddenControl = [[UIControl alloc] initWithFrame:CGRectZero];
    edgeHiddenControl.backgroundColor = UIColor.clearColor;
    edgeHiddenControl.hidden = YES;
    edgeHiddenControl.userInteractionEnabled = NO;
    edgeHiddenControl.accessibilityLabel = @"恢复迷你小窗";
    edgeHiddenControl.accessibilityTraits = UIAccessibilityTraitButton;

    UIView *edgeHiddenCapsule = [UIView new];
    edgeHiddenCapsule.backgroundColor =
        [UIColor colorWithWhite:0.18 alpha:0.50];
    edgeHiddenCapsule.layer.cornerRadius = MFSmallWindowEdgeCapsuleWidth * 0.5;
    edgeHiddenCapsule.layer.cornerCurve = kCACornerCurveContinuous;
    edgeHiddenCapsule.userInteractionEnabled = NO;
    [edgeHiddenControl addSubview:edgeHiddenCapsule];

    UIView *edgeHiddenBar = [UIView new];
    edgeHiddenBar.backgroundColor =
        [UIColor.whiteColor colorWithAlphaComponent:0.78];
    edgeHiddenBar.layer.cornerRadius = 1.5;
    edgeHiddenBar.userInteractionEnabled = NO;
    [edgeHiddenCapsule addSubview:edgeHiddenBar];

    UITapGestureRecognizer *edgeHiddenTap = [[UITapGestureRecognizer alloc]
        initWithTarget:self action:@selector(handleEdgeHiddenTap:)];
    edgeHiddenTap.cancelsTouchesInView = YES;
    [edgeHiddenControl addGestureRecognizer:edgeHiddenTap];
    UIPanGestureRecognizer *edgeHiddenPan = [[UIPanGestureRecognizer alloc]
        initWithTarget:self action:@selector(handleEdgeHiddenDrag:)];
    edgeHiddenPan.delegate = self;
    edgeHiddenPan.cancelsTouchesInView = YES;
    [edgeHiddenControl addGestureRecognizer:edgeHiddenPan];
    MFOpenTimelineMark(@"attach:gestures");

    __weak typeof(self) weakSelf = self;
    MFQuickSessionDockView *quickSessionDock =
        [[MFQuickSessionDockView alloc] initWithFrame:CGRectZero];
    quickSessionDock.hidden = YES;
    quickSessionDock.userInteractionEnabled = NO;
    quickSessionDock.selectionRequestHandler = ^BOOL(NSString *opaqueHandle) {
        BOOL (^handler)(NSString *) = weakSelf.quickSessionSelectionRequestHandler;
        return handler != nil && handler(opaqueHandle);
    };
    quickSessionDock.pinRequestHandler = ^BOOL(NSString *opaqueHandle) {
        BOOL (^handler)(NSString *) = weakSelf.quickSessionPinRequestHandler;
        return handler != nil && handler(opaqueHandle);
    };
    quickSessionDock.blacklistRequestHandler = ^(NSString *opaqueHandle) {
        [weakSelf presentQuickSessionBlacklistConfirmationForHandle:
            opaqueHandle];
    };
    // Behind the card: what it covers recedes as it grows toward fullscreen.
    UIView *fullscreenBackdrop = [[UIView alloc] initWithFrame:rootController.view.bounds];
    fullscreenBackdrop.autoresizingMask = UIViewAutoresizingFlexibleWidth |
        UIViewAutoresizingFlexibleHeight;
    fullscreenBackdrop.backgroundColor = UIColor.blackColor;
    fullscreenBackdrop.alpha = 0.0;
    fullscreenBackdrop.userInteractionEnabled = NO;
    [rootController.view addSubview:fullscreenBackdrop];
    [rootController.view addSubview:shell];
    [rootController.view addSubview:topInteractionView];
    [rootController.view addSubview:bottomInteractionView];
    [rootController.view addSubview:bottomLeftResizeInteractionView];
    [rootController.view addSubview:bottomLeftResizeHorizontalInteractionView];
    [rootController.view addSubview:bottomRightResizeInteractionView];
    [rootController.view addSubview:bottomRightResizeHorizontalInteractionView];
    [rootController.view addSubview:edgeHiddenControl];
    [rootController.view addSubview:quickSessionDock];
    MFOpenTimelineMark(@"attach:dock");

    self.overlayWindow = window;
    self.fullscreenBackdropView = fullscreenBackdrop;
    self.shellView = shell;
    self.contentCardView = contentCard;
    self.bottomIndicatorView = bottomIndicator;
    self.quickSessionDockView = quickSessionDock;
    self.topInteractionView = topInteractionView;
    self.bottomInteractionView = bottomInteractionView;
    self.bottomLeftResizeInteractionView = bottomLeftResizeInteractionView;
    self.bottomLeftResizeHorizontalInteractionView =
        bottomLeftResizeHorizontalInteractionView;
    self.bottomRightResizeInteractionView = bottomRightResizeInteractionView;
    self.bottomRightResizeHorizontalInteractionView =
        bottomRightResizeHorizontalInteractionView;
    self.topDragGesture = topPan;
    self.bottomLeftResizeGesture = bottomLeftResizePan;
    self.bottomRightResizeGesture = bottomRightResizePan;
    self.edgeHiddenControl = edgeHiddenControl;
    self.edgeHiddenCapsuleView = edgeHiddenCapsule;
    self.edgeHiddenBarView = edgeHiddenBar;
    self.edgeHiddenTapGesture = edgeHiddenTap;
    self.edgeHiddenPanGesture = edgeHiddenPan;
    self.hostView = hostView;
    self.geometryBundleIdentifier = geometryBundleIdentifier;
    self.targetOrientationPolicy = targetOrientationPolicy ?: @{};
    self.targetContentSize = targetContentSize;
    self.portraitLandscapeCardActive = portraitLandscapeCardActive;
    self.landscapeWorkspaceActive = landscapeWorkspaceActive;
    if (landscapeWorkspaceActive) self.landscapeWorkspaceEverActive = YES;
    self.landscapeWorkspaceOrientation = displayOrientation;
    self.landscapeDisplayBounds = displayBounds;
    self.landscapeWorkspaceGeometry = landscapeGeometry;
    self.presentationGeometry = presentationGeometry;
    self.displayCoordinateMappingDetails = landscapeWorkspaceActive ?
        (initialDisplayMapping ?: @{}) : @{};
    self.committedDisplayMappingValid = landscapeWorkspaceActive && displayCoordinateMappingReady;
    self.committedDisplayMappingTransform = initialDisplayTransform;
    self.displayWorkspaceReflowPending = NO;
    self.hiddenBootstrapDisplayReflowAuthorized = NO;
    self.currentScale = lightweightGeometry.scale;
    if (landscapeWorkspaceActive) {
        self.currentScale = 1.0;
    }
    if (landscapeWorkspaceActive) {
        MFSmallWindowGeometryRect visual =
            landscapeGeometry.shellVisualFrame;
        CGPoint physicalCenter = CGPointMake(
            visual.x + visual.width * 0.5,
            visual.y + visual.height * 0.5);
        shell.center = [rootController.view
            convertPoint:physicalCenter
            fromCoordinateSpace:screen.coordinateSpace];
    } else {
        shell.center = CGPointMake(lightweightGeometry.shellCenterX,
                                   lightweightGeometry.shellCenterY);
    }
    self.normalCenter = shell.center;
    if (landscapeWorkspaceActive) {
        [self reloadGlobalLightweightGeometry];
        shell.center = self.normalCenter;
    }
    MFOpenTimelineMark(@"attach:placed");
    CGFloat miniOnLeft = MFSmallWindowGlobalGeometryPreferenceCGFloat(
        landscapeWorkspaceActive ? MFShellLandscapeGeometryComponent(@"MiniOnLeft", self.targetContentSize) : @"MiniOnLeft", geometryBundleIdentifier, -1.0);
    MFOpenTimelineMark(@"attach:side-read");
    self.persistedCompactSideValid = miniOnLeft >= 0.0 && miniOnLeft <= 1.0;
    if (self.persistedCompactSideValid) {
        self.compactOnLeft = miniOnLeft >= 0.5;
    }
    self.compactCenter = [self compactCenterForLeft:self.compactOnLeft];
    shell.transform = [self shellTransformForScale:self.currentScale];
    MFOpenTimelineMark(@"attach:transform");
    shell.alpha = 0.0;
    self.clientLayerRevealAuthorized = NO;
    self.hostRevealed = NO;
    self.pendingCompactSideValid = NO;
    self.bottomThresholdState = MFSmallWindowBottomThresholdStateNone;
    self.edgeRestoreIntentLatched = NO;
    self.bottomThresholdFeedback = [[UIImpactFeedbackGenerator alloc]
        initWithStyle:UIImpactFeedbackStyleMedium];
    MFOpenTimelineMark(@"attach:haptics");
    self.lastInteraction = @"attached";
    self.miniSystemTargetIdentity = @"";
    self.miniSystemTargetGeneration = 0;
    self.miniSystemRegistrationDetails = @{};
    self.miniSystemInputFailClosed = NO;
    quickSessionDock.layoutAxis = landscapeWorkspaceActive
        ? MFQuickSessionDockLayoutAxisVertical
        : MFQuickSessionDockLayoutAxisHorizontal;
    self.quickSessionDockSnapshotApplyPending = self.quickSessionDockSnapshot != nil;
    MFOpenTimelineMark(@"attach:dock-snapshot");
    [self reconcileQuickSessionDockJointEnvelopeAnimated:NO];
    MFOpenTimelineMark(@"attach:dock-envelope");
    [self applyWindowLevelForCurrentPresentationRole];
    MFOpenTimelineMark(@"attach:level");
    // This is also the one-time per-bundle -> global migration commit. Once
    // seeded, every subsequent App reads the exact same geometry components.
    if (!landscapeWorkspaceActive) {
        [self persistGeometry];
    }
    MFOpenTimelineMark(@"attach:persisted");
    window.hidden = NO;
    MFOpenTimelineMark(@"attach:shown");
    // Resolve saved/default geometry while the shell is still transparent,
    // before either the native placeholder or the live surface is revealed.
    [window.rootViewController.view layoutIfNeeded];
    MFOpenTimelineMark(@"attach:laid-out");
    if (landscapeWorkspaceActive) {
        // The first conversion ran before root.window existed. Reconstruct
        // the default from the same physical plan, not that provisional local
        // center, before applying any saved position in the attached basis.
        self.normalCenter = [window.rootViewController.view
            convertPoint:CGPointMake(self.presentationGeometry.lightweightCenter.x,
                                     self.presentationGeometry.lightweightCenter.y)
            fromCoordinateSpace:window.screen.coordinateSpace];
        [self reloadGlobalLightweightGeometry];
        shell.center = self.normalCenter;
        shell.transform = [self shellTransformForScale:self.currentScale];
        self.compactCenter = [self compactCenterForLeft:self.compactOnLeft];
    }
    [self updateInputOwnership];
    [self applySystemSwitcherVisualOcclusion];

    rootController.sizeTransitionHandler = ^(CGSize size, NSString *reason) {
        [weakSelf updateForSceneSize:size reason:reason];
    };

    MFOpenTimelineMark(@"shell-attached");
    NSLog(@"[MeiFlow] small-window shell stage=attached frame=%@ scale=%.3f center=%@ landscapeWorkspace=%d provisionalColdLandscape=%d displayBasisStable=%d displayMappingReady=%d portraitLandscapeCard=%d displayOrientation=%ld displayBounds=%@ targetContentSize=%@ nativeHostSize=%@ nativeHostAspectMatches=%d clientSurfaceRotationApplied=0 interactionModel=flyme-aios2-small-window-6",
          NSStringFromCGRect(shell.frame),
          self.currentScale,
          NSStringFromCGPoint(shell.center),
          landscapeWorkspaceActive,
          provisionalColdLandscapeWorkspace,
          displayBasisStable,
          displayCoordinateMappingReady,
          portraitLandscapeCardActive,
          (long)displayOrientation,
          NSStringFromCGRect(displayBounds),
          NSStringFromCGSize(targetContentSize),
          NSStringFromCGSize(nativeHostSize),
          !targetConstrained ||
            MFSmallWindowOrientationAspectMatchesSize(
                targetAspect,
                (MFSmallWindowOrientationSize){
                    nativeHostSize.width, nativeHostSize.height}));
    return YES;
}

- (void)updateForSceneSize:(CGSize)size {
    [self updateForSceneSize:size reason:@"scene-size-change"];
}

// 459 (B34): reflow outcomes were MFVerboseLog only, so the layouts made
// during a flip could not be checked afterwards. Each outcome change and each
// commit goes into the session record through the interaction event handler
// directly: emitInteractionEvent: schedules a content layout pass, which
// would re-enter the reflow.
- (void)recordDisplayWorkspaceReflowOutcome:(NSString *)outcome
                                     reason:(NSString *)reason
                                    details:(NSDictionary<NSString *, id> *)details {
    NSMutableDictionary<NSString *, id> *expanded = [details mutableCopy] ?: [NSMutableDictionary dictionary];
    expanded[@"outcome"] = outcome ?: @"";
    expanded[@"reason"] = reason ?: @"";
    expanded[@"committed"] = @([outcome isEqualToString:@"committed"]);
    MFSmallWindowInteractionEventHandler handler = self.interactionEventHandler;
    if (handler != nil) {
        handler(@"display-workspace-reflow", [expanded copy]);
    }
}

- (void)reconcileDisplayWorkspaceForReason:(NSString *)reason {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self reconcileDisplayWorkspaceForReason:reason];
        });
        return;
    }
    [self updateForSceneSize:self.overlayWindow.bounds.size
                      reason:reason ?: @"external-display-state-change"];
}

- (NSDictionary<NSString *, id> *)displayWorkspaceContractDiagnosticSnapshot {
    UIScreen *screen = self.overlayWindow.screen ?: UIScreen.mainScreen;
    CGRect displayBounds = screen.coordinateSpace.bounds;
    NSInteger orientationValue = UIInterfaceOrientationUnknown;
    BOOL orientationResolved = MFResolveMainDisplayInterfaceOrientation(
        &orientationValue, NULL);
    UIInterfaceOrientation orientation =
        (UIInterfaceOrientation)orientationValue;
    BOOL displayBoundsUsable = !CGRectIsEmpty(displayBounds) &&
        CGRectGetWidth(displayBounds) > 0.0 &&
        CGRectGetHeight(displayBounds) > 0.0 &&
        fabs(CGRectGetWidth(displayBounds) -
             CGRectGetHeight(displayBounds)) > 0.5;
    BOOL displayLandscape = displayBoundsUsable &&
        CGRectGetWidth(displayBounds) > CGRectGetHeight(displayBounds);
    BOOL orientationLandscape = orientationResolved &&
        UIInterfaceOrientationIsLandscape(orientation);
    BOOL displayBasisStable = orientationResolved && displayBoundsUsable &&
        orientationLandscape == displayLandscape;
    CGRect overlayBounds = self.overlayWindow.bounds;
    CGRect rootBounds = self.overlayWindow.rootViewController.view.bounds;
    BOOL overlayBoundsUsable = !CGRectIsEmpty(overlayBounds) &&
        CGRectGetWidth(overlayBounds) > 0.0 &&
        CGRectGetHeight(overlayBounds) > 0.0;
    BOOL rootBoundsUsable = !CGRectIsEmpty(rootBounds) &&
        CGRectGetWidth(rootBounds) > 0.0 &&
        CGRectGetHeight(rootBounds) > 0.0;
    BOOL overlayRootBoundsMatch = overlayBoundsUsable && rootBoundsUsable &&
        fabs(CGRectGetWidth(overlayBounds) - CGRectGetWidth(rootBounds)) <= 0.5 &&
        fabs(CGRectGetHeight(overlayBounds) - CGRectGetHeight(rootBounds)) <= 0.5;
    BOOL presentationCanvasReady = NO;
    NSDictionary<NSString *, id> *canvasMapping = @{};
    if (displayBasisStable && overlayRootBoundsMatch) {
        if (displayLandscape) {
            CGAffineTransform transform = CGAffineTransformIdentity;
            NSDictionary<NSString *, id> *mapping = nil;
            presentationCanvasReady = MFSmallWindowResolveDisplayTransformForView(
                self.overlayWindow.rootViewController.view,
                screen,
                &transform,
                &mapping);
            canvasMapping = mapping ?: @{};
        } else {
            presentationCanvasReady =
                fabs(CGRectGetWidth(overlayBounds) -
                     CGRectGetWidth(displayBounds)) <= 0.5 &&
                fabs(CGRectGetHeight(overlayBounds) -
                     CGRectGetHeight(displayBounds)) <= 0.5;
        }
    }
    MFSmallWindowOrientationAspect targetAspect =
        (MFSmallWindowOrientationAspect)[
            self.targetOrientationPolicy[@"aspectValue"] integerValue];
    BOOL targetConstrained =
        [self.targetOrientationPolicy[@"constrained"] boolValue] &&
        targetAspect != MFSmallWindowOrientationAspectUnresolved;
    BOOL targetLandscape = targetAspect ==
        MFSmallWindowOrientationAspectLandscape;
    MFSmallWindowDisplayWorkspaceContractState state = {
        .displayBasisStable = displayBasisStable,
        .geometryValid = self.presentationGeometry.valid,
        .presentationCanvasReady = presentationCanvasReady,
        .displayLandscape = displayLandscape,
        .targetConstrained = targetConstrained,
        .targetLandscape = targetLandscape,
        .landscapeWorkspaceActive = self.landscapeWorkspaceActive,
        .portraitLandscapeCardActive = self.portraitLandscapeCardActive,
        .deferredReflowPending = self.displayWorkspaceReflowPending
    };
    BOOL satisfied = MFSmallWindowDisplayWorkspaceContractSatisfied(state);
    return @{
        @"satisfied": @(satisfied),
        @"displayBasisStable": @(displayBasisStable),
        @"displayOrientation": @(orientation),
        @"displayBounds": NSStringFromCGRect(displayBounds),
        @"displayLandscape": @(displayLandscape),
        @"geometryValid": @(self.presentationGeometry.valid),
        @"presentationCanvasReady": @(presentationCanvasReady),
        @"overlayBounds": NSStringFromCGRect(overlayBounds),
        @"rootBounds": NSStringFromCGRect(rootBounds),
        @"overlayRootBoundsMatch": @(overlayRootBoundsMatch),
        @"canvasMapping": canvasMapping ?: @{},
        @"targetConstrained": @(targetConstrained),
        @"targetLandscape": @(targetLandscape),
        @"landscapeWorkspaceActive": @(self.landscapeWorkspaceActive),
        @"portraitLandscapeCardActive": @(
            self.portraitLandscapeCardActive),
        @"deferredReflowPending": @(self.displayWorkspaceReflowPending),
        @"businessMutation": @NO
    };
}

- (BOOL)prepareHiddenBootstrapDisplayWorkspaceForRequest:
            (MFSmallWindowRequest *)request
                                  expectedDisplayLandscape:
            (BOOL)expectedDisplayLandscape
                                             diagnostics:
            (NSDictionary<NSString *, id> * _Nullable * _Nullable)diagnostics
                                                   error:(NSError **)error {
    if (![NSThread isMainThread] || request == nil || self.overlayWindow == nil ||
        self.shellView == nil || self.contentCardView == nil ||
        self.hostView == nil || self.hostRevealed ||
        self.clientLayerRevealAuthorized || self.shellView.alpha > 0.01 ||
        ![request.bundleIdentifier isEqualToString:
            self.geometryBundleIdentifier ?: @""]) {
        if (error != NULL) {
            *error = MFShellError(
                17,
                @"Hidden Bootstrap geometry requires the exact unrevealed shell."
            );
        }
        if (diagnostics != NULL) {
            *diagnostics = @{ @"retryable": @NO };
        }
        return NO;
    }
    NSDictionary<NSString *, id> *before =
        [self displayWorkspaceContractDiagnosticSnapshot];
    BOOL beforeFinalBasisMatches =
        [before[@"displayBasisStable"] boolValue] &&
        [before[@"displayLandscape"] boolValue] == expectedDisplayLandscape;
    BOOL beforeCanvasReady =
        [before[@"presentationCanvasReady"] boolValue];
    if (!beforeFinalBasisMatches || !beforeCanvasReady) {
        if (diagnostics != NULL) {
            *diagnostics = @{
                @"retryable": @YES,
                @"before": before ?: @{},
                @"expectedDisplayLandscape": @(expectedDisplayLandscape)
            };
        }
        if (error != NULL) {
            *error = MFShellError(
                18,
                @"The Bootstrap display basis is still transitional."
            );
        }
        return NO;
    }

    self.hiddenBootstrapDisplayReflowAuthorized = YES;
    @try {
        [self reconcileDisplayWorkspaceForReason:
            @"bootstrap-hidden-final-geometry"];
    } @finally {
        self.hiddenBootstrapDisplayReflowAuthorized = NO;
    }

    NSDictionary<NSString *, id> *after =
        [self displayWorkspaceContractDiagnosticSnapshot];
    BOOL afterFinalBasisMatches =
        [after[@"displayBasisStable"] boolValue] &&
        [after[@"displayLandscape"] boolValue] == expectedDisplayLandscape;
    BOOL prepared = [after[@"satisfied"] boolValue] &&
        afterFinalBasisMatches &&
        [after[@"presentationCanvasReady"] boolValue] &&
        !self.hostRevealed && !self.clientLayerRevealAuthorized &&
        self.shellView.alpha <= 0.01;
    BOOL retryable = !prepared && !self.hostRevealed &&
        !self.clientLayerRevealAuthorized && self.shellView.alpha <= 0.01;
    NSDictionary<NSString *, id> *result = @{
        @"prepared": @(prepared),
        @"retryable": @(retryable),
        @"expectedDisplayLandscape": @(expectedDisplayLandscape),
        @"before": before ?: @{},
        @"after": after ?: @{},
        @"shellFrame": NSStringFromCGRect(self.shellView.frame),
        @"contentFrame": NSStringFromCGRect([self.contentCardView
            convertRect:self.contentCardView.bounds
                 toView:self.overlayWindow]),
        @"hostRevealed": @(self.hostRevealed),
        @"shellAlpha": @(self.shellView.alpha),
        @"clientSurfaceRotationApplied": @NO,
        @"businessMutation": @"hidden-presenter-layout-only"
    };
    if (diagnostics != NULL) {
        *diagnostics = result;
    }
    MFVerboseLog(@"[MeiFlow] small-window evidence stage=bootstrap-hidden-geometry-prepared-v184 bundle=%@ prepared=%d retryable=%d expectedDisplayLandscape=%d shellFrame=%@ contentFrame=%@ displayWorkspace=%@ hostRevealed=0 shellAlpha=%.3f clientSurfaceRotationApplied=0 businessMutation=hidden-presenter-layout-only",
          request.bundleIdentifier ?: @"",
          prepared,
          retryable,
          expectedDisplayLandscape,
          result[@"shellFrame"],
          result[@"contentFrame"],
          after ?: @{},
          self.shellView.alpha);
    if (!prepared && error != NULL) {
        *error = MFShellError(
            19,
            @"The hidden Bootstrap shell did not reach its final geometry."
        );
    }
    return prepared;
}

- (void)queueContentLayout:(NSDictionary *)layout {
    NSDictionary *normalized=MFContentLayoutNormalize(layout);
    if(!normalized||self.liveDismissalStarted)return;
    if([normalized isEqual:self.appliedContentLayout] &&
        [self.hostView isKindOfClass:MFSceneSurfaceContainerView.class] &&
        [((MFSceneSurfaceContainerView *)self.hostView).contentLayout isEqual:normalized])return;
    self.pendingContentLayout=normalized;
    self.displayWorkspaceReflowPending=YES;
    [self schedulePendingContentLayout];
}

- (void)schedulePendingContentLayout {
    if(!self.pendingContentLayout||!self.overlayWindow||self.contentLayoutDrainScheduled||self.liveDismissalStarted)return;
    self.contentLayoutDrainScheduled=YES;
    __weak typeof(self) weakSelf=self;
    dispatch_async(dispatch_get_main_queue(), ^{
        __strong typeof(weakSelf) self=weakSelf;
        if(!self)return;self.contentLayoutDrainScheduled=NO;
        if(self.pendingContentLayout&&self.overlayWindow&&!self.liveDismissalStarted)
            [self reconcileDisplayWorkspaceForReason:@"content-layout-pending"];
    });
}

- (void)rememberContentLayoutProfile {
    if(!self.hostRevealed||self.liveDismissalStarted||![self hasStableGeometryCoordinateSpace]||self.targetContentSize.width<=0)return;
    CGRect bounds=self.overlayWindow.screen.coordinateSpace.bounds;
    if(bounds.size.width<=0||bounds.size.height<=0)return;
    if(!self.contentLayoutProfiles)self.contentLayoutProfiles=[NSMutableDictionary dictionary];
    NSString *key=[NSString stringWithFormat:@"%d:%d",self.landscapeWorkspaceActive,self.targetContentSize.width>self.targetContentSize.height];
    CGPoint c=MFSmallWindowPhysicalPointForView(self.overlayWindow.rootViewController.view,self.normalCenter);
    self.contentLayoutProfiles[key]=@{@"scale":@(self.currentScale),@"x":@((c.x-bounds.origin.x)/bounds.size.width),@"y":@((c.y-bounds.origin.y)/bounds.size.height)};
}

- (void)updateForSceneSize:(CGSize)size reason:(NSString *)reason {
    [self alignPresentedControllerWithDisplayForReason:reason];
    if (self.liveDismissalStarted || self.overlayWindow == nil || self.shellView == nil ||
        self.contentCardView == nil || self.hostView == nil ||
        size.width <= 0.0 || size.height <= 0.0 ||
        self.displayWorkspaceReflowInProgress) {
        return;
    }
    BOOL preserveLiveSource=self.interactiveShrink.sourceCaptured &&
        !self.interactiveShrink.underlayReady && self.hostRevealed;
    MFSmallWindowTransitionCard shrinkCard;CGPoint shrinkVelocity;NSUInteger shrinkGeneration;
    BOOL shrinkPreviewOwned=[self captureShrinkPreviewForReflowCard:&shrinkCard velocity:&shrinkVelocity
                                                         generation:&shrinkGeneration];
    @try {
    UIScreen *screen = self.overlayWindow.screen ?: UIScreen.mainScreen;
    CGRect displayBounds = screen.coordinateSpace.bounds;
    // 461 (B34): the overlay window is portrait-locked and keeps its fixed
    // frame; `size` is the window's own size from a layout pass and sizes
    // nothing. Display orientation changes reach this method through the
    // front-display and bridge events and are detected below (orientation,
    // display bounds, mapping).
    CGSize previousSceneSize = self.overlayWindow.bounds.size;
    if (self.liveFullscreenPresentation) {
        if (!CGRectEqualToRect(displayBounds,self.fullscreenDisplayBounds)) {
            self.fullscreenDisplayBounds=displayBounds;
            MFSmallWindowTransitionPose current=[self interruptVisualTransition];
            MFSmallWindowTransitionPose target=[self fullscreenTargetPose];
            [self ensureVisualTransition];
            if([self.visualTransition beginFromPose:current toPose:target])
                [self.visualTransition settleToProgress:1 duration:MFShellAnimationDuration(MF_SMALL_WINDOW_MOTION_SETTLE_DURATION) completion:nil];
        }
        return;
    }

    NSInteger orientationValue = UIInterfaceOrientationUnknown;
    BOOL orientationResolved = MFResolveMainDisplayInterfaceOrientation(
        &orientationValue, NULL);
    UIInterfaceOrientation orientation =
        (UIInterfaceOrientation)orientationValue;
    BOOL displayBoundsUsable = !CGRectIsEmpty(displayBounds) &&
        CGRectGetWidth(displayBounds) > 0.0 &&
        CGRectGetHeight(displayBounds) > 0.0 &&
        fabs(CGRectGetWidth(displayBounds) -
             CGRectGetHeight(displayBounds)) > 0.5;
    BOOL displayBoundsLandscape = displayBoundsUsable &&
        CGRectGetWidth(displayBounds) > CGRectGetHeight(displayBounds);
    BOOL orientationLandscape = orientationResolved &&
        UIInterfaceOrientationIsLandscape(orientation);
    BOOL stableDisplayBasis = orientationResolved && displayBoundsUsable &&
        orientationLandscape == displayBoundsLandscape;
    if (!stableDisplayBasis) {
        self.displayWorkspaceReflowPending = YES;
        NSString *signature = [NSString stringWithFormat:
            @"deferred;orientationResolved=%d;orientation=%ld;bounds=%@",
            orientationResolved,
            (long)orientation,
            NSStringFromCGRect(displayBounds)];
        if (![signature isEqualToString:
                self.displayWorkspaceEvidenceSignature ?: @""]) {
            self.displayWorkspaceEvidenceSignature = signature;
            [self recordDisplayWorkspaceReflowOutcome:@"deferred-orientation-bounds-transitional"
                                               reason:reason
                                              details:@{
                @"orientationResolved": @(orientationResolved),
                @"orientation": @(orientation),
                @"displayBounds": NSStringFromCGRect(displayBounds),
                @"sceneSize": NSStringFromCGSize(size)
            }];
            MFVerboseLog(@"[MeiFlow] small-window evidence stage=native-presentation-reflow reason=%@ committed=0 stableDisplayBasis=0 orientationResolved=%d displayOrientation=%ld displayBounds=%@ sceneSize=%@ failure=orientation-bounds-transitional clientSurfaceRotationApplied=0 businessMutation=0",
                  reason ?: @"unknown",
                  orientationResolved,
                  (long)orientation,
                  NSStringFromCGRect(displayBounds),
                  NSStringFromCGSize(size));
        }
        return;
    }

    BOOL panTransitionActive = [self lightweightPanTransitionActive];
    UIGestureRecognizerState miniState =
        self.miniSystemGestureRecognizer.state;
    UIGestureRecognizerState edgeState = self.edgeHiddenPanGesture.state;
    BOOL miniTransitionActive =
        miniState == UIGestureRecognizerStateBegan ||
        miniState == UIGestureRecognizerStateChanged ||
        edgeState == UIGestureRecognizerStateBegan ||
        edgeState == UIGestureRecognizerStateChanged;
    BOOL quickSessionTransitionDefersReflow =
        self.quickSessionDockTransitionActive &&
        !preserveLiveSource && !(self.hiddenBootstrapDisplayReflowAuthorized &&
          !self.hostRevealed && self.shellView.alpha <= 0.01);
    BOOL roleDefersReflow = self.clientSurfaceFrozen ||
        quickSessionTransitionDefersReflow || panTransitionActive ||
        miniTransitionActive;
    if (roleDefersReflow) {
        self.displayWorkspaceReflowPending = YES;
        NSString *signature = [NSString stringWithFormat:
            @"deferred-role;landscape=%d;bounds=%@;mode=%lu",
            displayBoundsLandscape,
            NSStringFromCGRect(displayBounds),
            (unsigned long)self.presentationMode];
        if (![signature isEqualToString:
                self.displayWorkspaceEvidenceSignature ?: @""]) {
            self.displayWorkspaceEvidenceSignature = signature;
            [self recordDisplayWorkspaceReflowOutcome:@"deferred-presentation-role"
                                               reason:reason
                                              details:@{
                @"displayBounds": NSStringFromCGRect(displayBounds),
                @"sceneSize": NSStringFromCGSize(size),
                @"presentationMode": @(self.presentationMode),
                @"clientSurfaceFrozen": @(self.clientSurfaceFrozen),
                @"quickDockTransition": @(self.quickSessionDockTransitionActive),
                @"panTransition": @(panTransitionActive),
                @"miniTransition": @(miniTransitionActive)
            }];
            MFVerboseLog(@"[MeiFlow] small-window evidence stage=native-presentation-reflow reason=%@ committed=0 stableDisplayBasis=1 displayOrientation=%ld displayBounds=%@ sceneSize=%@ presentation=%lu compact=%d edgeHidden=%d clientSurfaceFrozen=%d quickDockTransition=%d panTransition=%d miniTransition=%d failure=presentation-role-defers-reflow clientSurfaceRotationApplied=0 businessMutation=0",
                  reason ?: @"unknown",
                  (long)orientation,
                  NSStringFromCGRect(displayBounds),
                  NSStringFromCGSize(size),
                  (unsigned long)self.presentationMode,
                  self.compact,
                  self.edgeHidden,
                  self.clientSurfaceFrozen,
                  self.quickSessionDockTransitionActive,
                  panTransitionActive,
                  miniTransitionActive);
        }
        [self updateInteractionRegions];
        return;
    }

    NSDictionary *layout=self.pendingContentLayout ?: self.appliedContentLayout;
    MFSceneSurfaceContainerView *container=[self.hostView isKindOfClass:MFSceneSurfaceContainerView.class]?(id)self.hostView:nil;
    if(layout && (!container||![container canApplyContentLayout:layout])) {
        self.displayWorkspaceReflowPending=YES;
        NSString *signature=[NSString stringWithFormat:@"content-layout-wait:%@:%@",layout[@"sceneBounds"],NSStringFromCGRect(container.presentationView.bounds)];
        if(![self.displayWorkspaceEvidenceSignature isEqual:signature]) {
            self.displayWorkspaceEvidenceSignature=signature;
            NSLog(@"[MeiFlow] content-layout-deferred bundle=%@ reason=native-canvas-not-ready expected=%@ actual=%@",self.geometryBundleIdentifier,layout[@"sceneBounds"],NSStringFromCGRect(container.presentationView.bounds));
        }
        return; // Wait for matching native bounds; never destroy a live Scene for a transient layout.
    }
    BOOL contentChanged=self.pendingContentLayout!=nil;
    MFContentLayoutGeometry contentGeometry=MFContentLayoutParse(layout);
    CGSize nativeHostSize = contentGeometry.valid?contentGeometry.windowBounds.size:self.hostView.bounds.size;
    CGSize targetContentSize = contentGeometry.valid?contentGeometry.windowBounds.size:(self.targetContentSize.width > 0.0 &&
        self.targetContentSize.height > 0.0 ? self.targetContentSize :
        nativeHostSize);
    if (nativeHostSize.width <= 0.0 || nativeHostSize.height <= 0.0 ||
        targetContentSize.width <= 0.0 || targetContentSize.height <= 0.0) {
        return;
    }
    MFSmallWindowPresentationGeometry presentationGeometry =
        [self currentPresentationGeometryForDisplayBounds:displayBounds
                                         nativeContentSize:targetContentSize];
    if (!presentationGeometry.valid) {
        return;
    }
    MFSmallWindowOrientationAspect targetAspect =
        (MFSmallWindowOrientationAspect)[
            self.targetOrientationPolicy[@"aspectValue"] integerValue];
    if(contentGeometry.valid)targetAspect=targetContentSize.width>targetContentSize.height?MFSmallWindowOrientationAspectLandscape:MFSmallWindowOrientationAspectPortrait;
    BOOL targetConstrained =
        (contentGeometry.valid||[self.targetOrientationPolicy[@"constrained"] boolValue]) &&
        targetAspect != MFSmallWindowOrientationAspectUnresolved;
    BOOL desiredLandscapeWorkspace = displayBoundsLandscape;
    BOOL desiredPortraitLandscapeCard = targetConstrained &&
        targetAspect == MFSmallWindowOrientationAspectLandscape &&
        !desiredLandscapeWorkspace;
    BOOL sceneSizeChanged = !CGSizeEqualToSize(
        previousSceneSize, self.overlayWindow.bounds.size);
    BOOL workspaceChanged =
        self.landscapeWorkspaceActive != desiredLandscapeWorkspace;
    BOOL orientationChanged =
        self.landscapeWorkspaceOrientation != orientation;
    BOOL displayBoundsChanged = !CGRectEqualToRect(
        self.landscapeDisplayBounds, displayBounds);
    BOOL portraitCardChanged =
        self.portraitLandscapeCardActive != desiredPortraitLandscapeCard;
    // 460 (B34): a reflow triggered by the foreground bridge before UIKit
    // rotated the window placed the shell for that instant; after the
    // rotation nothing else reads as changed, and the shell stayed on the far
    // side (device 2026-10-20 18:06:14). The root-view-to-display mapping of
    // the last commit is compared with the current one.
    BOOL mappingChanged = NO;
    if (desiredLandscapeWorkspace && self.landscapeWorkspaceActive &&
        self.committedDisplayMappingValid) {
        CGAffineTransform currentMapping = CGAffineTransformIdentity;
        if (MFSmallWindowResolveDisplayTransformForView(
                self.overlayWindow.rootViewController.view, screen,
                &currentMapping, NULL)) {
            CGAffineTransform committed = self.committedDisplayMappingTransform;
            mappingChanged = !MFSmallWindowRotationBasisAgrees(
                currentMapping.a, currentMapping.b, currentMapping.c, currentMapping.d,
                committed.a, committed.b, committed.c, committed.d);
        }
    }
    if (!sceneSizeChanged && !workspaceChanged && !orientationChanged &&
        !displayBoundsChanged && !portraitCardChanged && !contentChanged && !mappingChanged) {
        self.displayWorkspaceReflowPending = NO;
        // Root attachment/safe-area readiness can finish without a size change.
        [self reconcileQuickSessionDockJointEnvelopeAnimated:NO];
        return;
    }
    // 463 (B35): a display orientation change is handed to the keyboard
    // carrier, which re-bases a mounted keyboard through its display-basis
    // geometry (its window is portrait-locked since 463) and dismisses it
    // only when the re-base cannot run.
    BOOL keyboardDisplayChangeScheduled = NO;
    if ((orientationChanged || displayBoundsChanged) &&
        self.landscapeWorkspaceOrientation != UIInterfaceOrientationUnknown) {
        keyboardDisplayChangeScheduled = [[MFKeyboardCarrierController sharedController]
            handleDisplayChangeForReason:reason];
    }

    CGRect sceneBounds = self.overlayWindow.bounds;
    MFSmallWindowLandscapeWorkspaceGeometry landscapeGeometry = {0};
    MFSmallWindowLightweightGeometry lightweightGeometry = {0};
    CGAffineTransform displayTransform = CGAffineTransformIdentity;
    NSDictionary<NSString *, id> *mappingDetails = @{};
    if (desiredLandscapeWorkspace) {
        landscapeGeometry = MFSmallWindowCalculateLandscapeWorkspaceGeometry(
            (MFSmallWindowGeometryRect){
                displayBounds.origin.x,
                displayBounds.origin.y,
                displayBounds.size.width,
                displayBounds.size.height
            },
            (MFSmallWindowGeometrySize){
                targetContentSize.width,
                targetContentSize.height
            });
        BOOL mappingResolved = MFSmallWindowResolveDisplayTransformForView(
            self.overlayWindow.rootViewController.view,
            screen,
            &displayTransform,
            &mappingDetails);
        if (!landscapeGeometry.valid || !mappingResolved) {
            self.displayWorkspaceReflowPending = YES;
            NSString *signature = [NSString stringWithFormat:
                @"deferred-mapping;geometry=%d;mapping=%d;bounds=%@",
                landscapeGeometry.valid,
                mappingResolved,
                NSStringFromCGRect(displayBounds)];
            if (![signature isEqualToString:
                    self.displayWorkspaceEvidenceSignature ?: @""]) {
                self.displayWorkspaceEvidenceSignature = signature;
                [self recordDisplayWorkspaceReflowOutcome:@"deferred-landscape-mapping"
                                                   reason:reason
                                                  details:@{
                    @"geometryReady": @(landscapeGeometry.valid),
                    @"mappingReady": @(mappingResolved),
                    @"displayBounds": NSStringFromCGRect(displayBounds),
                    @"sceneSize": NSStringFromCGSize(size),
                    @"mapping": mappingDetails ?: @{}
                }];
                MFVerboseLog(@"[MeiFlow] small-window evidence stage=native-presentation-reflow reason=%@ committed=0 stableDisplayBasis=1 displayOrientation=%ld displayBounds=%@ sceneSize=%@ geometryReady=%d mappingReady=%d mapping=%@ failure=landscape-geometry-or-coordinate-mapping-unavailable clientSurfaceRotationApplied=0 businessMutation=0",
                      reason ?: @"unknown",
                      (long)orientation,
                      NSStringFromCGRect(displayBounds),
                      NSStringFromCGSize(size),
                      landscapeGeometry.valid,
                      mappingResolved,
                      mappingDetails ?: @{});
            }
            return;
        }
    } else {
        lightweightGeometry = desiredPortraitLandscapeCard && !contentGeometry.valid ?
            MFSmallWindowCalculatePortraitLandscapeCardGeometry(
                (MFSmallWindowGeometryRect){
                    sceneBounds.origin.x,
                    sceneBounds.origin.y,
                    sceneBounds.size.width,
                    sceneBounds.size.height
                },
                (MFSmallWindowGeometryInsets){
                    self.overlayWindow.safeAreaInsets.top,
                    self.overlayWindow.safeAreaInsets.left,
                    self.overlayWindow.safeAreaInsets.bottom,
                    self.overlayWindow.safeAreaInsets.right
                }) : MFSmallWindowCalculateLightweightGeometry(
                (MFSmallWindowGeometryRect){
                    sceneBounds.origin.x,
                    sceneBounds.origin.y,
                    sceneBounds.size.width,
                    sceneBounds.size.height
                },
                (MFSmallWindowGeometryInsets){
                    self.overlayWindow.safeAreaInsets.top,
                    self.overlayWindow.safeAreaInsets.left,
                    self.overlayWindow.safeAreaInsets.bottom,
                    self.overlayWindow.safeAreaInsets.right
                },
                (MFSmallWindowGeometrySize){
                    targetContentSize.width,
                    targetContentSize.height
                },
                MFSmallWindowGlobalGeometryPreferenceCGFloat(
                    @"Scale", self.geometryBundleIdentifier, 1.0),
                MFSmallWindowGlobalGeometryPreferenceCGFloat(
                    @"CenterXRatio", self.geometryBundleIdentifier, 0.50),
                MFSmallWindowGlobalGeometryPreferenceCGFloat(
                    @"CenterYRatio", self.geometryBundleIdentifier, 0.50));
        if (!lightweightGeometry.valid) {
            return;
        }
    }

    CGRect physicalSafeBounds = CGRectGetWidth(displayBounds) >
            CGRectGetHeight(displayBounds)
        ? displayBounds
        : UIEdgeInsetsInsetRect(displayBounds, self.overlayWindow.safeAreaInsets);
    BOOL usesPortraitLandscapeMiniProfile =
        CGRectGetWidth(displayBounds) < CGRectGetHeight(displayBounds) &&
        targetContentSize.width > targetContentSize.height;
    NSString *miniCenterYComponent =
        CGRectGetWidth(displayBounds) > CGRectGetHeight(displayBounds)
            ? MFShellLandscapeGeometryComponent(
                @"MiniCenterYRatio", targetContentSize)
            : usesPortraitLandscapeMiniProfile
                ? @"LandscapeMiniCenterYRatio"
                : @"MiniCenterYRatio";
    MFSmallWindowShellGeometryPlanInput shellPlanInput = {0};
    shellPlanInput.sceneBounds = sceneBounds;
    shellPlanInput.displayBounds = displayBounds;
    shellPlanInput.physicalSafeBounds = physicalSafeBounds;
    shellPlanInput.safeInsets = (MFSmallWindowGeometryInsets){
        self.overlayWindow.safeAreaInsets.top,
        self.overlayWindow.safeAreaInsets.left,
        self.overlayWindow.safeAreaInsets.bottom,
        self.overlayWindow.safeAreaInsets.right
    };
    shellPlanInput.targetContentSize = targetContentSize;
    shellPlanInput.requestedScale =
        MFSmallWindowGlobalGeometryPreferenceCGFloat(
            @"Scale", self.geometryBundleIdentifier, 1.0);
    shellPlanInput.centerXRatio =
        MFSmallWindowGlobalGeometryPreferenceCGFloat(
            @"CenterXRatio", self.geometryBundleIdentifier, 0.50);
    shellPlanInput.centerYRatio =
        MFSmallWindowGlobalGeometryPreferenceCGFloat(
            @"CenterYRatio", self.geometryBundleIdentifier, 0.50);
    shellPlanInput.miniCenterYRatio =
        MFSmallWindowGlobalGeometryPreferenceCGFloat(
            miniCenterYComponent, self.geometryBundleIdentifier, -1.0);
    shellPlanInput.landscapeWorkspaceActive = desiredLandscapeWorkspace;
    shellPlanInput.portraitLandscapeCardActive = desiredPortraitLandscapeCard &&
        !contentGeometry.valid;
    shellPlanInput.miniProfileKey = miniCenterYComponent;
    MFSmallWindowShellGeometryPlan *shellPlan =
        [MFSmallWindowShellGeometryPlan planWithInput:shellPlanInput];
    if (!shellPlan.valid) {
        self.displayWorkspaceReflowPending = YES;
        return;
    }
    lightweightGeometry = shellPlan.lightweightGeometry;
    presentationGeometry = shellPlan.presentationGeometry;
    landscapeGeometry = shellPlan.landscapeWorkspaceGeometry;

    NSString *shellTokenBefore = MFSmallWindowSurfaceObjectToken(self.shellView);
    NSString *hostTokenBefore = MFSmallWindowSurfaceObjectToken(self.hostView);
    CGRect shellFrameBefore = self.shellView.frame;
    CGRect contentFrameBefore = [self.contentCardView
        convertRect:self.contentCardView.bounds toView:self.overlayWindow];
    BOOL oldLandscapeWorkspace = self.landscapeWorkspaceActive;
    CGPoint oldCenter=MFSmallWindowPhysicalPointForView(self.overlayWindow.rootViewController.view,self.normalCenter);
    CGFloat oldMiniY=MFSmallWindowPhysicalPointForView(self.overlayWindow.rootViewController.view,self.compactCenter).y;
    if(!workspaceChanged&&!orientationChanged&&!displayBoundsChanged)[self rememberContentLayoutProfile];
    [self.visualTransition stopPreservingCurrentPose];
    if(contentGeometry.valid && ![container applyContentLayout:layout])return;
    if(contentGeometry.valid) {
        self.targetContentSize=targetContentSize;
        self.targetOrientationPolicy=@{@"resolved":@YES,@"constrained":@YES,@"aspectValue":@(targetAspect),
            @"aspect":targetAspect==MFSmallWindowOrientationAspectLandscape?@"landscape":@"portrait",@"source":@"client-window-content-layout"};
        self.appliedContentLayout=layout;self.pendingContentLayout=nil;
    }
    self.displayWorkspaceReflowInProgress = YES;
    self.presentationTransitionGeneration += 1;
    self.shellView.transform = CGAffineTransformIdentity;

    CGSize contentSize;
    CGSize shellSize;
    CGPoint shellCenter;
    CGFloat presentationScale;
    if (desiredLandscapeWorkspace) {
        contentSize = CGSizeMake(
            landscapeGeometry.contentSize.width,
            landscapeGeometry.contentSize.height);
        shellSize = CGSizeMake(
            landscapeGeometry.shellSize.width,
            landscapeGeometry.shellSize.height);
        presentationScale = MIN(
            contentSize.width / nativeHostSize.width,
            contentSize.height / nativeHostSize.height);
        MFSmallWindowGeometryRect visual =
            landscapeGeometry.shellVisualFrame;
        CGPoint physicalCenter = CGPointMake(
            visual.x + visual.width * 0.5,
            visual.y + visual.height * 0.5);
        shellCenter = [self.overlayWindow.rootViewController.view
            convertPoint:physicalCenter
            fromCoordinateSpace:screen.coordinateSpace];
        self.landscapeWorkspaceActive = YES;
        self.landscapeWorkspaceEverActive = YES;
        self.landscapeWorkspaceOrientation = orientation;
        self.landscapeDisplayBounds = displayBounds;
        self.landscapeWorkspaceGeometry = landscapeGeometry;
        self.portraitLandscapeCardActive = NO;
        self.displayCoordinateMappingDetails = mappingDetails ?: @{};
        self.committedDisplayMappingTransform = displayTransform;
        self.committedDisplayMappingValid = YES;
        self.currentScale = 1.0;
        self.quickSessionDockView.layoutAxis =
            MFQuickSessionDockLayoutAxisVertical;
    } else {
        contentSize = CGSizeMake(
            lightweightGeometry.contentSize.width,
            lightweightGeometry.contentSize.height);
        shellSize = CGSizeMake(
            lightweightGeometry.shellSize.width,
            lightweightGeometry.shellSize.height);
        presentationScale = MIN(
            contentSize.width / nativeHostSize.width,
            contentSize.height / nativeHostSize.height);
        shellCenter = CGPointMake(
            lightweightGeometry.shellCenterX,
            lightweightGeometry.shellCenterY);
        BOOL exitedLandscapeWorkspace = self.landscapeWorkspaceActive;
        self.landscapeWorkspaceActive = NO;
        self.landscapeWorkspaceOrientation = orientation;
        self.landscapeDisplayBounds = displayBounds;
        self.landscapeWorkspaceGeometry =
            (MFSmallWindowLandscapeWorkspaceGeometry){0};
        self.portraitLandscapeCardActive =
            desiredPortraitLandscapeCard;
        // 453: the display left landscape while this shell was hosted beside
        // a landscape App. Hand the decision to the worker outside this
        // layout pass; it runs about a second before the front display
        // reports the home screen.
        if (exitedLandscapeWorkspace && self.landscapeWorkspaceExitHandler != nil) {
            void (^exitHandler)(NSString *) = self.landscapeWorkspaceExitHandler;
            NSString *exitReason = reason ?: @"";
            dispatch_async(dispatch_get_main_queue(), ^{ exitHandler(exitReason); });
        }
        self.displayCoordinateMappingDetails = @{};
        self.committedDisplayMappingValid = NO;
        self.currentScale = lightweightGeometry.scale;
        self.quickSessionDockView.layoutAxis =
            MFQuickSessionDockLayoutAxisHorizontal;
    }

    self.shellView.bounds = CGRectMake(
        0.0, 0.0, shellSize.width, shellSize.height);
    self.contentCardView.frame = CGRectMake(
        0.0, 0.0, contentSize.width, contentSize.height);
    self.contentCardView.backgroundColor =
        self.portraitLandscapeCardActive ? UIColor.blackColor :
        UIColor.systemBackgroundColor;
    self.hostView.center = CGPointMake(
        CGRectGetMidX(self.contentCardView.bounds),
        CGRectGetMidY(self.contentCardView.bounds));
    self.hostView.transform = CGAffineTransformMakeScale(
        presentationScale, presentationScale);
    self.bottomIndicatorView.frame = MFShellIndicatorFrame(
            contentSize,self.landscapeWorkspaceActive);
    self.shellView.center = shellCenter;
    self.normalCenter = shellCenter;
    self.presentationGeometry = presentationGeometry;
    if (desiredLandscapeWorkspace) {
        [self reloadGlobalLightweightGeometry];
        self.shellView.center = self.normalCenter;
    }
    // Landscape placement was fully resolved immediately above. The content
    // mapping may change its native canvas, but must not overwrite that pose
    // with a second .5/.5 fallback or a transient content-layout cache.
    // User drag/resize positions already persist in the shape-specific profile.
    if(contentGeometry.valid && !desiredLandscapeWorkspace) {
        NSString *key=[NSString stringWithFormat:@"%d:%d",desiredLandscapeWorkspace,targetContentSize.width>targetContentSize.height];
        NSDictionary *profile=self.contentLayoutProfiles[key];
        CGFloat x=profile?[profile[@"x"]doubleValue]:(!workspaceChanged&&!orientationChanged?(oldCenter.x-displayBounds.origin.x)/displayBounds.size.width:.5);
        CGFloat y=profile?[profile[@"y"]doubleValue]:(!workspaceChanged&&!orientationChanged?(oldCenter.y-displayBounds.origin.y)/displayBounds.size.height:.5);
        if(profile)self.currentScale=[profile[@"scale"]doubleValue];
        else if(desiredPortraitLandscapeCard) {
            self.currentScale=MFSmallWindowGlobalGeometryPreferenceCGFloat(@"PortraitLandscapeScale",self.geometryBundleIdentifier,1);
            x=MFSmallWindowGlobalGeometryPreferenceCGFloat(@"PortraitLandscapeCenterXRatio",self.geometryBundleIdentifier,x);
            y=MFSmallWindowGlobalGeometryPreferenceCGFloat(@"PortraitLandscapeCenterYRatio",self.geometryBundleIdentifier,y);
        }
        CGRect safe=MFSmallWindowPhysicalSafeBoundsForView(self.overlayWindow.rootViewController.view);
        CGFloat maxScale=MIN(MFSmallWindowMaximumScale,MIN((safe.size.width-12)/shellSize.width,(safe.size.height-12)/shellSize.height));
        self.currentScale=MFClamp(self.currentScale,MIN(MFSmallWindowMinimumScale,maxScale),maxScale);
        CGPoint center=CGPointMake(displayBounds.origin.x+MFClamp(x,0,1)*displayBounds.size.width,displayBounds.origin.y+MFClamp(y,0,1)*displayBounds.size.height);
        CGFloat hw=shellSize.width*self.currentScale*.5,hh=shellSize.height*self.currentScale*.5;
        center.x=MFClamp(center.x,CGRectGetMinX(safe)+hw+6,CGRectGetMaxX(safe)-hw-6);
        center.y=MFClamp(center.y,CGRectGetMinY(safe)+hh+6,CGRectGetMaxY(safe)-hh-6);
        self.normalCenter=MFSmallWindowViewPointForPhysicalPoint(self.overlayWindow.rootViewController.view,center);
        self.shellView.center=self.normalCenter;
    }
    if (self.compact || self.edgeHidden) {
        self.compactCenter = [self compactCenterForLeft:self.compactOnLeft preferredPhysicalY:contentChanged&&!workspaceChanged&&!orientationChanged?oldMiniY:NAN];
        self.shellView.center = self.compactCenter;
        self.shellView.transform = [self shellTransformForScale:
            self.presentationGeometry.miniRoleScale];
    } else {
        self.shellView.transform = [self shellTransformForScale:self.currentScale];
    }
    self.shellView.hidden = self.edgeHidden;
    // A native startup view is intentionally visible before live input is
    // authorized. Reflow must not blank it while waiting for the first layer.
    self.shellView.alpha = (self.hostRevealed || self.nativeStartupContentView != nil) && !self.edgeHidden ? 1.0 : 0.0;
    [self layoutNativeStartupView];
    self.lastInteraction = @"native-presentation-reflow";
    [self updateInteractionRegions];
    [self applyWindowLevelForCurrentPresentationRole];
    self.displayWorkspaceReflowPending = NO;
    self.displayWorkspaceReflowInProgress = NO;
    if(contentGeometry.valid) {
        MFLogPresentationContinuity([@"reflow-commit:" stringByAppendingString:reason ?: @""],
            [self presentationContinuitySnapshot]);
        [self rememberContentLayoutProfile];
        NSLog(@"[MeiFlow] small-window content-layout-applied bundle=%@ mode=%lu window=%@ scene=%@ matrix=%@ shell=%@",
            self.geometryBundleIdentifier,(unsigned long)self.presentationMode,layout[@"windowBounds"],layout[@"sceneBounds"],layout[@"windowToScene"],NSStringFromCGRect(self.shellView.frame));
    }

    CGRect shellFrameAfter = self.shellView.frame;
    CGRect contentFrameAfter = [self.contentCardView
        convertRect:self.contentCardView.bounds toView:self.overlayWindow];
    BOOL shellIdentityPreserved = [shellTokenBefore isEqualToString:
        MFSmallWindowSurfaceObjectToken(self.shellView)];
    BOOL hostIdentityPreserved = [hostTokenBefore isEqualToString:
        MFSmallWindowSurfaceObjectToken(self.hostView)];
    NSString *signature = [NSString stringWithFormat:
        @"committed;landscape=%d;orientation=%ld;bounds=%@;shell=%@;content=%@",
        desiredLandscapeWorkspace,
        (long)orientation,
        NSStringFromCGRect(displayBounds),
        NSStringFromCGRect(shellFrameAfter),
        NSStringFromCGRect(contentFrameAfter)];
    self.displayWorkspaceEvidenceSignature = signature;
    [self recordDisplayWorkspaceReflowOutcome:@"committed"
                                       reason:reason
                                      details:@{
        @"oldLandscapeWorkspace": @(oldLandscapeWorkspace),
        @"newLandscapeWorkspace": @(desiredLandscapeWorkspace),
        @"orientation": @(orientation),
        @"displayBounds": NSStringFromCGRect(displayBounds),
        @"sceneSize": NSStringFromCGSize(size),
        @"windowBounds": NSStringFromCGRect(self.overlayWindow.bounds),
        @"shellBefore": NSStringFromCGRect(shellFrameBefore),
        @"shellAfter": NSStringFromCGRect(shellFrameAfter),
        @"contentBefore": NSStringFromCGRect(contentFrameBefore),
        @"contentAfter": NSStringFromCGRect(contentFrameAfter),
        @"presentationScale": @(presentationScale),
        @"mappingReady": @(!desiredLandscapeWorkspace || [mappingDetails[@"resolved"] boolValue]),
        @"shellIdentityPreserved": @(shellIdentityPreserved),
        @"hostIdentityPreserved": @(hostIdentityPreserved),
        @"mappingChanged": @(mappingChanged),
        @"keyboardDisplayChangeScheduled": @(keyboardDisplayChangeScheduled)
    }];
    MFVerboseLog(@"[MeiFlow] small-window evidence stage=native-presentation-reflow reason=%@ committed=1 stableDisplayBasis=1 oldLandscapeWorkspace=%d newLandscapeWorkspace=%d displayOrientation=%ld displayBounds=%@ sceneSize=%@ targetContentSize=%@ nativeHostSize=%@ shellBefore=%@ shellAfter=%@ contentBefore=%@ contentAfter=%@ presentationScale=%.6f mappingReady=%d shellIdentityPreserved=%d hostIdentityPreserved=%d inputContractSatisfied=%d clientSurfaceRotationApplied=0 businessMutation=presenter-layout-only",
          reason ?: @"unknown",
          oldLandscapeWorkspace,
          desiredLandscapeWorkspace,
          (long)orientation,
          NSStringFromCGRect(displayBounds),
          NSStringFromCGSize(size),
          NSStringFromCGSize(targetContentSize),
          NSStringFromCGSize(nativeHostSize),
          NSStringFromCGRect(shellFrameBefore),
          NSStringFromCGRect(shellFrameAfter),
          NSStringFromCGRect(contentFrameBefore),
          NSStringFromCGRect(contentFrameAfter),
          presentationScale,
          !desiredLandscapeWorkspace ||
              [mappingDetails[@"resolved"] boolValue],
          shellIdentityPreserved,
          hostIdentityPreserved,
          self.inputContractSatisfied);
    } @finally {
        // The reflow wrote resting geometry to the model. A card in motion must
        // be redrawn at its in-flight pose in this same transaction, or that
        // resting pose shows (the 360 landing jump; in 363 the card stayed
        // there and no longer followed the finger).
        [self resumeShrinkPreviewAfterReflowOwned:shrinkPreviewOwned generation:shrinkGeneration
                                             card:shrinkCard velocity:shrinkVelocity
                               preserveLiveSource:preserveLiveSource];
    }

}

- (BOOL)reconcileStagedHostGeometryForRequest:
            (MFSmallWindowRequest *)request
                                  diagnostics:
            (NSDictionary<NSString *, id> **)diagnostics
                                        error:(NSError **)error {
    if (diagnostics != NULL) {
        *diagnostics = @{};
    }
    BOOL requestMatches = request.bundleIdentifier.length > 0 &&
        [request.bundleIdentifier isEqualToString:
            self.geometryBundleIdentifier];
    BOOL stagingContractSatisfied = self.overlayWindow != nil &&
        self.shellView != nil && self.contentCardView != nil &&
        self.bottomIndicatorView != nil && self.hostView != nil &&
        !self.hostRevealed && !self.compact && !self.edgeHidden &&
        !self.clientSurfaceFrozen && requestMatches;
    if (!stagingContractSatisfied) {
        if (diagnostics != NULL) {
            *diagnostics = @{
                @"reconciled": @NO,
                @"reason": @"staged-shell-contract-unavailable",
                @"requestMatches": @(requestMatches),
                @"hostRevealed": @(self.hostRevealed),
                @"compact": @(self.compact),
                @"edgeHidden": @(self.edgeHidden),
                @"clientSurfaceFrozen": @(self.clientSurfaceFrozen),
                @"clientSurfaceRotationApplied": @NO
            };
        }
        if (error != NULL) {
            *error = MFShellError(
                15,
                @"The hidden Lightweight shell is unavailable for geometry reconciliation.");
        }
        return NO;
    }

    CGRect sceneBounds = self.overlayWindow.bounds;
    CGSize nativeHostSize = self.hostView.bounds.size;
    MFSmallWindowOrientationAspect targetAspect =
        (MFSmallWindowOrientationAspect)[
            self.targetOrientationPolicy[@"aspectValue"] integerValue];
    BOOL targetConstrained =
        [self.targetOrientationPolicy[@"constrained"] boolValue] &&
        targetAspect != MFSmallWindowOrientationAspectUnresolved;
    CGSize targetContentSize = self.targetContentSize.width > 0.0 &&
        self.targetContentSize.height > 0.0 ? self.targetContentSize :
        nativeHostSize;
    UIScreen *presentationScreen = self.overlayWindow.screen ?:
        UIScreen.mainScreen;
    MFSmallWindowPresentationGeometry presentationGeometry =
        [self currentPresentationGeometryForDisplayBounds:
            presentationScreen.coordinateSpace.bounds
                                         nativeContentSize:targetContentSize];
    if (!presentationGeometry.valid) {
        if (error != NULL) {
            *error = MFShellError(
                16, @"The unified presentation geometry is invalid.");
        }
        return NO;
    }
    self.presentationGeometry = presentationGeometry;
    BOOL nativeHostAspectMatches = !targetConstrained ||
        MFSmallWindowOrientationAspectMatchesSize(
            targetAspect,
            (MFSmallWindowOrientationSize){
                nativeHostSize.width, nativeHostSize.height});
    if (self.landscapeWorkspaceActive) {
        MFSmallWindowLandscapeWorkspaceGeometry geometry =
            MFSmallWindowCalculateLandscapeWorkspaceGeometry(
                (MFSmallWindowGeometryRect){
                    self.landscapeDisplayBounds.origin.x,
                    self.landscapeDisplayBounds.origin.y,
                    self.landscapeDisplayBounds.size.width,
                    self.landscapeDisplayBounds.size.height
                },
                (MFSmallWindowGeometrySize){
                    targetContentSize.width,
                    targetContentSize.height
                });
        if (!geometry.valid) {
            if (error != NULL) {
                *error = MFShellError(
                    16, @"The Landscape Workspace geometry is invalid.");
            }
            return NO;
        }
        // Keep reconciliation on the same scale-aware default rail placement
        // as initial attach and display reflow. Retained user positions are
        // still restored by reloadGlobalLightweightGeometry below.
        geometry.shellSlotFrame = presentationGeometry.availableSlotFrame;
        geometry.contentVisualFrame = presentationGeometry.contentVisualFrame;
        geometry.shellVisualFrame = presentationGeometry.shellVisualFrame;
        CGSize beforeContentSize = self.contentCardView.bounds.size;
        CGSize beforeShellSize = self.shellView.bounds.size;
        CGSize contentSize = CGSizeMake(
            geometry.contentSize.width, geometry.contentSize.height);
        CGSize shellSize = CGSizeMake(
            geometry.shellSize.width, geometry.shellSize.height);
        self.shellView.transform = CGAffineTransformIdentity;
        self.shellView.bounds = CGRectMake(
            0.0, 0.0, shellSize.width, shellSize.height);
        self.contentCardView.frame = CGRectMake(
            0.0, 0.0, contentSize.width, contentSize.height);
        CGFloat hostScale = MIN(
            contentSize.width / nativeHostSize.width,
            contentSize.height / nativeHostSize.height);
        self.hostView.center = CGPointMake(
            CGRectGetMidX(self.contentCardView.bounds),
            CGRectGetMidY(self.contentCardView.bounds));
        self.hostView.transform = CGAffineTransformMakeScale(
            hostScale, hostScale);
        self.bottomIndicatorView.frame = MFShellIndicatorFrame(
            contentSize,self.landscapeWorkspaceActive);
        UIScreen *screen = presentationScreen;
        MFSmallWindowGeometryRect visual = geometry.shellVisualFrame;
        CGPoint physicalCenter = CGPointMake(
            visual.x + visual.width * 0.5,
            visual.y + visual.height * 0.5);
        self.shellView.center = [self.overlayWindow.rootViewController.view
            convertPoint:physicalCenter
            fromCoordinateSpace:screen.coordinateSpace];
        self.normalCenter = self.shellView.center;
        [self reloadGlobalLightweightGeometry];
        self.shellView.center = self.normalCenter;
        self.shellView.transform = [self shellTransformForScale:self.currentScale];
        self.landscapeWorkspaceGeometry = geometry;
        self.quickSessionDockView.layoutAxis =
            MFQuickSessionDockLayoutAxisVertical;
        [self updateQuickSessionDockVisibilityAndLayout];
        [self updateInteractionRegions];
        [self applyWindowLevelForCurrentPresentationRole];
        self.lastInteraction = @"landscape-workspace-host-reconciled";
        if (diagnostics != NULL) {
            *diagnostics = @{
                @"reconciled": @YES,
                @"changed": @(!CGSizeEqualToSize(
                    beforeContentSize, contentSize) ||
                    !CGSizeEqualToSize(beforeShellSize, shellSize)),
                @"nativeHostSize": NSStringFromCGSize(nativeHostSize),
                @"beforeContentSize": NSStringFromCGSize(beforeContentSize),
                @"afterContentSize": NSStringFromCGSize(contentSize),
                @"beforeShellSize": NSStringFromCGSize(beforeShellSize),
                @"afterShellSize": NSStringFromCGSize(shellSize),
                @"shellCenter": NSStringFromCGPoint(self.shellView.center),
                @"presentationScale": @(self.currentScale),
                @"clientSurfaceRotationApplied": @NO,
                @"nativeHostAspectMatches": @(nativeHostAspectMatches),
                @"displayCoordinateMapping":
                    self.displayCoordinateMappingDetails ?: @{},
                @"displayOrientation": @(
                    self.landscapeWorkspaceOrientation),
                @"source": @"landscape-workspace-system-host-bounds"
            };
        }
        [self layoutNativeStartupView];
        return YES;
    }
    MFSmallWindowLightweightGeometry geometry =
        self.portraitLandscapeCardActive ?
        MFSmallWindowCalculatePortraitLandscapeCardGeometry(
            (MFSmallWindowGeometryRect){
                sceneBounds.origin.x,
                sceneBounds.origin.y,
                sceneBounds.size.width,
                sceneBounds.size.height
            },
            (MFSmallWindowGeometryInsets){
                self.overlayWindow.safeAreaInsets.top,
                self.overlayWindow.safeAreaInsets.left,
                self.overlayWindow.safeAreaInsets.bottom,
                self.overlayWindow.safeAreaInsets.right
            }) : MFSmallWindowCalculateLightweightGeometry(
            (MFSmallWindowGeometryRect){
                sceneBounds.origin.x,
                sceneBounds.origin.y,
                sceneBounds.size.width,
                sceneBounds.size.height
            },
            (MFSmallWindowGeometryInsets){
                self.overlayWindow.safeAreaInsets.top,
                self.overlayWindow.safeAreaInsets.left,
                self.overlayWindow.safeAreaInsets.bottom,
                self.overlayWindow.safeAreaInsets.right
            },
            (MFSmallWindowGeometrySize){
                targetContentSize.width,
                targetContentSize.height
            },
            MFSmallWindowGlobalGeometryPreferenceCGFloat(
                @"Scale", self.geometryBundleIdentifier, 1.0),
            MFSmallWindowGlobalGeometryPreferenceCGFloat(
                @"CenterXRatio", self.geometryBundleIdentifier, 0.50),
            MFSmallWindowGlobalGeometryPreferenceCGFloat(
                @"CenterYRatio", self.geometryBundleIdentifier, 0.50));
    if (!geometry.valid || nativeHostSize.width <= 0.0 ||
        nativeHostSize.height <= 0.0) {
        if (error != NULL) {
            *error = MFShellError(
                16,
                @"The staged native host geometry is invalid.");
        }
        return NO;
    }

    CGSize beforeContentSize = self.contentCardView.bounds.size;
    CGSize beforeShellSize = self.shellView.bounds.size;
    CGPoint beforeCenter = self.shellView.center;
    CGSize expectedContentSize = CGSizeMake(
        geometry.contentSize.width, geometry.contentSize.height);
    CGSize expectedShellSize = CGSizeMake(
        geometry.shellSize.width, geometry.shellSize.height);
    BOOL changed = !CGSizeEqualToSize(
            beforeContentSize, expectedContentSize) ||
        !CGSizeEqualToSize(beforeShellSize, expectedShellSize) ||
        fabs(beforeCenter.x - geometry.shellCenterX) > 0.5 ||
        fabs(beforeCenter.y - geometry.shellCenterY) > 0.5;
    CGFloat hostPresentationScale = MIN(
        expectedContentSize.width / nativeHostSize.width,
        expectedContentSize.height / nativeHostSize.height);
    // Never rotate a system presentation view. A mismatched native host must
    // be replaced by a same-Scene presenter after the client submits its new
    // orientation/layer generation; scaling is safe only after that contract.
    self.hostView.center = CGPointMake(
        CGRectGetMidX(self.contentCardView.bounds),
        CGRectGetMidY(self.contentCardView.bounds));
    self.hostView.transform = CGAffineTransformMakeScale(
        hostPresentationScale, hostPresentationScale);
    if (changed) {
        self.shellView.transform = CGAffineTransformIdentity;
        self.shellView.bounds = CGRectMake(
            0.0, 0.0, expectedShellSize.width, expectedShellSize.height);
        self.contentCardView.frame = CGRectMake(
            0.0, 0.0, expectedContentSize.width,
            expectedContentSize.height);
        self.hostView.center = CGPointMake(
            CGRectGetMidX(self.contentCardView.bounds),
            CGRectGetMidY(self.contentCardView.bounds));
        self.bottomIndicatorView.frame = MFShellIndicatorFrame(
            expectedContentSize,self.landscapeWorkspaceActive);
        self.currentScale = geometry.scale;
        self.normalCenter = CGPointMake(
            geometry.shellCenterX, geometry.shellCenterY);
        self.shellView.center = self.normalCenter;
        self.shellView.transform = [self shellTransformForScale:
            self.currentScale];
        [self reconcileQuickSessionDockJointEnvelopeAnimated:NO];
        [self updateInteractionRegions];
        [self applyWindowLevelForCurrentPresentationRole];
        [self persistGeometry];
        self.lastInteraction = @"staged-host-geometry-reconciled";
    }
    if (diagnostics != NULL) {
        *diagnostics = @{
            @"reconciled": @YES,
            @"changed": @(changed),
            @"nativeHostSize": NSStringFromCGSize(nativeHostSize),
            @"beforeContentSize": NSStringFromCGSize(beforeContentSize),
            @"afterContentSize": NSStringFromCGSize(expectedContentSize),
            @"beforeShellSize": NSStringFromCGSize(beforeShellSize),
            @"afterShellSize": NSStringFromCGSize(expectedShellSize),
            @"shellCenter": NSStringFromCGPoint(self.shellView.center),
            @"presentationScale": @(self.currentScale),
            @"clientSurfaceRotationApplied": @NO,
            @"nativeHostAspectMatches": @(nativeHostAspectMatches),
            @"portraitLandscapeCard": @(
                self.portraitLandscapeCardActive),
            @"source": @"system-presenter-host-bounds"
        };
    }
    [self layoutNativeStartupView];
        return YES;
}

// The Full -> floating preview still drives the visible pose: no other
// transition has begun on the driver since it started (landed counts).
- (BOOL)interactiveShrinkPreviewOwnsVisualTransition {
    return self.interactiveShrinkPreviewOwner != nil &&
        self.interactiveShrinkPreviewOwner == self.interactiveShrink &&
        self.visualTransition != nil &&
        self.visualTransition.generation == self.interactiveShrinkPreviewGeneration;
}

// Shell pose that draws the content card centered at `center` (fixed space)
// with visible `width`, using the current shell/card geometry.
- (MFSmallWindowTransitionPose)shellPoseForCardCenter:(CGPoint)center width:(CGFloat)width
                                             rotation:(double)rotation
                                        visibleRadius:(CGFloat)visibleRadius
                                             template:(MFSmallWindowTransitionPose)target {
    MFSmallWindowTransitionPose pose = target;
    pose.scale = width / MAX(1.0, self.contentCardView.bounds.size.width);
    pose.rotation = rotation;
    CGFloat dx=CGRectGetMidX(self.shellView.bounds)-CGRectGetMidX(self.contentCardView.frame);
    CGFloat dy=CGRectGetMidY(self.shellView.bounds)-CGRectGetMidY(self.contentCardView.frame);
    pose.centerX=center.x+pose.scale*(cos(rotation)*dx-sin(rotation)*dy);
    pose.centerY=center.y+pose.scale*(sin(rotation)*dx+cos(rotation)*dy);
    pose.cornerRadius = visibleRadius > 0 ? visibleRadius / MAX(0.01, pose.scale) :
        MF_SMALL_WINDOW_CONTENT_CORNER_RADIUS;
    pose.alpha=1;
    return pose;
}

- (MFSmallWindowTransitionPose)interactiveShrinkSourcePoseForTarget:(MFSmallWindowTransitionPose)target {
    MFSmallWindowInteractiveShrink *interaction = self.interactiveShrink;
    // A held card follows the finger on the shared grab model; otherwise the
    // pose is the one captured from the system card.
    CFTimeInterval now = CACurrentMediaTime();
    BOOL held = interaction.grabActive;
    CGPoint center = held ? [interaction grabCenterAtTime:now] : interaction.sourceCenter;
    CGFloat width = held ? [interaction grabWidthAtTime:now] : interaction.sourceWidth;
    double rotation = held ? [interaction grabRotationAtTime:now] : interaction.sourceRotation;
    // Continue the system card's visible corner; the spring morphs it home.
    CGFloat visibleRadius = interaction.sourceCornerRadius > 0 && interaction.sourceWidth > 0 ?
        interaction.sourceCornerRadius * width / interaction.sourceWidth : 0;
    return [self shellPoseForCardCenter:center width:width rotation:rotation
                          visibleRadius:visibleRadius template:target];
}

// The content card where the driver drew it, in the current shell geometry.
// A pose applied in the open transaction is not on the presentation tree yet
// (SpringBoard may not commit for 100 ms), so the driver's own pose is the
// truth, except while the render server plays its settle.
- (MFSmallWindowTransitionCard)drawnShrinkCard {
    MFSmallWindowInteractiveShrink *interaction = self.interactiveShrink;
    CFTimeInterval now = CACurrentMediaTime();
    // A held or gliding card is drawn by the interaction's own plan.
    if (interaction.grabActive && [interaction trajectoryCoversTime:now]) {
        CGPoint center = CGPointZero;CGFloat width = 0;double rotation = 0;
        if ([interaction drawnCardAtTime:now center:&center width:&width rotation:&rotation velocity:NULL]) {
            CGFloat radius = interaction.sourceCornerRadius > 0 && interaction.sourceWidth > 0 ?
                interaction.sourceCornerRadius * width / interaction.sourceWidth : 0;
            return (MFSmallWindowTransitionCard){center.x, center.y, width, rotation, radius};
        }
    }
    MFSmallWindowVisualTransition *driver = self.visualTransition;
    MFSmallWindowTransitionPose pose = driver.currentPose;
    if (driver == nil || driver.trajectoryPlaying || !MFSmallWindowTransitionPoseIsValid(pose)) {
        pose = [self currentVisiblePose];
    }
    CGRect card = self.contentCardView.frame;
    return MFSmallWindowTransitionCardForPose(pose,
        CGRectGetMidX(card) - CGRectGetMidX(self.shellView.bounds),
        CGRectGetMidY(card) - CGRectGetMidY(self.shellView.bounds),
        self.contentCardView.bounds.size.width);
}

// A reflow stops the driver to write resting geometry, then resumes a
// Full -> floating preview it found on the driver. The drawn card is read
// before the reflow, in the geometry it was drawn with.
- (BOOL)captureShrinkPreviewForReflowCard:(MFSmallWindowTransitionCard *)cardOut
                                 velocity:(CGPoint *)velocityOut
                               generation:(NSUInteger *)generationOut {
    *cardOut = (MFSmallWindowTransitionCard){0};*velocityOut = CGPointZero;
    *generationOut = self.visualTransition.generation;
    if (![self interactiveShrinkPreviewOwnsVisualTransition]) return NO;
    *cardOut = [self drawnShrinkCard];
    MFSmallWindowInteractiveShrink *interaction = self.interactiveShrink;
    if (!(interaction.grabActive && [interaction drawnCardAtTime:CACurrentMediaTime() center:NULL width:NULL velocity:velocityOut])) {
        *velocityOut = self.visualTransition.currentCenterVelocity;
    }
    return YES;
}

- (void)resumeShrinkPreviewAfterReflowOwned:(BOOL)owned
                                 generation:(NSUInteger)generation
                                       card:(MFSmallWindowTransitionCard)card
                                   velocity:(CGPoint)velocity
                         preserveLiveSource:(BOOL)preserveLiveSource {
    // The reflow's own stop keeps the preview; any other motion begun in the
    // meantime (white bar, role change, fullscreen) has taken the driver.
    BOOL stopped = self.visualTransition.generation == generation + 1;
    if (owned && stopped && self.interactiveShrinkPreviewOwner == self.interactiveShrink) {
        [self beginInteractiveShrinkPreviewFromDrawnCard:card velocity:velocity afterReflow:YES];
    } else if (preserveLiveSource && self.interactiveShrink.sourceCaptured && !self.interactiveShrink.underlayReady) {
        [self beginInteractiveShrinkPreview];
    } else if (self.visualTransition.active) {
        [self.visualTransition updateProgress:self.visualTransition.progress];
    }
}

// Path-fraction velocity toward `target` for a drawn center velocity.
static double MFShellPathVelocity(CGPoint velocity, MFSmallWindowTransitionPose from,
                                  MFSmallWindowTransitionPose target) {
    double dx = target.centerX - from.centerX, dy = target.centerY - from.centerY;
    double distanceSquared = dx * dx + dy * dy;
    if (!isfinite(velocity.x) || !isfinite(velocity.y) || distanceSquared < 1) return 0;
    // The driver never runs a path backwards, so motion away starts from rest.
    return fmax((velocity.x * dx + velocity.y * dy) / distanceSquared, 0);
}

// The held card's own velocity along its path to `target`, in path fractions
// per second, so the release spring leaves at the finger's speed. The driver
// never runs a path backwards, so a throw away from Mini starts from rest.
- (double)interactiveShrinkReleaseVelocityTowardPose:(MFSmallWindowTransitionPose)target {
    return MFShellPathVelocity([self.interactiveShrink grabVelocityAtTime:CACurrentMediaTime()],
                               self.visualTransition.currentPose, target);
}

// The live card plays the interaction's record (the plan the replica was
// playing, or a new one), pinned to the clock. The model rests at the plan's
// end, where the keyframes leave it if nothing re-plans within the plan.
- (BOOL)playHeldShrinkTrajectory:(NSArray<NSValue *> *)samples anchoredAt:(CFTimeInterval)anchor
                         target:(MFSmallWindowTransitionPose)target {
    MFSmallWindowInteractiveShrink *interaction = self.interactiveShrink;
    if (samples.count < 2 || self.visualTransition == nil) return NO;
    NSMutableArray<NSValue *> *poses = [NSMutableArray arrayWithCapacity:samples.count];
    MFSmallWindowTransitionPose last = (MFSmallWindowTransitionPose){0};
    for (NSValue *value in samples) {
        MFInteractiveShrinkCardSample sample;[value getValue:&sample];
        CGFloat radius = interaction.sourceCornerRadius > 0 && interaction.sourceWidth > 0 ?
            interaction.sourceCornerRadius * sample.width / interaction.sourceWidth : 0;
        last = [self shellPoseForCardCenter:sample.center width:sample.width rotation:sample.rotation
                              visibleRadius:radius template:target];
        if (!MFSmallWindowTransitionPoseIsValid(last)) return NO;
        [poses addObject:[NSValue valueWithBytes:&last objCType:@encode(MFSmallWindowTransitionPose)]];
    }
    [self.visualTransition updateTrackingSourcePose:last];
    [self playVisualTrajectory:poses duration:MFInteractiveShrinkPlanDuration startingAt:anchor];
    return YES;
}

// One line per live update, to lay a screen recording over the model.
- (void)logShrinkTraceStage:(NSString *)stage {
    MFSmallWindowInteractiveShrink *interaction = self.interactiveShrink;
    CFTimeInterval now = CACurrentMediaTime();
    CGPoint center = CGPointZero, velocity = CGPointZero;CGFloat width = 0;
    [interaction drawnCardAtTime:now center:&center width:&width velocity:&velocity];
    MFVerboseLog(@"[MeiFlow] shrink-trace stage=%@ t=%.3f released=%d drawn=(%.1f,%.1f,%.1f) v=(%.0f,%.0f)",
          stage, now, interaction.grabReleased, center.x, center.y, width, velocity.x, velocity.y);
}

- (BOOL)stagePreparedHostView:(UIView *)view forRequest:(MFSmallWindowRequest *)request error:(NSError **)error {
    if (!NSThread.isMainThread || !self.interactiveShrink.sourceCaptured || self.overlayWindow != nil) return NO;
    MFOpenTimelineMark(@"host-stage");
    self.preparedHandoffRequestIdentifier = request.requestIdentifier;
    BOOL attached = [self attachHostView:view forRequest:request error:error];
    MFOpenTimelineMark(@"host-attached");
    if (!attached) {
        [self detachHostViewForRequest:request];
        self.preparedHandoffRequestIdentifier = nil;
        return NO;
    }
    MFSmallWindowTransitionPose target = [self visualPoseForCenter:self.normalCenter
        transform:[self shellTransformForScale:self.currentScale] alpha:1];
    MFSmallWindowTransitionPose pose = [self interactiveShrinkSourcePoseForTarget:target];
    if (!MFSmallWindowTransitionPoseIsValid(pose) || view.window != self.overlayWindow) {
        [self detachHostViewForRequest:request];
        return NO;
    }
    pose.alpha = 0;
    [self applyVisualPose:pose];
    self.preparedHandoffRequestIdentifier = request.requestIdentifier;
    // Geometry and attachment are staged while the native source still owns
    // its layer. No launch image, visible empty card or input is authorized.
    MFLogPresentationContinuity(@"inactive-receiver-mounted", MFPresentationContinuityEvidence(self));
    return YES;
}

- (BOOL)beginInteractiveShrinkPreviewForSession:(id<MFHostedSceneSession>)session {
    self.interactiveShrinkReadinessSession = session;
    return [self beginInteractiveShrinkPreview];
}

- (BOOL)beginInteractiveShrinkPreview {
    return [self beginInteractiveShrinkPreviewFromDrawnCard:(MFSmallWindowTransitionCard){0}
                                                   velocity:CGPointZero afterReflow:NO];
}

// After a reflow that stopped this preview's driver, `drawnCard` is where the
// card was drawn before the reflow changed the shell geometry, and the preview
// is always rebuilt from it. Otherwise a re-entry reads the card now.
- (BOOL)beginInteractiveShrinkPreviewFromDrawnCard:(MFSmallWindowTransitionCard)drawnCard
                                          velocity:(CGPoint)drawnVelocity
                                       afterReflow:(BOOL)reflowed {
    MFSmallWindowInteractiveShrink *interaction = self.interactiveShrink;
    if (!interaction.sourceCaptured || self.hostView == nil || self.edgeHidden || self.clientSurfaceFrozen) return NO;
    if (fabs(interaction.sourceRotation) > 0.1) self.lastLandscapeSourceRotation = interaction.sourceRotation;
    id<MFHostedSceneSession> session = self.interactiveShrinkReadinessSession;
    if (session == nil || session.hostView != self.hostView || self.hostView.window != self.overlayWindow ||
        ![MFWorkspaceVisualHandoffSnapshot(session)[@"sourceDrawable"] boolValue]) return NO;
    CGFloat scale = self.compact ? self.presentationGeometry.miniRoleScale : self.currentScale;
    CGPoint targetCenter = self.compact ? self.compactCenter : self.normalCenter;
    MFSmallWindowTransitionPose target = [self visualPoseForCenter:targetCenter
        transform:[self shellTransformForScale:scale] alpha:1];
    // Layout passes re-enter while the native source/underlay is joining. An
    // unchanged preview keeps its driver, in flight or landed.
    BOOL reentry = self.interactiveShrinkPreviewOwner == interaction;
    reflowed = reflowed && reentry;
    // Once any other motion (white bar, role change, fullscreen) has taken the
    // driver, this Full -> floating preview is over and never restarts.
    if (reentry && !reflowed && ![self interactiveShrinkPreviewOwnsVisualTransition]) return NO;
    if (reentry && !reflowed && self.visualTransition.generation == self.interactiveShrinkPreviewGeneration &&
        CGSizeEqualToSize(self.interactiveShrinkPreviewContentSize,self.contentCardView.bounds.size) &&
        CGSizeEqualToSize(self.interactiveShrinkPreviewShellSize,self.shellView.bounds.size) &&
        MFSmallWindowTransitionPoseMatches(target,self.interactiveShrinkPreviewTarget)) return YES;
    if (reentry && !MFSmallWindowTransitionCardIsValid(drawnCard)) {
        drawnCard = [self drawnShrinkCard];
        if (!(interaction.grabActive && [interaction drawnCardAtTime:CACurrentMediaTime() center:NULL width:NULL velocity:&drawnVelocity])) {
            drawnVelocity = self.visualTransition.currentCenterVelocity;
        }
    }
    BOOL drawn = reentry && MFSmallWindowTransitionCardIsValid(drawnCard);
    // A released card already settling keeps its own speed; a held one stays
    // on the finger.
    BOOL resumedSettle = drawn && (interaction.ended || interaction.cancelled);
    [self interruptVisualTransition];
    // Where the takeover's replica is drawn right now: the interaction's own
    // record, which glides through main-thread stalls.
    MFSmallWindowTransitionPose source = [self interactiveShrinkSourcePoseForTarget:target];
    // A changed layout never sends a card that is already on screen back to
    // its captured source: it continues from where it is drawn, at its speed,
    // even when the reflow changed the card's own bounds.
    BOOL rebased = drawn && !interaction.grabActive;
    if (rebased) {
        source = [self shellPoseForCardCenter:CGPointMake(drawnCard.centerX, drawnCard.centerY) width:drawnCard.width
                                     rotation:drawnCard.rotation visibleRadius:drawnCard.visibleRadius template:target];
    }
    self.shellView.hidden=NO; self.hostView.hidden=NO;
    self.hostRevealed=YES; self.clientLayerRevealAuthorized=YES;
    [self ensureVisualTransition];
    [self.visualTransition beginFromPose:source toPose:target];
    // The path's end is now known exactly: the Mini card of this very shell.
    if (interaction.grabActive) {
        CGRect card = self.contentCardView.frame;
        MFSmallWindowTransitionCard mini = MFSmallWindowTransitionCardForPose(target,
            CGRectGetMidX(card) - CGRectGetMidX(self.shellView.bounds),
            CGRectGetMidY(card) - CGRectGetMidY(self.shellView.bounds),
            self.contentCardView.bounds.size.width);
        CGRect fixedBounds = self.overlayWindow.screen.fixedCoordinateSpace.bounds;
        if (MFSmallWindowTransitionCardIsValid(mini)) {
            [interaction setPathTargetCenter:CGPointMake(mini.centerX, mini.centerY) width:mini.width
                                    rotation:mini.rotation axisLength:CGRectGetHeight(fixedBounds)];
        }
    }
    // The takeover's replica of this card leaves in the same transaction in
    // which the live card first draws, and the live card continues the plan
    // the replica was playing (the update handler below re-plans from the
    // drawn pose): there is one card, in one motion, throughout.
    [interaction performLiveHandover];
    NSUInteger visualGeneration=self.visualTransition.generation;
    self.interactiveShrinkPreviewOwner=interaction;
    self.interactiveShrinkPreviewGeneration=visualGeneration;
    self.interactiveShrinkPreviewSource=source;self.interactiveShrinkPreviewTarget=target;
    self.interactiveShrinkPreviewContentSize=self.contentCardView.bounds.size;
    self.interactiveShrinkPreviewShellSize=self.shellView.bounds.size;
    __weak typeof(self) weakSelf=self;
    __weak MFSmallWindowInteractiveShrink *weakInteraction=interaction;
    interaction.updateHandler=^{
        __strong typeof(weakSelf) self=weakSelf;
        MFSmallWindowInteractiveShrink *current=weakInteraction;
        if (self == nil || self.interactiveShrink != current || self.visualTransition.generation!=visualGeneration) {
            current.updateHandler=nil;
            return;
        }
        // Until Home is the underlay, the card leaves its source only when the
        // takeover hid SpringBoard's cancelled card behind it.
        if(!current.underlayReady && !current.systemCardHidden)return;
        if (current.ended || current.cancelled) {
            current.updateHandler=nil;
            dispatch_block_t completion=^{
                [self updateInteractionRegions];
                // The diagonal intent already owns this handoff. System
                // cancellation of its old Home recognizer cannot invent a
                // second Mini-to-Lightweight business request.
            };
            if (UIAccessibilityIsReduceMotionEnabled()) {
                [self.visualTransition settleToProgress:1 duration:0 completion:completion];
            } else if (resumedSettle) {
                [self.visualTransition springToProgress:1
                    initialVelocity:MFShellPathVelocity(drawnVelocity, source, target)
                    completion:completion];
            } else if (current.grabActive) {
                // Leave from where the card is drawn, at the flick's own speed.
                [self.visualTransition updateTrackingSourcePose:[self interactiveShrinkSourcePoseForTarget:target]];
                [self.visualTransition springToProgress:1
                    initialVelocity:[self interactiveShrinkReleaseVelocityTowardPose:target]
                    completion:completion];
                [self logShrinkTraceStage:@"live-release"];
            } else if (rebased) {
                [self.visualTransition springToProgress:1
                    initialVelocity:MFShellPathVelocity(drawnVelocity, source, target)
                    completion:completion];
            } else {
                [self.visualTransition springToProgress:1
                    initialVelocity:current.releaseVelocity / MAX(0.01,1-current.sourceProgress)
                    completion:completion];
            }
        } else if (current.grabActive) {
            // A touch arrived: re-plan from what is drawn toward the finger.
            CFTimeInterval now = CACurrentMediaTime();
            if (![self playHeldShrinkTrajectory:[current planTrajectoryAtTime:now] anchoredAt:now target:target]) {
                [self.visualTransition updateTrackingSourcePose:[self interactiveShrinkSourcePoseForTarget:target]];
            }
            [self logShrinkTraceStage:@"live-plan"];
        } else {
            [self.visualTransition updateProgress:(current.progress-current.sourceProgress) / MAX(0.01,1-current.sourceProgress)];
        }
    };
    // Starting from the captured live source avoids jumping directly to an
    // endpoint if the native claim completed after the finger was released.
    interaction.updateHandler();
    [self emitInteractionEvent:@"interactive-shrink-live-preview" details:@{
        @"progress": @(interaction.progress),
        @"releaseVelocity": @(interaction.releaseVelocity),
        @"released": @(interaction.ended),
        @"held": @(interaction.grabActive),
        @"rebasedFromDrawnPose": @(rebased),
        @"afterReflow": @(reflowed),
        @"resumedSettle": @(resumedSettle),
        @"systemCardHidden": @(interaction.systemCardHidden),
        @"trackingOnly": @YES
    }];
    return YES;
}

- (BOOL)hasNativeStartupView {
    return self.nativeStartupContentView != nil;
}

- (void)layoutNativeStartupView {
    UIView *startup = self.nativeStartupContentView;
    if (startup == nil || startup == self.hostView) return;
    CGFloat scale = MIN(self.contentCardView.bounds.size.width / startup.bounds.size.width,
                        self.contentCardView.bounds.size.height / startup.bounds.size.height);
    startup.transform = CGAffineTransformMakeScale(scale, scale);
    startup.center = CGPointMake(CGRectGetMidX(self.contentCardView.bounds), CGRectGetMidY(self.contentCardView.bounds));
}

- (BOOL)stageNativeStartupView:(UIView *)view
                   forRequest:(MFSmallWindowRequest *)request
                        error:(NSError **)error {
    if (![self attachHostView:view forRequest:request error:error]) return NO;
    self.nativeStartupContentView = view;
    self.nativeStartupRequestIdentifier = request.requestIdentifier;
    // Visual-only staging: hostRevealed/clientLayerRevealAuthorized remain NO.
    // All input publication and Dock visibility retain their readiness gates.
    self.shellView.center = self.nativeStartupStartsMinimized ?
        [self miniEntryCenterForLeft:self.nativeStartupMiniOnLeft] : self.normalCenter;
    CGFloat startupScale = self.nativeStartupStartsMinimized ?
        self.presentationGeometry.miniRoleScale : self.currentScale;
    self.shellView.transform = [self shellTransformForScale:startupScale];
    self.shellView.alpha = 1.0;
    self.shellView.hidden = NO;
    [self updateInputOwnership];
    [self applySystemSwitcherVisualOcclusion];
    [self emitInteractionEvent:@"native-startup-visible" details:@{
        @"bundleIdentifier": request.bundleIdentifier,
        @"viewClass": NSStringFromClass(view.class),
        @"shellFrame": NSStringFromCGRect(self.shellView.frame),
        @"inputAuthorized": @NO, @"localRasterization": @NO
    }];
    return YES;
}

- (BOOL)revealHostViewForRequest:(MFSmallWindowRequest *)request
                           error:(NSError **)error {
    (void)request;
    if (self.overlayWindow == nil || self.shellView == nil) {
        if (error != NULL) {
            *error = MFShellError(4, @"The staged Flyme shell is no longer attached.");
        }
        return NO;
    }
    if (self.defersInitialRevealUntilClientLayer &&
        !self.clientLayerRevealAuthorized) {
        self.lastInteraction = @"reveal-deferred-client-layer";
        [self emitInteractionEvent:@"shell-reveal-deferred"
                           details:@{
            @"reason": @"waiting-for-first-client-layer"
        }];
        return YES;
    }
    if (self.hostRevealed) {
        return YES;
    }
    self.hostRevealed = YES;
    CGFloat miniRoleScale = self.presentationGeometry.valid
        ? self.presentationGeometry.miniRoleScale
        : MFSmallWindowCompactScale;
    if (self.edgeHidden) {
        self.shellView.hidden = YES;
        self.shellView.alpha = 0.0;
        self.edgeHiddenControl.hidden = NO;
        self.edgeHiddenControl.alpha = 1.0;
        self.edgeHiddenControl.userInteractionEnabled = YES;
        [self updateEdgeHiddenControlFrame];
        [self updateInteractionRegions];
        self.lastInteraction = @"client-layer-revealed-edge-hidden";
        [self emitInteractionEvent:@"shell-revealed"
                           details:@{
            @"presentationMode": @"edge-hidden",
            @"shellFrame": NSStringFromCGRect(self.shellView.frame),
            @"presentationScale": @(miniRoleScale)
        }];
        return YES;
    }
    CGFloat targetScale = self.compact ? miniRoleScale : self.currentScale;
    if (self.compact) {
        self.compactCenter = [self compactCenterForLeft:self.compactOnLeft];
        self.shellView.center = self.compactCenter;
    } else {
        self.shellView.center = self.normalCenter;
    }
    self.shellView.hidden = NO;
    self.shellView.transform = [self shellTransformForScale:
        targetScale * (self.initialRevealPreservesGeometry ? 1.0 : 0.92)];
    [UIView animateWithDuration:MFShellAnimationDuration(MF_SMALL_WINDOW_MOTION_ROLE_DURATION)
                          delay:0.0
         usingSpringWithDamping:1.0
          initialSpringVelocity:0.0
                        options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                     animations:^{
        self.shellView.alpha = 1.0;
        self.shellView.transform = [self shellTransformForScale:targetScale];
        [self updateQuickSessionDockVisibilityAndLayout];
        [self updateCompactInputControlFrame];
    } completion:nil];
    [self updateInteractionRegions];
    self.lastInteraction = @"client-layer-revealed";
    if (self.initialRevealPreservesGeometry) {
        NSLog(@"[MeiFlow] small-window startup stage=native-revealed-v291 shell=%@ scale=%.3f geometryAnimated=0",
              NSStringFromCGRect(self.shellView.frame), targetScale);
    }
    [self emitInteractionEvent:@"shell-revealed"
                       details:@{
        @"shellFrame": NSStringFromCGRect(self.shellView.frame),
        @"presentationMode": self.compact ? @"mini" : @"lightweight",
        @"presentationScale": @(targetScale),
        @"initialRevealPreservesGeometry": @(
            self.initialRevealPreservesGeometry)
    }];
    return YES;
}

- (BOOL)revealClientLayerForRequest:(MFSmallWindowRequest *)request
                              error:(NSError **)error {
    self.clientLayerRevealAuthorized = YES;
    BOOL revealed = [self revealHostViewForRequest:request error:error];
    if (revealed && self.nativeStartupContentView != nil) {
        [self.nativeStartupContentView removeFromSuperview];
        self.nativeStartupContentView = nil;
        self.nativeStartupRequestIdentifier = nil;
        [self updateInputOwnership];
        [self updateQuickSessionDockVisibilityAndLayout];
        [self emitInteractionEvent:@"native-startup-handed-to-live" details:@{
            @"sameShell": @YES, @"inputAuthorized": @YES,
            @"hostClass": NSStringFromClass(self.hostView.class)
        }];
    }
    return revealed;
}

- (BOOL)replaceHostView:(UIView *)hostView
             forRequest:(MFSmallWindowRequest *)request
                  error:(NSError **)error {
    (void)request;
    if (hostView == nil || self.contentCardView == nil ||
        self.overlayWindow == nil) {
        if (error != NULL) {
            *error = MFShellError(
                10,
                @"The Flyme shell cannot replace an unavailable client surface."
            );
        }
        return NO;
    }
    CGSize nativeSize = hostView.bounds.size;
    if (nativeSize.width <= 0.0 || nativeSize.height <= 0.0) {
        if (error != NULL) {
            *error = MFShellError(
                11,
                @"The replacement client surface has invalid geometry."
            );
        }
        return NO;
    }

    CGFloat presentationScale = MIN(
        self.contentCardView.bounds.size.width / nativeSize.width,
        self.contentCardView.bounds.size.height / nativeSize.height
    );
    // Keep the visible native placeholder mounted until live reveal. The new
    // surface is inserted underneath; no transient remove/re-add is necessary.
    if (self.hostView != self.nativeStartupContentView) {
        [self.hostView removeFromSuperview];
    }
    hostView.autoresizingMask = UIViewAutoresizingNone;
    hostView.center = CGPointMake(
        CGRectGetMidX(self.contentCardView.bounds),
        CGRectGetMidY(self.contentCardView.bounds)
    );
    hostView.transform = CGAffineTransformMakeScale(presentationScale,
                                                    presentationScale);
    hostView.hidden = self.clientSurfaceFrozen;
    [self.contentCardView insertSubview:hostView atIndex:0];
    self.hostView = hostView;
    if(self.appliedContentLayout && !self.pendingContentLayout)self.pendingContentLayout=self.appliedContentLayout;
    [self updateInputOwnership];
    self.lastInteraction = @"client-surface-rebound";
    [self emitInteractionEvent:@"client-surface-rebound"
                       details:@{
        @"hostClass": NSStringFromClass(hostView.class),
        @"hostBounds": NSStringFromCGRect(hostView.bounds)
    }];
    return YES;
}

- (BOOL)captureClientSnapshotWithReason:(NSString *)reason
                                  error:(NSError **)error {
    if (self.contentCardView == nil || self.hostView == nil ||
        !self.hostRevealed) {
        if (error != NULL) {
            *error = MFShellError(
                12,
                @"No revealed client surface is available for a freeze frame."
            );
        }
        return NO;
    }
    [self.frozenSnapshotView removeFromSuperview];
    self.frozenSnapshotView = nil;
    UIView *snapshot = [self.contentCardView
        snapshotViewAfterScreenUpdates:NO];
    if (snapshot == nil) {
        if (error != NULL) {
            *error = MFShellError(
                13,
                @"UIKit did not return a snapshot for the client surface."
            );
        }
        return NO;
    }
    snapshot.frame = self.contentCardView.bounds;
    snapshot.autoresizingMask = UIViewAutoresizingFlexibleWidth |
        UIViewAutoresizingFlexibleHeight;
    snapshot.userInteractionEnabled = NO;
    snapshot.hidden = YES;
    [self.contentCardView addSubview:snapshot];
    self.frozenSnapshotView = snapshot;
    MFLiveSystemObjectTrack(snapshot, @"frozenSnapshotView");
    self.lastInteraction = @"client-snapshot-captured";
    [self emitInteractionEvent:@"client-snapshot-captured"
                       details:@{ @"reason": reason ?: @"unspecified" }];
    return YES;
}

- (BOOL)freezeClientSurfaceWithReason:(NSString *)reason
                                error:(NSError **)error {
    [self clearNotificationFailureMessage];
    if (self.clientSurfaceFrozen) {
        return YES;
    }
    if (![self captureClientSnapshotWithReason:reason error:error]) {
        return NO;
    }
    self.frozenSnapshotView.hidden = NO;
    self.hostView.hidden = YES;
    self.shellView.userInteractionEnabled = NO;
    self.clientSurfaceFrozen = YES;
    [self updateInteractionRegions];
    self.lastInteraction = @"client-surface-frozen";
    [self emitInteractionEvent:@"client-surface-frozen"
                       details:@{ @"reason": reason ?: @"unspecified" }];
    return YES;
}

- (BOOL)resumeClientSurfaceWithReason:(NSString *)reason
                                error:(NSError **)error {
    if (!self.clientSurfaceFrozen) {
        return YES;
    }
    if (self.hostView == nil || self.shellView == nil) {
        if (error != NULL) {
            *error = MFShellError(
                14,
                @"The client surface cannot resume after its shell was detached."
            );
        }
        return NO;
    }
    self.hostView.hidden = NO;
    self.shellView.userInteractionEnabled = YES;
    [self.frozenSnapshotView removeFromSuperview];
    self.frozenSnapshotView = nil;
    self.clientSurfaceFrozen = NO;
    if (self.displayWorkspaceReflowPending) {
        [self reconcileDisplayWorkspaceForReason:
            @"client-surface-resumed"];
    }
    [self updateInteractionRegions];
    self.lastInteraction = @"client-surface-resumed";
    [self emitInteractionEvent:@"client-surface-resumed"
                       details:@{ @"reason": reason ?: @"unspecified" }];
    return YES;
}

- (void)applyWindowLevelForCurrentPresentationRole {
    if (self.presentationMode != MFSmallWindowShellPresentationModeLightweight)
        [self clearNotificationFailureMessage];
    if (self.overlayWindow == nil) {
        return;
    }
    UIWindowLevel baseLevel =
        MFSmallWindowStablePresentationBaseWindowLevel();
    // Mounted remains above Interactive so its system-global input target and
    // edge capsule stay visually aligned with the mounted role. AppSwitcher
    // uses a separate reversible alpha/input gate because its transparent
    // regions can reveal windows even when their numeric level is lower.
    self.overlayWindow.windowLevel = baseLevel +
        (self.edgeHidden ? MFSmallWindowMountedShellLevelOffset + 0.01 :
            (self.compact ? MFSmallWindowMountedShellLevelOffset : 0.0));
}

- (BOOL)bringPresentationToFrontWithError:(NSError **)error {
    if (self.overlayWindow == nil || self.overlayWindow.hidden) {
        if (error != NULL) {
            *error = MFShellError(
                17,
                @"A detached or intentionally hidden presentation cannot become visual focus."
            );
        }
        return NO;
    }
    UIWindowScene *scene = self.overlayWindow.windowScene;
    if (scene == nil) {
        if (error != NULL) {
            *error = MFShellError(18, @"The presentation has no WindowScene.");
        }
        return NO;
    }
    NSUInteger siblingCount = 0;
    for (UIWindow *window in scene.windows) {
        if (![window.accessibilityIdentifier isEqualToString:
                MFSmallWindowShellWindowAccessibilityIdentifier]) {
            continue;
        }
        siblingCount += 1;
    }
    // Role-based non-key levels make Mounted input reachable while preserving
    // normal app focus and Launcher/AppPicker's higher temporary level.
    [self applyWindowLevelForCurrentPresentationRole];
    self.lastInteraction = @"presentation-role-z-order-reconciled";
    [self emitInteractionEvent:self.lastInteraction details:@{
        @"overlayToken": MFSmallWindowSurfaceObjectToken(self.overlayWindow),
        @"overlayLevel": @(self.overlayWindow.windowLevel),
        @"presentationRole": (self.compact || self.edgeHidden) ?
            @"mounted" : @"interactive",
        @"siblingShellWindowCount": @(siblingCount),
        @"madeKeyWindow": @NO
    }];
    return YES;
}

- (BOOL)minimizeHostViewForRequest:(MFSmallWindowRequest *)request
                             error:(NSError **)error {
    (void)request;
    BOOL restoresExistingMiniCenter =
        self.pendingMiniEntryRestoresExistingCenter;
    self.pendingMiniEntryRestoresExistingCenter = NO;
    if (self.shellView == nil) {
        if (error != NULL) {
            *error = MFShellError(5, @"No shell is available to minimize.");
        }
        return NO;
    }
    [self reloadGlobalMiniAnchor];
    BOOL minimizeLeft = self.pendingCompactSideValid
        ? self.pendingCompactOnLeft
        : (self.persistedCompactSideValid
            ? self.compactOnLeft
            : MFSmallWindowPhysicalPointForView(self.overlayWindow.rootViewController.view,self.shellView.center).x <
                CGRectGetMidX(self.overlayWindow.screen.coordinateSpace.bounds));
    self.pendingCompactSideValid = NO;
    self.persistedCompactSideValid = YES;
    self.presentationTransitionGeneration += 1;
    self.miniSystemInputFailClosed = NO;
    self.normalCenter = [self clampedCenter:self.normalCenter
                                      scale:self.currentScale];
    self.edgeHidden = NO;
    self.compact = YES;
    self.compactOnLeft = minimizeLeft;
    self.compactCenter = restoresExistingMiniCenter
        ? [self compactCenterForLeft:minimizeLeft]
        : [self miniEntryCenterForLeft:minimizeLeft];
    CGFloat miniRoleScale = self.presentationGeometry.valid
        ? self.presentationGeometry.miniRoleScale
        : MFSmallWindowCompactScale;
    [self applyWindowLevelForCurrentPresentationRole];
    self.shellView.hidden = NO;
    self.shellView.alpha = self.hostRevealed ? 1.0 : 0.0;
    if (self.hostRevealed) {
        CGFloat releaseVelocity = self.lastLightweightDirectedVelocity;
        [self animateLiveToCenter:self.compactCenter scale:miniRoleScale alpha:1.0
                         duration:MF_SMALL_WINDOW_MOTION_ROLE_DURATION initialVelocity:releaseVelocity completion:nil];
        self.lastLightweightDirectedVelocity = 0;
    } else {
        // Initial Mini is staged before the first live client layer. Keep the
        // shell invisible and place it at its final anchor without animating;
        // revealHostViewForRequest: will reveal this exact Mini geometry.
        self.shellView.center = self.compactCenter;
        self.shellView.transform = [self shellTransformForScale:
            miniRoleScale];
        [self updateCompactInputControlFrame];
    }
    // Publish only after the model layer has its legal fixed Mini anchor. The
    // provider reads the presentation layer while the visual spring settles.
    [self updateInteractionRegions];
    self.lastInteraction = minimizeLeft ? @"minimized-left" : @"minimized-right";
    // Lightweight until this call, the Mini from now on.
    [self persistLightweightGeometry];
    [self persistGeometry];
    return YES;
}

- (void)setNextMiniAnchorOnLeft:(BOOL)onLeft {
    self.pendingCompactOnLeft = onLeft;
    self.pendingCompactSideValid = YES;
}

- (void)setNextMiniEntryRestoresExistingCenter {
    self.pendingMiniEntryRestoresExistingCenter = YES;
}

- (void)clearPendingMiniAnchorOverride {
    self.pendingCompactSideValid = NO;
    self.pendingMiniEntryRestoresExistingCenter = NO;
}

- (BOOL)isMiniAnchoredLeft {
    return self.compactOnLeft;
}

- (BOOL)restoreMinimizedHostViewForRequest:(MFSmallWindowRequest *)request
                                     error:(NSError **)error {
    (void)request;
    if (self.shellView == nil || !self.edgeHidden) {
        if (error != NULL) {
            *error = MFShellError(9, @"No edge-hidden shell is available to restore to its mounted state.");
        }
        return NO;
    }
    [self interruptVisualTransition];
    self.presentationTransitionGeneration += 1;
    NSUInteger generation = self.presentationTransitionGeneration;
    self.miniSystemInputFailClosed = NO;
    self.edgeHidden = NO;
    self.compact = YES;
    // The Mini position may have moved while this window was at the edge.
    [self reloadGlobalMiniAnchor];
    self.compactCenter = [self compactCenterForLeft:self.compactOnLeft
                                 preferredPhysicalY:NAN];
    self.edgeRestorationGeneration=generation;
    CGFloat miniRoleScale = self.presentationGeometry.valid
        ? self.presentationGeometry.miniRoleScale
        : MFSmallWindowCompactScale;
    [self applyWindowLevelForCurrentPresentationRole];
    self.shellView.hidden = NO;
    self.shellView.alpha=1;
    self.edgeHiddenControl.userInteractionEnabled=NO;
    [self setPrimaryInteractionRegionsHidden:YES];
    [self updateInputOwnership];
    [UIView animateWithDuration:MFShellAnimationDuration(MF_SMALL_WINDOW_MOTION_FADE_DURATION) animations:^{ self.edgeHiddenCapsuleView.alpha=0; }];
    [self animateLiveToCenter:self.compactCenter scale:miniRoleScale alpha:1 duration:MF_SMALL_WINDOW_MOTION_ROLE_DURATION completion:^{
        if(self.presentationTransitionGeneration!=generation)return;
        self.edgeHiddenControl.hidden=YES;self.edgeHiddenControl.alpha=1;
        self.edgeHiddenCapsuleView.alpha=1;
        [self updateInteractionRegions];
    }];
    self.lastInteraction = self.compactOnLeft
        ? @"edge-restored-to-minimized-left"
        : @"edge-restored-to-minimized-right";
    return YES;
}

- (BOOL)restoreLightweightHostViewForRequest:(MFSmallWindowRequest *)request
                                       error:(NSError **)error {
    (void)request;
    if (self.shellView == nil) {
        if (error != NULL) {
            *error = MFShellError(6, @"No shell is available to restore.");
        }
        return NO;
    }
    MFSmallWindowTransitionPose visibleSource = [self interruptVisualTransition];
    self.edgeHiddenControl.hidden = YES;
    self.edgeHiddenControl.userInteractionEnabled = NO;
    BOOL restoringFromEdge=self.edgeHidden;
    self.edgeHidden = NO;
    self.compact = NO;
    [self updateForSceneSize:self.overlayWindow.bounds.size
                      reason:@"restore-lightweight-role"];
    [self reloadGlobalLightweightGeometry];
    self.presentationTransitionGeneration += 1;
    NSUInteger generation = self.presentationTransitionGeneration;
    self.edgeRestorationGeneration=restoringFromEdge?generation:0;
    [self applyWindowLevelForCurrentPresentationRole];
    self.shellView.hidden = NO;
    self.shellView.alpha = 1.0;
    CGPoint restoredCenter = self.landscapeWorkspaceActive ?
        self.normalCenter : [self clampedCenter:self.normalCenter
                                           scale:self.currentScale];
    // The synchronous API must return with the target input contract already
    // active. Switch ownership before starting the visual expansion: the Mini
    // input owner disappears and the shell is interactive now. The hosted
    // client itself takes touches only once the card has grown (the contract
    // carries this as clientInputSettling), so neither the restoring tap nor a
    // second one on a moving card reaches the App.
    self.clientInputSettleGeneration = generation;
    self.clientInputSettleBeganAt = CACurrentMediaTime();
    [self updateInteractionRegions];
    [self applyVisualPose:visibleSource];
    [self animateLiveToCenter:restoredCenter scale:self.currentScale alpha:1.0 duration:MF_SMALL_WINDOW_MOTION_ROLE_DURATION completion:^{
        [self finishClientInputSettleForGeneration:generation reason:@"role-animation-completed"];
    }];
    // An interrupted animation may never complete; the client is never left
    // non-interactive in a settled Lightweight card.
    __weak typeof(self) weakSettle = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
        (int64_t)((MF_SMALL_WINDOW_MOTION_ROLE_DURATION + 0.25) * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [weakSettle finishClientInputSettleForGeneration:generation reason:@"deadline"];
    });
    self.lastInteraction = @"restored";
    return YES;
}

- (BOOL)hideHostViewAtEdgeForRequest:(MFSmallWindowRequest *)request
                               error:(NSError **)error {
    (void)request;
    if (self.shellView == nil) {
        if (error != NULL) {
            *error = MFShellError(7, @"No shell is available to hide at the edge.");
        }
        return NO;
    }
    self.presentationTransitionGeneration += 1;
    NSUInteger generation = self.presentationTransitionGeneration;
    self.edgeRestoreIntentLatched = NO;
    CGRect bounds = self.overlayWindow.screen.coordinateSpace.bounds;
    BOOL pushedOutAsMini = self.compact;
    BOOL hideLeft = self.compact
        ? self.compactOnLeft
        : MFSmallWindowPhysicalPointForView(self.overlayWindow.rootViewController.view,
            self.shellView.center).x < CGRectGetMidX(bounds);
    CGFloat miniRoleScale = self.presentationGeometry.valid
        ? self.presentationGeometry.miniRoleScale
        : MFSmallWindowCompactScale;
    CGFloat hiddenScale = self.compact ? miniRoleScale :
        MIN(self.currentScale, 0.48);
    self.compactOnLeft = hideLeft;
    self.persistedCompactSideValid = YES;
    self.compactCenter = [self compactCenterForLeft:hideLeft];
    self.edgeHidden = YES;
    self.compact = NO;
    [self applyWindowLevelForCurrentPresentationRole];
    [self updateInteractionRegions];
    self.edgeHiddenControl.hidden = NO;
    self.edgeHiddenControl.userInteractionEnabled = YES;
    // Keep the hit target ready synchronously. Animating the UIControl itself
    // makes UIKit reject the immediate Edge input-contract hit test.
    self.edgeHiddenControl.alpha = 1.0;
    self.edgeHiddenCapsuleView.alpha = 0.0;
    [self updateEdgeHiddenControlFrame];
    CGPoint physical = MFSmallWindowPhysicalPointForView(self.overlayWindow.rootViewController.view,self.shellView.center);
    CGFloat halfWidth=self.shellView.bounds.size.width*hiddenScale*0.5;
    physical.x=hideLeft ? -halfWidth : CGRectGetMaxX(bounds)+halfWidth;
    CGPoint outside=MFSmallWindowViewPointForPhysicalPoint(self.overlayWindow.rootViewController.view,physical);
    [UIView animateWithDuration:MFShellAnimationDuration(MF_SMALL_WINDOW_MOTION_FADE_DURATION) animations:^{ self.edgeHiddenCapsuleView.alpha=1; }];
    [self animateLiveToCenter:outside scale:hiddenScale alpha:1 duration:MF_SMALL_WINDOW_MOTION_ROLE_DURATION completion:^{
        if(self.presentationTransitionGeneration==generation && self.edgeHidden) self.shellView.hidden=YES;
    }];
    self.lastInteraction = hideLeft ? @"edge-hidden-left" : @"edge-hidden-right";
    [self persistGeometry];
    // Where the Mini left the screen is where the next Mini appears.
    if (pushedOutAsMini) {
        [self persistMiniAnchor];
    }
    return YES;
}

- (void)animateLiveDismissalWithCompletion:(dispatch_block_t)completion {
    self.liveDismissalStarted=YES;
    if(self.shellView==nil || !self.hostRevealed || self.edgeHidden) {if(completion)completion();return;}
    MFSmallWindowTransitionPose source=[self interruptVisualTransition];
    MFSmallWindowTransitionPose target=source;target.scale*=0.9;target.alpha=0;
    [self setPrimaryInteractionRegionsHidden:YES];
    [self relinquishMiniSystemInputOwnership];[self relinquishLightweightSystemInputOwnership];
    [self ensureVisualTransition];
    if(![self.visualTransition beginFromPose:source toPose:target]){if(completion)completion();return;}
    [self.visualTransition settleToProgress:1 duration:MFShellAnimationDuration(MF_SMALL_WINDOW_MOTION_FADE_DURATION) completion:completion];
}

- (void)detachHostViewForRequest:(MFSmallWindowRequest *)request {
    [self.fullscreenTransferMonitor invalidate];
    self.fullscreenTransferMonitor = nil;
    self.preparedHandoffRequestIdentifier = nil;
    self.interactiveShrinkReadinessSession = nil;
    MFLogPresentationContinuity(@"before-shell-detach",MFPresentationContinuityEvidence(self));
    self.fullscreenCanvasYielded=NO;
    // Revoke visual eligibility before any cleanup can reenter Dock publication.
    self.liveDismissalStarted=YES;self.hostRevealed=NO;
    self.clientLayerRevealAuthorized=NO;
    [self.nativeStartupContentView removeFromSuperview];
    self.nativeStartupContentView = nil;
    self.nativeStartupRequestIdentifier = nil;
    [self commitQuickSessionDockVisibility:NO];
    [self.visualTransition stopPreservingCurrentPose];
    self.visualTransition=nil;
    self.liveFullscreenPresentation=NO;
    self.interactiveShrink.updateHandler=nil; self.interactiveShrink=nil;

    [self clearNotificationFailureMessage];
    (void)request;
    self.presentationTransitionGeneration += 1;
    [self relinquishMiniSystemInputOwnership];
    [self relinquishLightweightSystemInputOwnership];
    if (!self.landscapeWorkspaceActive) {
        [self persistGeometry];
    }
    if (self.lastPublishedQuickDockVisibility &&
        self.quickSessionDockVisibilityHandler != nil) {
        self.quickSessionDockVisibilityHandler(NO);
    }
    self.lastPublishedQuickDockVisibility = NO;
    [self.frozenSnapshotView removeFromSuperview];
    self.frozenSnapshotView = nil;
    // A fullscreen hand-over that never yielded first still ends under cover.
    if ([MFFullscreenHandoffCurtain sharedCurtain].raised) {
        [[MFFullscreenHandoffCurtain sharedCurtain] lowerAfterDelay:0.08 reason:@"shell-detached"];
    }
    self.hostView.userInteractionEnabled = NO;
    [self.hostView removeFromSuperview];
    [self.bottomIndicatorView removeFromSuperview];
    [self.quickSessionDockView removeFromSuperview];
    [self.shellView removeFromSuperview];
    [self.edgeHiddenControl removeFromSuperview];
    self.overlayWindow.hidden = YES;
    self.overlayWindow.rootViewController = nil;
    self.hostView = nil;
    [self.topInteractionView removeFromSuperview];
    [self.bottomInteractionView removeFromSuperview];
    [self.bottomLeftResizeInteractionView removeFromSuperview];
    [self.bottomLeftResizeHorizontalInteractionView removeFromSuperview];
    [self.bottomRightResizeInteractionView removeFromSuperview];
    [self.bottomRightResizeHorizontalInteractionView removeFromSuperview];
    self.topInteractionView = nil;
    self.bottomInteractionView = nil;
    self.bottomLeftResizeInteractionView = nil;
    self.bottomLeftResizeHorizontalInteractionView = nil;
    self.bottomRightResizeInteractionView = nil;
    self.bottomRightResizeHorizontalInteractionView = nil;
    self.edgeHiddenTapGesture = nil;
    self.edgeHiddenPanGesture = nil;
    self.edgeHiddenBarView = nil;
    self.edgeHiddenCapsuleView = nil;
    self.edgeHiddenControl = nil;
    self.bottomIndicatorView = nil;
    self.quickSessionDockView = nil;
    self.quickSessionDockSnapshot = nil;
    self.landscapeDockGeometrySignature = nil;
    self.bottomLeftResizeGesture = nil;
    self.bottomRightResizeGesture = nil;
    self.bottomThresholdFeedback = nil;
    self.bottomThresholdState = MFSmallWindowBottomThresholdStateNone;
    self.edgeRestoreIntentLatched = NO;
    self.topDragGesture = nil;
    self.contentCardView = nil;
    self.shellView = nil;
    self.overlayWindow = nil;
    self.switcherOcclusionWindowStateCaptured = NO;
    self.edgeHidden = NO;
    self.compact = NO;
    self.pendingCompactSideValid = NO;
    self.pendingMiniEntryRestoresExistingCenter = NO;
    self.clientLayerRevealAuthorized = NO;
    self.hostRevealed = NO;
    self.clientSurfaceFrozen = NO;
    self.landscapeWorkspaceActive = NO;
    self.landscapeWorkspaceEverActive = NO;
    self.landscapeWorkspaceOrientation = UIInterfaceOrientationUnknown;
    self.landscapeDisplayBounds = CGRectZero;
    self.landscapeWorkspaceGeometry =
        (MFSmallWindowLandscapeWorkspaceGeometry){0};
    self.presentationGeometry = (MFSmallWindowPresentationGeometry){0};
    self.targetOrientationPolicy = @{};
    self.pendingContentLayout=nil;self.appliedContentLayout=nil;self.contentLayoutProfiles=nil;
    self.targetContentSize = CGSizeZero;
    self.portraitLandscapeCardActive = NO;
    self.displayCoordinateMappingDetails = @{};
    self.committedDisplayMappingValid = NO;
    self.displayWorkspaceReflowInProgress = NO;
    self.displayWorkspaceReflowPending = NO;
    self.hiddenBootstrapDisplayReflowAuthorized = NO;
    self.displayWorkspaceEvidenceSignature = @"";
    self.miniSystemGestureRecognizer = nil;
    self.miniSystemRegistrationDetails = @{};
    self.miniSystemInputFailClosed = NO;
    self.geometryBundleIdentifier = @"";
    self.liveDismissalStarted=NO;
    self.interactiveShrinkPreviewOwner=nil;
    NSLog(@"[MeiFlow] small-window shell stage=detached");
}

- (BOOL)lightweightPanTransitionActive {
    return (self.lightweightSystemGestureRecognizer.trackingGestureActive &&
            self.lightweightSystemGestureRecognizer.latchedRegion==MFSmallWindowInputRegionWhiteBar &&
            MFGestureRecognizerIsInActiveTransition(self.lightweightSystemGestureRecognizer)) ||
        self.bottomThresholdState != MFSmallWindowBottomThresholdStateNone ||
        MFGestureRecognizerIsInActiveTransition(self.topDragGesture) ||
        MFGestureRecognizerIsInActiveTransition(
            self.bottomLeftResizeGesture) ||
        MFGestureRecognizerIsInActiveTransition(
            self.bottomRightResizeGesture);
}

- (CGRect)bottomIndicatorDoubleTapLocalHitFrame {
    if (self.overlayWindow == nil || self.shellView == nil ||
        self.contentCardView == nil || self.bottomIndicatorView == nil) {
        return CGRectNull;
    }
    CGRect shellLocalBounds = self.shellView.bounds;
    CGRect contentLocalFrame = [self.contentCardView
        convertRect:self.contentCardView.bounds toView:self.shellView];
    CGRect indicatorLocalFrame = [self.bottomIndicatorView
        convertRect:self.bottomIndicatorView.bounds toView:self.shellView];
    if (self.whiteBarOnRight) {
        CGFloat chromeLeft = MAX(CGRectGetMinX(shellLocalBounds),CGRectGetMaxX(contentLocalFrame));
        CGFloat width = CGRectGetMaxX(shellLocalBounds)-chromeLeft;
        if (width<=0.0 || CGRectIsEmpty(indicatorLocalFrame)) return CGRectNull;
        CGFloat height = MIN(CGRectGetHeight(shellLocalBounds),MAX(CGRectGetHeight(indicatorLocalFrame)+44.0,72.0));
        CGFloat y = MFClamp(CGRectGetMidY(indicatorLocalFrame)-height*0.5,
            CGRectGetMinY(shellLocalBounds),CGRectGetMaxY(shellLocalBounds)-height);
        return CGRectMake(chromeLeft,y,width,height);
    }
    CGFloat chromeTop = MAX(CGRectGetMinY(shellLocalBounds),
                            CGRectGetMaxY(contentLocalFrame));
    CGFloat chromeBottom = CGRectGetMaxY(shellLocalBounds);
    if (chromeBottom <= chromeTop || CGRectIsEmpty(indicatorLocalFrame)) {
        return CGRectNull;
    }

    // Keep double-tap arbitration entirely in the transparent indicator
    // chrome.  Horizontal padding makes the 48pt visual practical to hit,
    // while the hard top boundary guarantees that App content never waits on
    // or loses a double tap intended for the hosted Scene.
    CGFloat targetWidth = MIN(
        CGRectGetWidth(shellLocalBounds),
        MAX(CGRectGetWidth(indicatorLocalFrame) + 44.0, 72.0)
    );
    CGFloat minimumX = CGRectGetMinX(shellLocalBounds);
    CGFloat maximumX = CGRectGetMaxX(shellLocalBounds) - targetWidth;
    CGFloat targetX = MFClamp(
        CGRectGetMidX(indicatorLocalFrame) - targetWidth * 0.5,
        minimumX,
        MAX(minimumX, maximumX)
    );
    return CGRectMake(targetX,
                      chromeTop,
                      targetWidth,
                      chromeBottom - chromeTop);
}

- (CGRect)bottomIndicatorDoubleTapHitFrame {
    CGRect localFrame = [self bottomIndicatorDoubleTapLocalHitFrame];
    if (CGRectIsNull(localFrame) || CGRectIsEmpty(localFrame) ||
        self.shellView == nil || self.overlayWindow == nil) {
        return CGRectNull;
    }
    return [self.shellView convertRect:localFrame
                                toView:self.overlayWindow.rootViewController.view];
}

- (void)handleEdgeHiddenTap:(UITapGestureRecognizer *)gesture {
    if (gesture.state != UIGestureRecognizerStateRecognized ||
        !self.edgeHidden || self.clientSurfaceFrozen ||
        self.restoreMinimizedRequestHandler == nil) {
        return;
    }
    self.lastInteraction = @"edge-hidden-tap-restore-mini";
    [self emitInteractionEvent:self.lastInteraction details:@{}];
    self.restoreMinimizedRequestHandler();
}

- (void)handleEdgeHiddenDrag:(UIPanGestureRecognizer *)gesture {
    if (!self.edgeHidden || self.edgeHiddenControl == nil ||
        self.clientSurfaceFrozen) {
        return;
    }
    if (gesture.state == UIGestureRecognizerStateBegan) {
        if (self.keyboardDismissRequestHandler != nil) {
            self.keyboardDismissRequestHandler();
        }
        self.edgeHiddenDragStartCenter = MFSmallWindowPhysicalPointForView(self.overlayWindow.rootViewController.view,self.edgeHiddenControl.center);
        self.edgeRestoreIntentLatched = NO;
        self.lastInteraction = @"edge-hidden-inward-drag-began";
        return;
    }
    CGPoint translation = MFSmallWindowPhysicalVectorForView(self.overlayWindow,[gesture translationInView:self.overlayWindow]);
    CGFloat inwardDistance = self.compactOnLeft
        ? MAX(0.0, translation.x) : MAX(0.0, -translation.x);
    if (gesture.state == UIGestureRecognizerStateChanged) {
        self.edgeRestoreIntentLatched =
            MFSmallWindowStickyIntentAfterCrossing(
                self.edgeRestoreIntentLatched,
                inwardDistance,
                24.0
            );
        CGFloat visualDistance = MIN(inwardDistance, 32.0);
        self.edgeHiddenControl.center = MFSmallWindowViewPointForPhysicalPoint(self.overlayWindow.rootViewController.view,
            CGPointMake(self.edgeHiddenDragStartCenter.x+(self.compactOnLeft ? visualDistance : -visualDistance),self.edgeHiddenDragStartCenter.y));
        return;
    }
    if (gesture.state != UIGestureRecognizerStateEnded &&
        gesture.state != UIGestureRecognizerStateCancelled) {
        return;
    }
    CGPoint velocity = MFSmallWindowPhysicalVectorForView(self.overlayWindow, [gesture velocityInView:self.overlayWindow]);
    CGFloat inwardVelocity = self.compactOnLeft ? velocity.x : -velocity.x;
    BOOL committed = gesture.state == UIGestureRecognizerStateEnded &&
        (self.edgeRestoreIntentLatched || inwardDistance >= 24.0 ||
         inwardVelocity >= 180.0);
    self.edgeRestoreIntentLatched = NO;
    if (committed && self.restoreMinimizedRequestHandler != nil) {
        // The callback is intentionally void and may be rejected by the
        // generation/Registry gate.  Restore the only valid EdgeHidden
        // geometry before yielding ownership so rejection cannot strand the
        // capsule at an arbitrary inward drag position.
        self.edgeHiddenControl.center = MFSmallWindowViewPointForPhysicalPoint(self.overlayWindow.rootViewController.view,self.edgeHiddenDragStartCenter);
        self.lastInteraction = @"edge-hidden-inward-drag-restore-mini";
        [self emitInteractionEvent:self.lastInteraction
                           details:@{
            @"translation": NSStringFromCGPoint(translation),
            @"velocity": NSStringFromCGPoint(velocity)
        }];
        self.restoreMinimizedRequestHandler();
        return;
    }
    [UIView animateWithDuration:MFShellAnimationDuration(MF_SMALL_WINDOW_MOTION_SETTLE_DURATION)
                          delay:0.0
         usingSpringWithDamping:1.0
          initialSpringVelocity:0.0
                        options:UIViewAnimationOptionBeginFromCurrentState |
                            UIViewAnimationOptionAllowUserInteraction
                     animations:^{
        self.edgeHiddenControl.center = MFSmallWindowViewPointForPhysicalPoint(self.overlayWindow.rootViewController.view,self.edgeHiddenDragStartCenter);
    }
                     completion:nil];
    self.lastInteraction = @"edge-hidden-inward-drag-cancelled";
    [self schedulePendingContentLayout];
}

- (CGFloat)minimumCompactPhysicalCenterY {
    UIView *root=self.overlayWindow.rootViewController.view;
    CGRect safe=MFSmallWindowPhysicalSafeBoundsForView(root);
    CGFloat roleScale=self.presentationGeometry.valid ? self.presentationGeometry.miniRoleScale : MFSmallWindowCompactScale;
    return CGRectGetMinY(safe)+self.shellView.bounds.size.height*roleScale*0.5+12.0;
}

- (CGPoint)compactCenterForLeft:(BOOL)left preferredPhysicalY:(CGFloat)preferredY {
    UIView *root=self.overlayWindow.rootViewController.view;
    CGRect safe=MFSmallWindowPhysicalSafeBoundsForView(root);
    CGFloat roleScale=self.presentationGeometry.valid ? self.presentationGeometry.miniRoleScale : MFSmallWindowCompactScale;
    CGFloat halfWidth=self.shellView.bounds.size.width*roleScale*0.5;
    CGFloat halfHeight=self.shellView.bounds.size.height*roleScale*0.5;
    CGFloat minimumY=CGRectGetMinY(safe)+halfHeight+12.0;
    CGFloat maximumY=MAX(minimumY,CGRectGetMaxY(safe)-halfHeight-12.0);
    CGFloat y=isfinite(preferredY) ? preferredY :
        (self.presentationGeometry.valid ? self.presentationGeometry.miniLeftCenter.y : minimumY);
    CGPoint physical=CGPointMake(left ? CGRectGetMinX(safe)+halfWidth+10.0 : CGRectGetMaxX(safe)-halfWidth-10.0,
        MFClamp(y,minimumY,maximumY));
    return MFSmallWindowViewPointForPhysicalPoint(root,physical);
}

- (CGPoint)compactCenterForLeft:(BOOL)left {
    UIView *root=self.overlayWindow.rootViewController.view;
    CGFloat y=CGPointEqualToPoint(self.compactCenter,CGPointZero) ? NAN :
        MFSmallWindowPhysicalPointForView(root,self.compactCenter).y;
    return [self compactCenterForLeft:left preferredPhysicalY:y];
}

// A window entering the Mini form takes the stored height, not the height
// its own Mini had the last time: that one made the position follow the App.
- (CGPoint)miniEntryCenterForLeft:(BOOL)left {
    UIScreen *screen = self.overlayWindow.screen ?: UIScreen.mainScreen;
    CGRect displayBounds = screen.coordinateSpace.bounds;
    if (CGRectGetWidth(displayBounds) <= CGRectGetHeight(displayBounds)) {
        return [self compactCenterForLeft:left preferredPhysicalY:NAN];
    }
    return [self compactCenterForLeft:left
                   preferredPhysicalY:[self minimumCompactPhysicalCenterY]];
}

// The stored Mini height (through the presentation geometry) and side as they
// are now; another App's Mini may have been moved since this window read them.
- (void)reloadGlobalMiniAnchor {
    CGSize nativeContentSize = self.targetContentSize.width > 0.0 &&
        self.targetContentSize.height > 0.0
        ? self.targetContentSize
        : self.hostView.bounds.size;
    UIScreen *screen = self.overlayWindow.screen ?: UIScreen.mainScreen;
    MFSmallWindowPresentationGeometry latestGeometry =
        [self currentPresentationGeometryForDisplayBounds:
            screen.coordinateSpace.bounds
                                         nativeContentSize:nativeContentSize];
    if (latestGeometry.valid) {
        self.presentationGeometry = latestGeometry;
    }
    CGFloat persistedMiniSide = MFSmallWindowGlobalGeometryPreferenceCGFloat(
        self.landscapeWorkspaceActive ? MFShellLandscapeGeometryComponent(@"MiniOnLeft", self.targetContentSize) : @"MiniOnLeft", self.geometryBundleIdentifier, -1.0);
    if (persistedMiniSide >= 0.0 && persistedMiniSide <= 1.0) {
        self.compactOnLeft = persistedMiniSide >= 0.5;
        self.persistedCompactSideValid = YES;
    }
}

- (CGPoint)clampedCompactPhysicalCenter:(CGPoint)center {
    UIView *root=self.overlayWindow.rootViewController.view;
    CGRect safe=MFSmallWindowPhysicalSafeBoundsForView(root);
    CGFloat roleScale=self.presentationGeometry.valid ? self.presentationGeometry.miniRoleScale : MFSmallWindowCompactScale;
    CGFloat halfWidth=self.shellView.bounds.size.width*roleScale*0.5;
    CGFloat halfHeight=self.shellView.bounds.size.height*roleScale*0.5;
    CGFloat minX=CGRectGetMinX(safe)+halfWidth+10.0,maxX=MAX(minX,CGRectGetMaxX(safe)-halfWidth-10.0);
    CGFloat minY=CGRectGetMinY(safe)+halfHeight+12.0,maxY=MAX(minY,CGRectGetMaxY(safe)-halfHeight-12.0);
    return CGPointMake(MFClamp(center.x,minX,maxX),MFClamp(center.y,minY,maxY));
}

- (void)handleSystemMiniGesture:
            (MFSystemMiniGestureRecognizer *)gesture
                     identity:(NSString *)identity
                   generation:(NSUInteger)generation {
    BOOL exactOwner = gesture == self.miniSystemGestureRecognizer &&
        self.compact && !self.edgeHidden && !self.clientSurfaceFrozen &&
        [identity isEqualToString:self.miniSystemTargetIdentity] &&
        generation == self.miniSystemTargetGeneration &&
        [gesture.latchedTargetIdentity isEqualToString:identity] &&
        gesture.latchedTargetGeneration == generation;
    if (!exactOwner || self.shellView == nil) {
        return;
    }

    CGPoint translation = gesture.displayTranslation;
    CGPoint velocity = gesture.displayVelocity;
    if (gesture.state == UIGestureRecognizerStateBegan) {
        [self interruptVisualTransition];
        if (self.keyboardDismissRequestHandler != nil) {
            self.keyboardDismissRequestHandler();
        }
        self.compactDragStartCenter = CGPointMake(CGRectGetMidX(gesture.latchedVisualFrame),CGRectGetMidY(gesture.latchedVisualFrame));
        [self.shellView.layer removeAllAnimations];
        self.shellView.center=MFSmallWindowViewPointForPhysicalPoint(self.overlayWindow.rootViewController.view,self.compactDragStartCenter);
        self.lastInteraction = @"mini-system-owner-began";
        [self emitInteractionEvent:self.lastInteraction details:@{
            @"targetIdentity": identity,
            @"targetGeneration": @(generation),
            @"latchedVisualFrame":
                NSStringFromCGRect(gesture.latchedVisualFrame),
            @"assertionActive": @(gesture.assertionActive)
        }];
        return;
    }
    if (gesture.state == UIGestureRecognizerStateChanged) {
        CGPoint physical=[self clampedCompactPhysicalCenter:CGPointMake(
            self.compactDragStartCenter.x + translation.x,
            self.compactDragStartCenter.y + translation.y)];
        self.shellView.center=MFSmallWindowViewPointForPhysicalPoint(self.overlayWindow.rootViewController.view,physical);
        self.lastInteraction = @"mini-system-owner-changed";
        return;
    }
    if (gesture.state == UIGestureRecognizerStateCancelled ||
        gesture.state == UIGestureRecognizerStateFailed) {
        // A touch can interrupt Edge restoration before the card reaches its
        // anchor. Cancelling must not leave that intermediate pose half outside
        // the display; preserve its vertical position and settle to a legal side.
        CGPoint anchor = [self compactCenterForLeft:self.compactOnLeft
            preferredPhysicalY:self.compactDragStartCenter.y];
        self.compactCenter = anchor;
        [self animateLiveToCenter:anchor scale:self.presentationGeometry.miniRoleScale alpha:1.0
                         duration:MF_SMALL_WINDOW_MOTION_SETTLE_DURATION completion:nil];
        self.lastInteraction = @"mini-system-owner-cancelled";
        [self emitInteractionEvent:self.lastInteraction details:@{
            @"targetIdentity": identity,
            @"targetGeneration": @(generation),
            @"translation": NSStringFromCGPoint(translation)
        }];
        return;
    }
    if (gesture.state != UIGestureRecognizerStateEnded) {
        return;
    }

    CGPoint releasedCenter = MFSmallWindowPhysicalPointForView(self.overlayWindow.rootViewController.view,self.shellView.center);
    MFSystemMiniGestureIntent intent = gesture.terminalIntent;
    if (intent == MFSystemMiniGestureIntentRestoreLightweight) {
        self.compactCenter = [self compactCenterForLeft:self.compactOnLeft
                                             preferredPhysicalY:releasedCenter.y];
        self.shellView.center = self.compactCenter;
        self.lastInteraction = @"mini-single-tap-restore-lightweight";
        [self emitInteractionEvent:self.lastInteraction details:@{
            @"targetIdentity": identity,
            @"targetGeneration": @(generation)
        }];
        if (self.restoreRequestHandler != nil) {
            self.restoreRequestHandler();
        }
        return;
    }
    if (intent == MFSystemMiniGestureIntentClose) {
        self.shellView.center = MFSmallWindowViewPointForPhysicalPoint(self.overlayWindow.rootViewController.view,self.compactDragStartCenter);
        self.lastInteraction = @"mini-up-close-keepalive-requested";
        [self emitInteractionEvent:self.lastInteraction details:@{
            @"releasedCenter": NSStringFromCGPoint(releasedCenter),
            @"translation": NSStringFromCGPoint(translation),
            @"velocity": NSStringFromCGPoint(velocity)
        }];
        if (self.closeRequestHandler != nil) {
            self.closeRequestHandler();
        }
        return;
    }

    BOOL hideLeft = intent == MFSystemMiniGestureIntentHideLeft;
    BOOL hideRight = intent == MFSystemMiniGestureIntentHideRight;
    if ((hideLeft || hideRight) && self.hideAtEdgeRequestHandler != nil) {
        self.compactOnLeft = hideLeft;
        self.persistedCompactSideValid = YES;
        self.compactCenter = [self compactCenterForLeft:hideLeft
                                             preferredPhysicalY:releasedCenter.y];
        // A void transaction callback may reject. Commit the only legal Mini
        // anchor first so an unsuccessful EdgeHidden request cannot strand a
        // freely-positioned pseudo state.
        self.shellView.center = self.compactCenter;
        self.lastInteraction = hideLeft
            ? @"mini-drag-edge-hidden-left-requested"
            : @"mini-drag-edge-hidden-right-requested";
        [self emitInteractionEvent:self.lastInteraction details:@{
            @"releasedCenter": NSStringFromCGPoint(releasedCenter),
            @"restoreCenter": NSStringFromCGPoint(self.compactCenter),
            @"targetGeneration": @(generation)
        }];
        self.hideAtEdgeRequestHandler();
        return;
    }

    BOOL targetLeft = intent == MFSystemMiniGestureIntentSettleLeft
        ? YES : (intent == MFSystemMiniGestureIntentSettleRight
            ? NO : self.compactOnLeft);
    CGPoint anchor = [self compactCenterForLeft:targetLeft
                                     preferredPhysicalY:releasedCenter.y];
    self.compactOnLeft = targetLeft;
    self.persistedCompactSideValid = YES;
    self.compactCenter = anchor;
    [self animateLiveToCenter:anchor scale:self.presentationGeometry.miniRoleScale alpha:1.0 duration:MF_SMALL_WINDOW_MOTION_SETTLE_DURATION completion:nil];
    self.lastInteraction = targetLeft
        ? @"mini-settled-left" : @"mini-settled-right";
    [self emitInteractionEvent:self.lastInteraction details:@{
        @"releasedCenter": NSStringFromCGPoint(releasedCenter),
        @"settledCenter": NSStringFromCGPoint(anchor),
        @"velocity": NSStringFromCGPoint(velocity),
        @"targetGeneration": @(generation)
    }];
    [self persistGeometry];
}

- (void)handleTopDrag:(UIPanGestureRecognizer *)gesture {
    if (self.shellView == nil || self.compact ||
        self.edgeHidden || self.clientSurfaceFrozen) {
        return;
    }
    if (gesture.state == UIGestureRecognizerStateBegan) {
        [self interruptVisualTransition];
        if (self.keyboardDismissRequestHandler != nil) {
            self.keyboardDismissRequestHandler();
        }
        self.dragStartCenter = MFSmallWindowPhysicalPointForView(self.overlayWindow.rootViewController.view,self.shellView.center);
        self.lastInteraction = @"lightweight-top-drag-began";
        [self emitInteractionEvent:self.lastInteraction
                           details:@{
            @"shellFrame": NSStringFromCGRect(self.shellView.frame)
        }];
        return;
    }
    CGPoint translation = MFSmallWindowPhysicalVectorForView(self.overlayWindow,[gesture translationInView:self.overlayWindow]);
    if (gesture.state == UIGestureRecognizerStateChanged) {
        self.shellView.center = MFSmallWindowViewPointForPhysicalPoint(self.overlayWindow.rootViewController.view,
            CGPointMake(self.dragStartCenter.x+translation.x,self.dragStartCenter.y+translation.y));
        [self updateInteractionRegions];
        return;
    }
    if (gesture.state != UIGestureRecognizerStateEnded &&
        gesture.state != UIGestureRecognizerStateCancelled) {
        return;
    }
    if (gesture.state == UIGestureRecognizerStateCancelled) {
        [self animateLiveToCenter:self.normalCenter scale:self.currentScale alpha:1 duration:MF_SMALL_WINDOW_MOTION_SETTLE_DURATION completion:nil];
        self.lastInteraction = @"lightweight-top-drag-cancelled";
        [self updateInteractionRegions];
        [self emitInteractionEvent:self.lastInteraction details:@{}];
        return;
    }
    CGPoint clamped = [self clampedCenter:self.shellView.center
                                     scale:self.currentScale];
    [self animateLiveToCenter:clamped scale:self.currentScale alpha:1 duration:MF_SMALL_WINDOW_MOTION_SETTLE_DURATION completion:nil];
    self.normalCenter = clamped;
    self.lastInteraction = @"lightweight-top-drag-moved";
    [self updateInteractionRegions];
    [self emitInteractionEvent:@"lightweight-top-drag-ended"
                       details:@{
        @"translation": NSStringFromCGPoint(translation),
        @"shellFrame": NSStringFromCGRect(self.shellView.frame)
    }];
    [self persistGeometry];
}

- (void)handleBottomCornerResize:(UIPanGestureRecognizer *)gesture {
    if (self.shellView == nil || self.compact || self.edgeHidden ||
        self.clientSurfaceFrozen) {
        return;
    }
    BOOL fromLeft = gesture == self.bottomLeftResizeGesture;
    CGPoint translation = MFSmallWindowPhysicalVectorForView(self.overlayWindow,[gesture translationInView:self.overlayWindow]);
    CGSize shellSize = self.shellView.bounds.size;
    if (gesture.state == UIGestureRecognizerStateBegan) {
        MFSmallWindowTransitionPose visible = [self interruptVisualTransition];
        self.currentScale = visible.scale;
        self.resizeStartScale = self.currentScale;
        self.resizeStartCenter = self.shellView.center;
        CGFloat halfWidth = shellSize.width * self.currentScale * 0.5;
        CGFloat halfHeight = shellSize.height * self.currentScale * 0.5;
        CGPoint physical=MFSmallWindowPhysicalPointForView(self.overlayWindow.rootViewController.view,self.shellView.center);
        self.resizeAnchor = CGPointMake(physical.x+(fromLeft ? halfWidth : -halfWidth),physical.y-halfHeight);
        self.lastInteraction = fromLeft
            ? @"lightweight-bottom-left-resize-began"
            : @"lightweight-bottom-right-resize-began";
        [self emitInteractionEvent:self.lastInteraction details:@{
            @"startScale": @(self.currentScale),
            @"anchor": NSStringFromCGPoint(self.resizeAnchor)
        }];
        return;
    }
    if (gesture.state == UIGestureRecognizerStateChanged) {
        CGRect safe=MFSmallWindowPhysicalSafeBoundsForView(self.overlayWindow.rootViewController.view);
        CGFloat margin=self.landscapeWorkspaceActive ? 5.0 : 8.0;
        CGFloat widthFit=(safe.size.width-2*margin)/shellSize.width;
        CGFloat heightFit=(safe.size.height-2*margin)/shellSize.height;
        CGFloat maximumScale = MAX(MFSmallWindowMinimumScale,
            MIN(MFSmallWindowMaximumScale, MIN(widthFit, heightFit)));
        CGFloat scale = (CGFloat)MFSmallWindowScaleForDiagonalResize(
            fromLeft,
            (MFSmallWindowInteractionPoint){translation.x, translation.y},
            shellSize.width,
            shellSize.height,
            self.resizeStartScale,
            MFSmallWindowMinimumScale,
            maximumScale
        );
        CGFloat halfWidth = shellSize.width * scale * 0.5;
        CGFloat halfHeight = shellSize.height * scale * 0.5;
        self.currentScale = scale;
        self.shellView.center = MFSmallWindowViewPointForPhysicalPoint(self.overlayWindow.rootViewController.view,
            CGPointMake(self.resizeAnchor.x+(fromLeft ? -halfWidth : halfWidth),self.resizeAnchor.y+halfHeight));
        self.shellView.transform = [self shellTransformForScale:scale];
        [self updateInteractionRegions];
        return;
    }
    if (gesture.state != UIGestureRecognizerStateEnded &&
        gesture.state != UIGestureRecognizerStateCancelled) {
        return;
    }
    if (gesture.state == UIGestureRecognizerStateCancelled) {
        self.currentScale = self.resizeStartScale;
        [self animateLiveToCenter:self.resizeStartCenter scale:self.resizeStartScale alpha:1 duration:MF_SMALL_WINDOW_MOTION_SETTLE_DURATION completion:nil];
        self.lastInteraction = @"lightweight-corner-resize-cancelled";
    } else {
        CGPoint clamped = [self clampedCenter:self.shellView.center
                                         scale:self.currentScale];
        self.shellView.center = clamped;
        self.normalCenter = clamped;
        self.lastInteraction = fromLeft
            ? @"lightweight-bottom-left-resize-ended"
            : @"lightweight-bottom-right-resize-ended";
        [self persistGeometry];
    }
    [self updateInteractionRegions];
    [self emitInteractionEvent:self.lastInteraction details:@{
        @"translation": NSStringFromCGPoint(translation),
        @"scale": @(self.currentScale),
        @"shellFrame": NSStringFromCGRect(self.shellView.frame)
    }];
}

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gestureRecognizer {
    if (gestureRecognizer == self.topDragGesture) {
        return !self.compact && !self.edgeHidden &&
            !self.clientSurfaceFrozen;
    }
    if (gestureRecognizer == self.edgeHiddenPanGesture) {
        return self.edgeHidden && !self.clientSurfaceFrozen;
    }
    if (self.compact || self.edgeHidden) {
        return NO;
    }
    if (gestureRecognizer == self.bottomLeftResizeGesture ||
        gestureRecognizer == self.bottomRightResizeGesture) {
        // UIPanGestureRecognizer already owns the movement hysteresis. An
        // additional instantaneous speed gate made deliberate slow diagonal
        // resizing impossible.
        return YES;
    }
    return YES;
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer
        shouldReceiveTouch:(UITouch *)touch {
    if (gestureRecognizer == self.edgeHiddenPanGesture ||
        gestureRecognizer == self.edgeHiddenTapGesture) {
        return self.edgeHidden && !self.clientSurfaceFrozen;
    }
    if (self.shellView == nil || !self.hostRevealed ||
        self.compact || self.edgeHidden || self.clientSurfaceFrozen) {
        return NO;
    }
    CGPoint location = [touch locationInView:self.overlayWindow];
    UIScreen *screen = self.overlayWindow.screen ?: UIScreen.mainScreen;
    CGPoint screenPoint = [self.overlayWindow convertPoint:location
        toCoordinateSpace:screen.coordinateSpace];
    if ([[MFKeyboardCarrierController sharedController]
            ownsPriorityInteractionAtScreenPoint:screenPoint]) {
        return NO;
    }
    if ([self quickSessionDockOwnsPointInOverlay:location]) {
        return NO;
    }
    if (gestureRecognizer == self.topDragGesture) {
        return CGRectContainsPoint(self.topInteractionView.bounds, [touch locationInView:self.topInteractionView]);
    }
    if (gestureRecognizer == self.bottomLeftResizeGesture) {
        return CGRectContainsPoint(self.bottomLeftResizeInteractionView.bounds,
                                   [touch locationInView:self.bottomLeftResizeInteractionView]) ||
            CGRectContainsPoint(self.bottomLeftResizeHorizontalInteractionView.bounds,
                [touch locationInView:self.bottomLeftResizeHorizontalInteractionView]);
    }
    if (gestureRecognizer == self.bottomRightResizeGesture) {
        return CGRectContainsPoint(self.bottomRightResizeInteractionView.bounds,
                                   [touch locationInView:self.bottomRightResizeInteractionView]) ||
            CGRectContainsPoint(self.bottomRightResizeHorizontalInteractionView.bounds,
                [touch locationInView:self.bottomRightResizeHorizontalInteractionView]);
    }
    return NO;
}

- (BOOL)gestureRecognizer:(__unused UIGestureRecognizer *)gestureRecognizer
        shouldRecognizeSimultaneouslyWithGestureRecognizer:
            (__unused UIGestureRecognizer *)otherGestureRecognizer {
    return NO;
}

- (NSDictionary<NSString *, id> *)surfaceBindingSnapshotForSession:
        (id<MFHostedSceneSession>)session {
    if (![NSThread isMainThread]) {
        return @{
            @"available": @NO,
            @"evaluatedOnMainThread": @NO,
            @"structuralBindingValid": @NO,
            @"clientSurfaceEvidenceAvailable": @NO,
            @"clientSurfaceLive": @NO,
            @"prioritizedPresenterEvidenceAvailable": @NO,
            @"prioritizedPresenterMatches": @NO,
            @"degradedEvidence": @YES,
            @"liveSurfaceBindingValid": @NO,
            @"failureReasons": @[@"off-main-thread-evaluation-refused"]
        };
    }

    id expectedPresenter = nil;
    if ([session respondsToSelector:@selector(scenePresenterObject)]) {
        expectedPresenter = session.scenePresenterObject;
    }
    id expectedSceneViewController = nil;
    if ([session respondsToSelector:
            @selector(sceneViewControllerObject)]) {
        expectedSceneViewController = session.sceneViewControllerObject;
    }
    UIView *expectedControllerRootView = nil;
    if ([session respondsToSelector:
            @selector(sceneViewControllerRootViewObject)]) {
        expectedControllerRootView =
            session.sceneViewControllerRootViewObject;
    }
    UIView *expectedNativeContentView = nil;
    if ([session respondsToSelector:@selector(nativeContentViewObject)]) {
        expectedNativeContentView = session.nativeContentViewObject;
    }
    UIView *expectedHost = session == nil ? nil : session.hostView;
    NSDictionary<NSString *, id> *sessionDiagnostics = @{};
    if ([session respondsToSelector:@selector(diagnosticSnapshot)] &&
        [session.diagnosticSnapshot isKindOfClass:NSDictionary.class]) {
        sessionDiagnostics = session.diagnosticSnapshot;
    }
    NSDictionary<NSString *, id> *sessionHostDetails =
        [sessionDiagnostics[@"hostDetails"]
            isKindOfClass:NSDictionary.class] ?
            sessionDiagnostics[@"hostDetails"] : @{};
    BOOL directNativeSceneViewHost =
        [sessionHostDetails[@"directNativeSceneViewHost"] boolValue] &&
        [sessionHostDetails[@"nativeSceneViewHandleIdentityVerified"]
            boolValue];
    BOOL controllerOwnedNativeSceneViewHost =
        directNativeSceneViewHost &&
        [sessionHostDetails[@"controllerOwnedNativeSceneViewHost"]
            boolValue];
    BOOL controllerOwnedDualCanvasEvidenceOnly =
        controllerOwnedNativeSceneViewHost &&
        [sessionHostDetails[@"controllerOwnedDualCanvasEvidenceOnly"]
            boolValue];
    BOOL remoteSurfaceRevealAllowed = !directNativeSceneViewHost ||
        [sessionHostDetails[@"remoteSurfaceRevealAllowed"] boolValue];
    BOOL dualCanvasObjectsAvailable =
        expectedControllerRootView != nil &&
        expectedNativeContentView != nil;
    BOOL nativeContentBelongsToControllerRoot =
        dualCanvasObjectsAvailable &&
        (expectedNativeContentView == expectedControllerRootView ||
         [expectedNativeContentView
             isDescendantOfView:expectedControllerRootView]);
    BOOL controllerOwnerIdentityVerified =
        controllerOwnedNativeSceneViewHost &&
        expectedSceneViewController != nil &&
        dualCanvasObjectsAvailable &&
        nativeContentBelongsToControllerRoot &&
        [sessionHostDetails[
            @"sceneViewControllerHandleIdentityVerified"] boolValue] &&
        [sessionHostDetails[
            @"sceneViewControllerSceneViewIdentityVerified"] boolValue];
    BOOL presentationViewABIAvailable = NO;
    BOOL presentationViewReadSucceeded = NO;
    NSString *presentationViewExceptionName = @"";
    NSString *presentationViewExceptionReason = @"";
    UIView *presenterPresentationView = MFSmallWindowSurfaceReadPresentationView(
        expectedPresenter,
        &presentationViewABIAvailable,
        &presentationViewReadSucceeded,
        &presentationViewExceptionName,
        &presentationViewExceptionReason
    );

    UIView *shellHost = self.hostView;
    UIWindow *overlayWindow = self.overlayWindow;
    UIView *expectedSuperview = self.contentCardView;
    UIWindow *hostWindow = shellHost.window;
    UIView *hostSuperview = shellHost.superview;
    UIWindow *controllerRootWindow = expectedControllerRootView.window;
    UIWindow *nativeContentWindow = expectedNativeContentView.window;
    CGRect nativeContentFrameInControllerRoot = CGRectNull;
    CGRect nativeContentFrameInOverlay = CGRectNull;
    if (nativeContentBelongsToControllerRoot) {
        nativeContentFrameInControllerRoot = [expectedNativeContentView
            convertRect:expectedNativeContentView.bounds
              toView:expectedControllerRootView];
    }
    if (expectedNativeContentView != nil && overlayWindow != nil &&
        expectedNativeContentView.window == overlayWindow) {
        nativeContentFrameInOverlay = [expectedNativeContentView
            convertRect:expectedNativeContentView.bounds
              toView:overlayWindow];
    }
    CGRect hostFrameInWindow = CGRectNull;
    BOOL hostVisibleGeometry = MFSmallWindowSurfaceViewHasVisibleGeometry(
        shellHost,
        overlayWindow,
        &hostFrameInWindow
    );
    BOOL hostGeometryAvailable = !CGRectIsNull(hostFrameInWindow) &&
        !CGRectIsEmpty(hostFrameInWindow) && !CGRectIsInfinite(hostFrameInWindow) &&
        isfinite(hostFrameInWindow.origin.x) && isfinite(hostFrameInWindow.origin.y) &&
        isfinite(hostFrameInWindow.size.width) && isfinite(hostFrameInWindow.size.height);
    // A live card can start Edge restoration entirely outside the display.
    // Keep attachment, remote-content evidence and visibility as distinct facts.
    BOOL restoringOffscreenGeometry = hostGeometryAvailable &&
        self.edgeRestorationGeneration>0 &&
        self.edgeRestorationGeneration==self.presentationTransitionGeneration &&
        self.visualTransition.active && self.hostRevealed && !self.edgeHidden &&
        !self.clientSurfaceFrozen && !self.liveDismissalStarted;
    CALayer *hostLayer = shellHost.layer;
    CALayer *hostPresentationLayer = hostLayer.presentationLayer;
    BOOL hostLayerVisible = hostLayer != nil && !hostLayer.hidden &&
        hostLayer.opacity > 0.01 && !CGRectIsEmpty(hostLayer.bounds) &&
        !CGRectIsNull(hostLayer.bounds) &&
        !CGRectIsInfinite(hostLayer.bounds);
    BOOL sceneSurfaceContainer =
        [expectedHost isKindOfClass:MFSceneSurfaceContainerView.class];
    UIView *containedPresentationView = sceneSurfaceContainer ?
        ((MFSceneSurfaceContainerView *)expectedHost).presentationView : nil;
    BOOL containerMatchesPresentationView = sceneSurfaceContainer &&
        containedPresentationView == presenterPresentationView &&
        [containedPresentationView isDescendantOfView:expectedHost];
    BOOL expectedHostMatchesPresentationView =
        directNativeSceneViewHost ? expectedHost != nil :
        (expectedHost != nil &&
         (expectedHost == presenterPresentationView ||
          containerMatchesPresentationView));
    BOOL shellHostMatchesExpectedHost = shellHost != nil &&
        shellHost == expectedHost;
    BOOL hostAttachedToShell = shellHost != nil &&
        hostSuperview == expectedSuperview &&
        expectedSuperview.superview == self.shellView;
    BOOL hostWindowMatchesOverlay = hostWindow != nil &&
        hostWindow == overlayWindow;
    BOOL overlaySceneMatchesHostScene = overlayWindow != nil &&
        hostWindow.windowScene != nil &&
        hostWindow.windowScene == overlayWindow.windowScene;
    BOOL sessionPhaseReady = session != nil &&
        session.phase == MFHostedSceneSessionPhaseReady;
    BOOL ownerBindingValid = directNativeSceneViewHost ?
        (expectedPresenter == nil && controllerOwnerIdentityVerified) :
        (expectedPresenter != nil && presentationViewABIAvailable &&
         presentationViewReadSucceeded &&
         expectedHostMatchesPresentationView);
    BOOL structuralBindingValid = sessionPhaseReady &&
        ownerBindingValid &&
        shellHostMatchesExpectedHost && hostAttachedToShell &&
        hostWindowMatchesOverlay && overlaySceneMatchesHostScene &&
        hostGeometryAvailable && hostLayerVisible;

    NSDictionary<NSString *, id> *clientSurfaceEvidence =
        MFSmallWindowSurfaceClientSurfaceEvidence(shellHost);
    NSDictionary<NSString *, id> *nativeContentSurfaceEvidence =
        MFSmallWindowSurfaceClientSurfaceEvidence(expectedNativeContentView);
    BOOL nativeContentSurfaceEvidenceAvailable =
        [nativeContentSurfaceEvidence[@"available"] boolValue];
    NSDictionary<NSString *, id> *effectiveSurfaceEvidence =
        directNativeSceneViewHost ? nativeContentSurfaceEvidence :
            clientSurfaceEvidence;
    BOOL clientSurfaceEvidenceAvailable =
        directNativeSceneViewHost ?
            nativeContentSurfaceEvidenceAvailable :
            [clientSurfaceEvidence[@"available"] boolValue];
    BOOL heuristicClientSurfaceLive = structuralBindingValid &&
        [effectiveSurfaceEvidence[@"live"] boolValue];
    NSUInteger visibleCandidateLayerCount =
        [nativeContentSurfaceEvidence[
            @"visibleClientCandidateLayerCount"]
            unsignedIntegerValue];
    NSUInteger visibleContentsLayerCount =
        [nativeContentSurfaceEvidence[@"visibleContentsLayerCount"]
            unsignedIntegerValue];
    CALayer *nativeContentLayer = expectedNativeContentView.layer;
    BOOL nativeRootLayerHasConcreteRemoteContent =
        nativeContentLayer != nil &&
        (nativeContentLayer.contents != nil ||
         MFSmallWindowSurfaceClassDescribesClientSurface(nativeContentLayer.class));
    BOOL concreteRemoteLayerEvidence =
        visibleCandidateLayerCount > 0 ||
        visibleContentsLayerCount > 0 ||
        nativeRootLayerHasConcreteRemoteContent;
    // A Scene-named UIView alone is not remote-content evidence: 143/144
    // proved that the nil-requester background shell satisfies that heuristic.
    // The controller-owned host must additionally expose a concrete remote
    // layer class or layer contents before it can be revealed.
    BOOL directRemoteSurfaceContractVerified =
        !directNativeSceneViewHost ||
        (remoteSurfaceRevealAllowed &&
         !controllerOwnedDualCanvasEvidenceOnly &&
         controllerOwnerIdentityVerified && concreteRemoteLayerEvidence);
    BOOL clientSurfaceLive = heuristicClientSurfaceLive &&
        directRemoteSurfaceContractVerified;

    // UIKit exposes the expected presenter's presentationView contract, but
    // it does not expose a safe, verified read-only API that says which
    // presenter the Workspace currently prioritizes.  Record that gap rather
    // than inferring priority from Scene foreground state or layerCount.
    BOOL prioritizedPresenterEvidenceAvailable = NO;
    BOOL prioritizedPresenterMatches = NO;
    BOOL degradedEvidence = !prioritizedPresenterEvidenceAvailable;
    BOOL liveSurfaceBindingValid = structuralBindingValid &&
        clientSurfaceEvidenceAvailable && clientSurfaceLive &&
        (hostVisibleGeometry || restoringOffscreenGeometry) &&
        (!prioritizedPresenterEvidenceAvailable ||
         prioritizedPresenterMatches);

    NSMutableArray<NSString *> *failureReasons = [NSMutableArray array];
    if (session == nil) {
        [failureReasons addObject:@"session-unavailable"];
    } else if (!sessionPhaseReady) {
        [failureReasons addObject:@"session-phase-not-ready"];
    }
    if (!directNativeSceneViewHost && expectedPresenter == nil) {
        [failureReasons addObject:@"expected-presenter-unavailable"];
    }
    if (directNativeSceneViewHost &&
        !controllerOwnedNativeSceneViewHost) {
        [failureReasons addObject:
            @"controller-owned-host-contract-unavailable"];
    } else if (directNativeSceneViewHost &&
               expectedSceneViewController == nil) {
        [failureReasons addObject:
            @"scene-view-controller-unavailable"];
    } else if (directNativeSceneViewHost &&
               !controllerOwnerIdentityVerified) {
        [failureReasons addObject:
            @"scene-view-controller-identity-unverified"];
    }
    if (controllerOwnedDualCanvasEvidenceOnly) {
        [failureReasons addObject:
            @"controller-owned-dual-canvas-evidence-only"];
    }
    if (!directNativeSceneViewHost && !presentationViewABIAvailable) {
        [failureReasons addObject:@"presentation-view-getter-abi-unavailable"];
    } else if (!directNativeSceneViewHost &&
               !presentationViewReadSucceeded) {
        [failureReasons addObject:@"presentation-view-read-failed"];
    }
    if (!directNativeSceneViewHost &&
        !expectedHostMatchesPresentationView) {
        [failureReasons addObject:@"presenter-presentation-view-mismatch"];
    }
    if (!shellHostMatchesExpectedHost) {
        [failureReasons addObject:@"shell-host-mismatch"];
    }
    if (!hostAttachedToShell) {
        [failureReasons addObject:@"host-detached-from-shell"];
    }
    if (!hostWindowMatchesOverlay) {
        [failureReasons addObject:@"host-window-mismatch"];
    }
    if (!overlaySceneMatchesHostScene) {
        [failureReasons addObject:@"host-window-scene-mismatch"];
    }
    if (!hostGeometryAvailable) {
        [failureReasons addObject:@"host-geometry-unavailable"];
    }
    if (!hostVisibleGeometry && !restoringOffscreenGeometry) {
        [failureReasons addObject:@"host-visible-geometry-unavailable"];
    }
    if (!hostLayerVisible) {
        [failureReasons addObject:@"host-layer-not-visible"];
    }
    if (!clientSurfaceEvidenceAvailable) {
        [failureReasons addObject:@"client-surface-evidence-unavailable"];
    } else if (directNativeSceneViewHost &&
               !directRemoteSurfaceContractVerified) {
        [failureReasons addObject:
            @"controller-owned-remote-layer-contract-unverified"];
    } else if (!clientSurfaceLive) {
        [failureReasons addObject:@"client-surface-not-live"];
    }

    return @{
        @"available": @(session != nil && overlayWindow != nil &&
            shellHost != nil),
        @"evaluatedOnMainThread": @YES,
        @"sessionIdentifier": session.sessionIdentifier ?: @"",
        @"sessionPhase": session == nil ? @(-1) : @(session.phase),
        @"sessionPhaseReady": @(sessionPhaseReady),
        @"directNativeSceneViewHost": @(directNativeSceneViewHost),
        @"controllerOwnedNativeSceneViewHost": @(
            controllerOwnedNativeSceneViewHost),
        @"controllerOwnedDualCanvasEvidenceOnly": @(
            controllerOwnedDualCanvasEvidenceOnly),
        @"remoteSurfaceRevealAllowed": @(
            remoteSurfaceRevealAllowed),
        @"sceneSurfaceContainer": @(sceneSurfaceContainer),
        @"containerMatchesPresentationView": @(
            containerMatchesPresentationView),
        @"containedPresentationViewToken":
            MFSmallWindowSurfaceObjectToken(containedPresentationView),
        @"dualCanvasObjectsAvailable": @(dualCanvasObjectsAvailable),
        @"nativeContentBelongsToControllerRoot": @(
            nativeContentBelongsToControllerRoot),
        @"controllerOwnerIdentityVerified": @(
            controllerOwnerIdentityVerified),
        @"expectedSceneViewControllerClass":
            expectedSceneViewController == nil ? @"" :
                NSStringFromClass([expectedSceneViewController class]),
        @"expectedSceneViewControllerToken":
            MFSmallWindowSurfaceObjectToken(expectedSceneViewController),
        @"expectedControllerRootViewToken":
            MFSmallWindowSurfaceObjectToken(expectedControllerRootView),
        @"expectedControllerRootViewClass":
            expectedControllerRootView == nil ? @"" :
                NSStringFromClass(expectedControllerRootView.class),
        @"controllerRootFrame": expectedControllerRootView == nil ? @"" :
            NSStringFromCGRect(expectedControllerRootView.frame),
        @"controllerRootBounds": expectedControllerRootView == nil ? @"" :
            NSStringFromCGRect(expectedControllerRootView.bounds),
        @"controllerRootCenter": expectedControllerRootView == nil ? @"" :
            NSStringFromCGPoint(expectedControllerRootView.center),
        @"controllerRootTransform": expectedControllerRootView == nil ? @"" :
            NSStringFromCGAffineTransform(
                expectedControllerRootView.transform),
        @"controllerRootWindowToken":
            MFSmallWindowSurfaceObjectToken(controllerRootWindow),
        @"nativeContentViewToken":
            MFSmallWindowSurfaceObjectToken(expectedNativeContentView),
        @"nativeContentViewClass": expectedNativeContentView == nil ? @"" :
            NSStringFromClass(expectedNativeContentView.class),
        @"nativeContentFrame": expectedNativeContentView == nil ? @"" :
            NSStringFromCGRect(expectedNativeContentView.frame),
        @"nativeContentBounds": expectedNativeContentView == nil ? @"" :
            NSStringFromCGRect(expectedNativeContentView.bounds),
        @"nativeContentCenter": expectedNativeContentView == nil ? @"" :
            NSStringFromCGPoint(expectedNativeContentView.center),
        @"nativeContentTransform": expectedNativeContentView == nil ? @"" :
            NSStringFromCGAffineTransform(
                expectedNativeContentView.transform),
        @"nativeContentWindowToken":
            MFSmallWindowSurfaceObjectToken(nativeContentWindow),
        @"nativeContentFrameInControllerRoot":
            CGRectIsNull(nativeContentFrameInControllerRoot) ? @"" :
                NSStringFromCGRect(nativeContentFrameInControllerRoot),
        @"nativeContentFrameInOverlay":
            CGRectIsNull(nativeContentFrameInOverlay) ? @"" :
                NSStringFromCGRect(nativeContentFrameInOverlay),
        @"ownerBindingValid": @(ownerBindingValid),
        @"heuristicClientSurfaceLive": @(heuristicClientSurfaceLive),
        @"directRemoteSurfaceContractVerified": @(
            directRemoteSurfaceContractVerified),
        @"concreteRemoteLayerEvidence": @(
            concreteRemoteLayerEvidence),
        @"nativeRootLayerHasConcreteRemoteContent": @(
            nativeRootLayerHasConcreteRemoteContent),
        @"nativeContentSurfaceEvidence":
            nativeContentSurfaceEvidence ?: @{},
        @"nativeContentSurfaceEvidenceAvailable": @(
            nativeContentSurfaceEvidenceAvailable),
        @"expectedPresenterClass": expectedPresenter == nil ? @"" :
            NSStringFromClass([expectedPresenter class]),
        @"expectedPresenterToken": MFSmallWindowSurfaceObjectToken(expectedPresenter),
        @"expectedHostToken": MFSmallWindowSurfaceObjectToken(expectedHost),
        @"presenterPresentationViewToken":
            MFSmallWindowSurfaceObjectToken(presenterPresentationView),
        @"shellHostToken": MFSmallWindowSurfaceObjectToken(shellHost),
        @"expectedWindowToken": MFSmallWindowSurfaceObjectToken(overlayWindow),
        @"hostWindowToken": MFSmallWindowSurfaceObjectToken(hostWindow),
        @"expectedSuperviewToken": MFSmallWindowSurfaceObjectToken(expectedSuperview),
        @"hostSuperviewToken": MFSmallWindowSurfaceObjectToken(hostSuperview),
        @"shellToken": MFSmallWindowSurfaceObjectToken(self.shellView),
        @"presentationViewGetterABIAvailable":
            @(presentationViewABIAvailable),
        @"presentationViewReadSucceeded":
            @(presentationViewReadSucceeded),
        @"presentationViewReadExceptionName":
            presentationViewExceptionName ?: @"",
        @"presentationViewReadExceptionReason":
            presentationViewExceptionReason ?: @"",
        @"expectedHostMatchesPresentationView":
            @(expectedHostMatchesPresentationView),
        @"shellHostMatchesExpectedHost": @(shellHostMatchesExpectedHost),
        @"hostAttachedToShell": @(hostAttachedToShell),
        @"hostWindowMatchesOverlay": @(hostWindowMatchesOverlay),
        @"hostWindowSceneMatchesOverlay": @(overlaySceneMatchesHostScene),
        @"hostVisibleGeometry": @(hostVisibleGeometry),
        @"hostGeometryAvailable": @(hostGeometryAvailable),
        @"restoringOffscreenGeometry": @(restoringOffscreenGeometry),
        @"hostFrame": shellHost == nil ? @"" :
            NSStringFromCGRect(shellHost.frame),
        @"hostBounds": shellHost == nil ? @"" :
            NSStringFromCGRect(shellHost.bounds),
        @"hostFrameInOverlayWindow": CGRectIsNull(hostFrameInWindow) ? @"" :
            NSStringFromCGRect(hostFrameInWindow),
        @"hostHidden": @(shellHost == nil ? YES : shellHost.hidden),
        @"hostAlpha": @(shellHost == nil ? -1.0 : shellHost.alpha),
        @"hostLayerVisible": @(hostLayerVisible),
        @"hostLayerToken": MFSmallWindowSurfaceObjectToken(hostLayer),
        @"hostLayerClass": hostLayer == nil ? @"" :
            NSStringFromClass(hostLayer.class),
        @"hostLayerSublayerCount": @(hostLayer.sublayers.count),
        @"hostLayerContentsAvailable": @(hostLayer.contents != nil),
        @"hostPresentationLayerToken":
            MFSmallWindowSurfaceObjectToken(hostPresentationLayer),
        @"hostPresentationLayerAvailable": @(hostPresentationLayer != nil),
        @"hostPresentationLayerFrame": hostPresentationLayer == nil ? @"" :
            NSStringFromCGRect(hostPresentationLayer.frame),
        @"hostPresentationLayerOpacity": hostPresentationLayer == nil ?
            @(-1) : @(hostPresentationLayer.opacity),
        @"hostLayerTree": hostLayer == nil ? @{} :
            MFSmallWindowSurfaceLayerSnapshot(hostLayer, 3),
        @"clientSurfaceEvidence": effectiveSurfaceEvidence,
        @"structuralBindingValid": @(structuralBindingValid),
        @"clientSurfaceEvidenceAvailable":
            @(clientSurfaceEvidenceAvailable),
        @"clientSurfaceLive": @(clientSurfaceLive),
        @"prioritizedPresenterEvidenceAvailable":
            @(prioritizedPresenterEvidenceAvailable),
        @"prioritizedPresenterMatches": @(prioritizedPresenterMatches),
        @"degradedEvidence": @(degradedEvidence),
        @"liveSurfaceBindingValid": @(liveSurfaceBindingValid),
        @"failureReasons": [failureReasons copy],
        @"sessionSceneToken": sessionDiagnostics[@"sceneToken"] ?: @"",
        @"sessionHandleToken": sessionDiagnostics[@"handleToken"] ?: @""
    };
}

- (BOOL)hasLiveSurfaceBindingForSession:
            (id<MFHostedSceneSession>)session
                              diagnostics:
            (NSDictionary<NSString *, id> * _Nullable * _Nullable)diagnostics {
    NSDictionary<NSString *, id> *snapshot =
        [self surfaceBindingSnapshotForSession:session];
    if (diagnostics != NULL) {
        *diagnostics = snapshot;
    }
    return [snapshot[@"liveSurfaceBindingValid"] boolValue];
}

- (BOOL)hasRecoverableFrozenSurfaceBindingForSession:
            (id<MFHostedSceneSession>)session
                              diagnostics:
            (NSDictionary<NSString *, id> * _Nullable * _Nullable)diagnostics {
    NSDictionary<NSString *, id> *snapshot =
        [self surfaceBindingSnapshotForSession:session];
    NSDictionary<NSString *, id> *clientEvidence =
        [snapshot[@"clientSurfaceEvidence"] isKindOfClass:NSDictionary.class] ?
            snapshot[@"clientSurfaceEvidence"] : @{};
    BOOL valid = self.clientSurfaceFrozen &&
        [snapshot[@"sessionPhaseReady"] boolValue] &&
        [snapshot[@"expectedHostMatchesPresentationView"] boolValue] &&
        [snapshot[@"shellHostMatchesExpectedHost"] boolValue] &&
        [snapshot[@"hostAttachedToShell"] boolValue] &&
        [snapshot[@"hostWindowMatchesOverlay"] boolValue] &&
        [snapshot[@"hostWindowSceneMatchesOverlay"] boolValue] &&
        [snapshot[@"clientSurfaceEvidenceAvailable"] boolValue] &&
        [clientEvidence[@"live"] boolValue];
    NSMutableDictionary<NSString *, id> *annotated =
        [snapshot mutableCopy] ?: [NSMutableDictionary dictionary];
    annotated[@"recoverableFrozenSurfaceBindingValid"] = @(valid);
    annotated[@"intentionallyHiddenBehindSnapshot"] = @(
        self.clientSurfaceFrozen);
    if (diagnostics != NULL) {
        *diagnostics = [annotated copy];
    }
    return valid;
}

- (NSDictionary<NSString *, id> *)diagnosticSnapshot {
    UIWindowScene *windowScene = self.overlayWindow.windowScene ?:
        MFMainSpringBoardWindowScene();
    UIView *hostView = self.hostView;
    MFSmallWindowShellPresentationMode mode = self.presentationMode;
    MFSmallWindowShellInputContract contract = self.inputContract;
    if (windowScene == nil) {
        return @{
            @"available": @NO,
            @"presentationMode": MFSmallWindowPresentationModeName(mode),
            @"presentationModeValue": @(mode),
            @"inputContract": MFSmallWindowInputContractName(contract),
            @"inputContractValue": @(contract),
            @"sceneWindowCountBeforeAttach": @(self.sceneWindowCountBeforeAttach)
        };
    }
    NSDictionary<NSString *, id> *miniSystemInput =
        self.miniSystemGestureRecognizer == nil ? @{} :
        [self.miniSystemGestureRecognizer diagnosticSnapshot];
    BOOL miniSystemOwnerArmed =
        self.miniSystemGestureRecognizer != nil &&
        [self.miniSystemGestureRecognizer
            isArmedForTargetIdentity:self.miniSystemTargetIdentity ?: @""
                           generation:self.miniSystemTargetGeneration];
    BOOL hostInteractionEnabled = hostView != nil &&
        hostView.userInteractionEnabled;
    BOOL inputContractSatisfied = self.inputContractSatisfied;
    CGFloat miniRoleScale = self.presentationGeometry.valid
        ? self.presentationGeometry.miniRoleScale
        : MFSmallWindowCompactScale;
    return @{
        @"available": @YES,
        @"sceneClass": NSStringFromClass(windowScene.class),
        @"sceneBounds": NSStringFromCGRect(windowScene.coordinateSpace.bounds),
        @"sceneWindowCountBeforeAttach": @(self.sceneWindowCountBeforeAttach),
        @"sceneWindowCount": @(windowScene.windows.count),
        @"overlayAttached": @(self.overlayWindow != nil),
        @"overlayToken": MFSmallWindowSurfaceObjectToken(self.overlayWindow),
        @"overlayHidden": @(self.overlayWindow == nil ? YES :
            self.overlayWindow.hidden),
        @"overlayAlpha": @(self.overlayWindow == nil ? -1.0 :
            self.overlayWindow.alpha),
        @"overlayInteractionEnabled": @(
            self.overlayWindow != nil &&
            self.overlayWindow.userInteractionEnabled),
        @"systemSwitcherVisuallyOccluded": @(
            self.systemSwitcherVisuallyOccluded),
        @"manualClosePolicy": @"immediate-scene-background",
        @"systemSwitcherOcclusionApplied": @(
            self.systemSwitcherVisuallyOccluded &&
            self.overlayWindow != nil && !self.overlayWindow.hidden &&
            self.overlayWindow.alpha <= 0.01 &&
            !self.overlayWindow.userInteractionEnabled),
        @"overlayFrame": self.overlayWindow == nil ? @"" :
            NSStringFromCGRect(self.overlayWindow.frame),
        @"overlayLevel": @(self.overlayWindow.windowLevel),
        @"overlayKey": @(self.overlayWindow.isKeyWindow),
        @"presentationMode": MFSmallWindowPresentationModeName(mode),
        @"presentationModeValue": @(mode),
        @"inputContract": MFSmallWindowInputContractName(contract),
        @"inputContractValue": @(contract),
        @"inputContractSatisfied": @(inputContractSatisfied),
        @"outsideTouchPassthrough": @YES,
        @"outsideTapClosesLightweight": @NO,
        @"whiteBarDoubleTapClosesLightweight": @YES,
        @"whiteBarDoubleTapArmed": @(
            self.lightweightSystemGestureRecognizer != nil &&
            [self.lightweightSystemGestureRecognizer isArmedForTargetIdentity:self.lightweightSystemTargetIdentity ?: @"" generation:self.lightweightSystemTargetGeneration]
        ),
        @"whiteBarDoubleTapHitFrame": NSStringFromCGRect(
            [self bottomIndicatorDoubleTapHitFrame]),
        @"interactionModel": @"flyme-main-window/top-edge-move/bottom-corner-proportional-resize/white-indicator-double-tap-close-keepalive/up-mini-left-or-right/down-fullscreen/mini-system-global-single-owner/single-tap-main/cross-midline-switch-side/outward-edge-hide/up-close-keepalive/edge-capsule-restore-mini",
        @"lastInteraction": self.lastInteraction ?: @"",
        @"shellFrame": self.shellView == nil ? @"" :
            NSStringFromCGRect(self.shellView.frame),
        @"shellCenter": self.shellView == nil ? @"" :
            NSStringFromCGPoint(self.shellView.center),
        @"presentationScale": @(self.currentScale),
        @"effectivePresentationScale": @(
            (self.compact || self.edgeHidden)
                ? miniRoleScale : self.currentScale),
        @"lightweightMinimumScale": @(MFSmallWindowMinimumScale),
        @"miniScale": @(miniRoleScale),
        @"lightweightMiniScaleGap": @(
            MFSmallWindowMinimumScale - miniRoleScale),
        @"geometryStorageScope": @"global",
        @"geometryBundleIdentifier": self.geometryBundleIdentifier ?: @"",
        @"targetOrientationPolicy": self.targetOrientationPolicy ?: @{},
        @"targetNativeContentSize": NSStringFromCGSize(
            self.targetContentSize),
        @"targetNativeHostSize": hostView == nil ? @"" :
            NSStringFromCGSize(hostView.bounds.size),
        @"unifiedPresentationGeometry": @{
            @"valid": @(self.presentationGeometry.valid),
            @"displayLandscape": @(
                self.presentationGeometry.displayLandscape),
            @"targetLandscape": @(
                self.presentationGeometry.targetLandscape),
            @"nativeToCardScale": @(
                self.presentationGeometry.nativeToCardScale),
            @"availableSlotFrame": NSStringFromCGRect(CGRectMake(
                self.presentationGeometry.availableSlotFrame.x,
                self.presentationGeometry.availableSlotFrame.y,
                self.presentationGeometry.availableSlotFrame.width,
                self.presentationGeometry.availableSlotFrame.height)),
            @"contentVisualFrame": NSStringFromCGRect(CGRectMake(
                self.presentationGeometry.contentVisualFrame.x,
                self.presentationGeometry.contentVisualFrame.y,
                self.presentationGeometry.contentVisualFrame.width,
                self.presentationGeometry.contentVisualFrame.height)),
            @"shellVisualFrame": NSStringFromCGRect(CGRectMake(
                self.presentationGeometry.shellVisualFrame.x,
                self.presentationGeometry.shellVisualFrame.y,
                self.presentationGeometry.shellVisualFrame.width,
                self.presentationGeometry.shellVisualFrame.height))
        },
        @"clientSurfaceTransform": hostView == nil ? @"" :
            NSStringFromCGAffineTransform(hostView.transform),
        @"clientSurfaceRotationApplied": @NO,
        @"portraitLandscapeCardActive": @(
            self.portraitLandscapeCardActive),
        @"displayCoordinateMapping":
            self.displayCoordinateMappingDetails ?: @{},
        @"landscapeWorkspaceActive": @(self.landscapeWorkspaceActive),
        @"landscapeWorkspaceOrientation": @(
            self.landscapeWorkspaceOrientation),
        @"landscapeDisplayBounds": NSStringFromCGRect(
            self.landscapeDisplayBounds),
        @"landscapeLauncherRailFrame":
            self.presentationGeometry.valid &&
                self.presentationGeometry.displayLandscape ? NSStringFromCGRect(
                CGRectMake(
                    self.presentationGeometry.launcherRailFrame.x,
                    self.presentationGeometry.launcherRailFrame.y,
                    self.presentationGeometry.launcherRailFrame.width,
                    self.presentationGeometry.launcherRailFrame.height)) : @"",
        @"landscapeShellSlotFrame":
            self.presentationGeometry.valid &&
                self.presentationGeometry.displayLandscape ? NSStringFromCGRect(
                CGRectMake(
                    self.presentationGeometry.availableSlotFrame.x,
                    self.presentationGeometry.availableSlotFrame.y,
                    self.presentationGeometry.availableSlotFrame.width,
                    self.presentationGeometry.availableSlotFrame.height)) : @"",
        @"edgeHidden": @(self.edgeHidden),
        @"compact": @(self.compact),
        @"visibleGestureChrome": @(
            self.bottomIndicatorView != nil &&
            !self.bottomIndicatorView.hidden
        ),
        @"bottomIndicatorVisible": @(
            self.bottomIndicatorView != nil &&
            !self.bottomIndicatorView.hidden
        ),
        @"bottomIndicatorFrame": self.bottomIndicatorView == nil ? @"" :
            NSStringFromCGRect(self.bottomIndicatorView.frame),
        @"quickSessionDockAttached": @(self.quickSessionDockView != nil),
        @"quickSessionDockVisible": @(
            self.quickSessionDockView != nil &&
            !self.quickSessionDockView.hidden),
        @"quickSessionDockFrame": self.quickSessionDockView == nil ? @"" :
            NSStringFromCGRect(self.quickSessionDockView.frame),
        @"quickSessionDockRenderableItemCount": @(
            self.quickSessionDockView.renderableItemCount),
        @"quickSessionDockSelectionPending": @(
            self.quickSessionDockView.selectionRequestPending),
        @"quickSessionDockTransitionActive": @(
            self.quickSessionDockTransitionActive),
        @"edgeHiddenUsesIndependentControl": @YES,
        @"edgeHiddenControlVisible": @(
            self.edgeHiddenControl != nil &&
            !self.edgeHiddenControl.hidden
        ),
        @"edgeHiddenControlFrame": self.edgeHiddenControl == nil ? @"" :
            NSStringFromCGRect(self.edgeHiddenControl.frame),
        @"edgeHiddenCapsuleAlpha": self.edgeHiddenCapsuleView == nil ?
            @(-1.0) : @(CGColorGetAlpha(
                self.edgeHiddenCapsuleView.backgroundColor.CGColor
            )),
        @"lightweightTopMoveEnabled": @(!self.compact &&
            !self.edgeHidden && !self.clientSurfaceFrozen),
        @"lightweightCornerResizeEnabled": @(!self.compact &&
            !self.edgeHidden && !self.clientSurfaceFrozen),
        @"miniUsesIndependentInputWindow": @NO,
        @"miniInputWindowAttached": @NO,
        @"miniInputWindowVisible": @NO,
        @"miniInputWindowLevel": @0,
        @"miniInputWindowKey": @NO,
        @"miniInputWindowAboveVisualShell": @NO,
        @"miniShieldVisible": @NO,
        @"miniShieldInteractive": @NO,
        @"miniShieldTopmost": @NO,
        @"miniShieldOwnsCenterHit": @NO,
        @"miniShieldFrame": @"",
        @"miniUsesSystemGlobalInputOwner": @YES,
        @"miniSystemInputOwnerArmed": @(miniSystemOwnerArmed),
        @"miniSystemTargetIdentity":
            self.miniSystemTargetIdentity ?: @"",
        @"miniSystemTargetGeneration":
            @(self.miniSystemTargetGeneration),
        @"miniSystemVisualFrame": NSStringFromCGRect(
            [self currentMiniVisualFrame]),
        @"miniSystemRegistration":
            self.miniSystemRegistrationDetails ?: @{},
        @"miniSystemRecognizer": miniSystemInput,
        @"miniContentInteractionBlocked": @(
            contract == MFSmallWindowShellInputContractMiniShield &&
            inputContractSatisfied),
        @"miniDockSide": self.compactOnLeft ? @"left" : @"right",
        @"hostRevealed": @(self.hostRevealed),
        @"clientSurfaceFrozen": @(self.clientSurfaceFrozen),
        @"frozenSnapshotAttached": @(self.frozenSnapshotView.superview != nil),
        @"defersInitialRevealUntilClientLayer": @(
            self.defersInitialRevealUntilClientLayer
        ),
        @"topInteractionFrame": self.topInteractionView == nil ? @"" :
            NSStringFromCGRect(self.topInteractionView.frame),
        @"bottomInteractionFrame": self.bottomInteractionView == nil ? @"" :
            NSStringFromCGRect(self.bottomInteractionView.frame),
        @"bottomLeftResizeInteractionFrame":
            self.bottomLeftResizeInteractionView == nil ? @"" :
            NSStringFromCGRect(CGRectUnion(
                self.bottomLeftResizeInteractionView.frame,
                self.bottomLeftResizeHorizontalInteractionView.frame)),
        @"bottomLeftResizeVerticalFrame":
            self.bottomLeftResizeInteractionView == nil ? @"" :
            NSStringFromCGRect(self.bottomLeftResizeInteractionView.frame),
        @"bottomLeftResizeHorizontalFrame":
            self.bottomLeftResizeHorizontalInteractionView == nil ? @"" :
            NSStringFromCGRect(
                self.bottomLeftResizeHorizontalInteractionView.frame),
        @"bottomRightResizeInteractionFrame":
            self.bottomRightResizeInteractionView == nil ? @"" :
            NSStringFromCGRect(CGRectUnion(
                self.bottomRightResizeInteractionView.frame,
                self.bottomRightResizeHorizontalInteractionView.frame)),
        @"bottomRightResizeVerticalFrame":
            self.bottomRightResizeInteractionView == nil ? @"" :
            NSStringFromCGRect(self.bottomRightResizeInteractionView.frame),
        @"bottomRightResizeHorizontalFrame":
            self.bottomRightResizeHorizontalInteractionView == nil ? @"" :
            NSStringFromCGRect(
                self.bottomRightResizeHorizontalInteractionView.frame),
        @"contentCardFrame": self.contentCardView == nil ? @"" :
            NSStringFromCGRect(self.contentCardView.frame),
        @"hostClass": hostView == nil ? @"" : NSStringFromClass(hostView.class),
        @"hostSubviewClasses": MFSmallWindowSurfaceSubviewClassNames(hostView),
        @"hostFrame": hostView == nil ? @"" : NSStringFromCGRect(hostView.frame),
        @"hostBounds": hostView == nil ? @"" : NSStringFromCGRect(hostView.bounds),
        @"hostWindowAttached": @(hostView.window != nil),
        @"hostTransform": hostView == nil ? @"" :
            NSStringFromCGAffineTransform(hostView.transform),
        @"hostAlpha": @(hostView == nil ? -1.0 : hostView.alpha),
        @"hostHidden": @(hostView == nil ? YES : hostView.hidden),
        @"hostUserInteractionEnabled": @(hostInteractionEnabled),
        @"hostLayerTree": hostView == nil ? @{} :
            MFSmallWindowSurfaceLayerSnapshot(hostView.layer, 2),
        @"contentCardLayerTree": self.contentCardView == nil ? @{} :
            MFSmallWindowSurfaceLayerSnapshot(self.contentCardView.layer, 1),
        @"shellLayerTree": self.shellView == nil ? @{} :
            MFSmallWindowSurfaceLayerSnapshot(self.shellView.layer, 1)
    };
}

@end
