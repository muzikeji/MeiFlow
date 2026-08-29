#import "MFSmallWindowShellPresenter.h"

#import <objc/message.h>
#import <objc/runtime.h>
#import <QuartzCore/QuartzCore.h>
#include <math.h>

#import "MFHostedSceneSession.h"
#import "MFKeyboardCarrierController.h"
#import "MFPassThroughWindow.h"
#import "MFSceneSurfaceContainerView.h"
#import "MFSmallWindowEnvironment.h"
#import "MFSmallWindowDisplayCoordinateMapper.h"
#import "MFSmallWindowInstalledOrientationPolicy.h"
#import "MFSmallWindowInteractionGeometry.h"
#import "MFSmallWindowLandscapeWorkspaceGeometry.h"
#import "MFSmallWindowLightweightGeometry.h"
#import "MFSmallWindowNativeLandscapeGeometry.h"
#import "MFSmallWindowPresentationGeometry.h"
#import "MFSmallWindowOrientationGeometry.h"
#import "MFSmallWindowRequest.h"
#import "MFSystemMiniGestureRecognizer.h"
#import "QuickReply/MFQuickSessionDockView.h"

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
static CGFloat const MFSmallWindowEdgeHandleHitWidth = 44.0;
static CGFloat const MFSmallWindowEdgeHandleHitHeight = 80.0;
static CGFloat const MFSmallWindowEdgeCapsuleWidth = 24.0;
static CGFloat const MFSmallWindowEdgeCapsuleHeight = 60.0;
static CGFloat const MFSmallWindowLightweightTransitionThreshold = 44.0;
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

@end

static NSArray<NSString *> *MFSubviewClassNames(UIView *view) {
    if (view == nil) {
        return @[];
    }
    NSMutableArray<NSString *> *classNames = [NSMutableArray array];
    for (UIView *subview in view.subviews) {
        if (classNames.count >= 8) {
            break;
        }
        [classNames addObject:NSStringFromClass(subview.class)];
    }
    return [classNames copy];
}

static NSString *MFShellObjectToken(id object) {
    return object == nil ? @"" :
        [NSString stringWithFormat:@"%p", (__bridge void *)object];
}

static NSDictionary<NSString *, id> *MFShellLayerSnapshot(CALayer *layer,
                                                           NSUInteger depth) {
    if (layer == nil) {
        return @{};
    }
    CALayer *presentationLayer = layer.presentationLayer;
    NSMutableDictionary<NSString *, id> *snapshot = [@{
        @"class": NSStringFromClass(layer.class),
        @"token": MFShellObjectToken(layer),
        @"frame": NSStringFromCGRect(layer.frame),
        @"bounds": NSStringFromCGRect(layer.bounds),
        @"position": NSStringFromCGPoint(layer.position),
        @"opacity": @(layer.opacity),
        @"hidden": @(layer.hidden),
        @"contentsAvailable": @(layer.contents != nil),
        @"sublayerCount": @(layer.sublayers.count),
        @"delegateClass": layer.delegate == nil ? @"" :
            NSStringFromClass([layer.delegate class]),
        @"presentationToken": MFShellObjectToken(presentationLayer),
        @"presentationFrame": presentationLayer == nil ? @"" :
            NSStringFromCGRect(presentationLayer.frame),
        @"presentationOpacity": presentationLayer == nil ? @(-1) :
            @(presentationLayer.opacity),
        @"presentationHidden": presentationLayer == nil ? @NO :
            @(presentationLayer.hidden),
        @"presentationContentsAvailable": presentationLayer == nil ? @NO :
            @(presentationLayer.contents != nil)
    } mutableCopy];
    if (depth > 0) {
        NSMutableArray<NSDictionary<NSString *, id> *> *children =
            [NSMutableArray array];
        for (CALayer *child in layer.sublayers) {
            if (children.count >= 6) {
                break;
            }
            [children addObject:MFShellLayerSnapshot(child, depth - 1)];
        }
        snapshot[@"sublayers"] = [children copy];
    }
    return [snapshot copy];
}

static BOOL MFShellHasExactObjectGetter(id object, SEL selector) {
    if (object == nil || selector == NULL) {
        return NO;
    }
    Method method = class_getInstanceMethod([object class], selector);
    if (method == NULL) {
        return NO;
    }
    const char *types = method_getTypeEncoding(method);
    return types != NULL && strcmp(types, "@16@0:8") == 0;
}

static UIView *MFShellReadPresentationView(id presenter,
                                           BOOL *abiAvailable,
                                           BOOL *readSucceeded,
                                           NSString **exceptionName,
                                           NSString **exceptionReason) {
    SEL selector = NSSelectorFromString(@"presentationView");
    BOOL abiMatches = MFShellHasExactObjectGetter(presenter, selector);
    if (abiAvailable != NULL) {
        *abiAvailable = abiMatches;
    }
    if (readSucceeded != NULL) {
        *readSucceeded = NO;
    }
    if (!abiMatches) {
        return nil;
    }
    @try {
        id (*sendObject)(id, SEL) = (void *)objc_msgSend;
        id value = sendObject(presenter, selector);
        if (readSucceeded != NULL) {
            *readSucceeded = [value isKindOfClass:UIView.class];
        }
        return [value isKindOfClass:UIView.class] ? value : nil;
    } @catch (NSException *exception) {
        if (exceptionName != NULL) {
            *exceptionName = exception.name ?: @"";
        }
        if (exceptionReason != NULL) {
            *exceptionReason = exception.reason ?: @"";
        }
        return nil;
    }
}

static BOOL MFShellViewHasVisibleGeometry(UIView *view, UIWindow *window,
                                          CGRect *frameInWindowOut) {
    if (frameInWindowOut != NULL) {
        *frameInWindowOut = CGRectNull;
    }
    if (view == nil || window == nil || view.window != window ||
        CGRectIsEmpty(view.bounds) || CGRectIsNull(view.bounds) ||
        CGRectIsInfinite(view.bounds)) {
        return NO;
    }
    CGRect frameInWindow = [view convertRect:view.bounds toView:window];
    if (frameInWindowOut != NULL) {
        *frameInWindowOut = frameInWindow;
    }
    if (CGRectIsEmpty(frameInWindow) || CGRectIsNull(frameInWindow) ||
        CGRectIsInfinite(frameInWindow)) {
        return NO;
    }
    CGRect intersection = CGRectIntersection(frameInWindow, window.bounds);
    return !CGRectIsEmpty(intersection) && !CGRectIsNull(intersection);
}

static BOOL MFShellClassDescribesClientSurface(Class candidateClass) {
    if (candidateClass == Nil) {
        return NO;
    }
    NSString *name = NSStringFromClass(candidateClass);
    for (NSString *fragment in @[
            @"Remote", @"Scene", @"LayerHost", @"Context", @"IOSurface"
        ]) {
        if ([name rangeOfString:fragment
                        options:NSCaseInsensitiveSearch].location != NSNotFound) {
            return YES;
        }
    }
    return NO;
}

static NSDictionary<NSString *, id> *MFShellClientSurfaceEvidence(
    UIView *hostView
) {
    if (hostView == nil) {
        return @{
            @"available": @NO,
            @"live": @NO,
            @"reason": @"host-view-unavailable"
        };
    }

    static NSUInteger const maximumViews = 64;
    static NSUInteger const maximumLayers = 128;
    NSMutableArray<UIView *> *pendingViews =
        [NSMutableArray arrayWithArray:hostView.subviews ?: @[]];
    NSMutableArray<CALayer *> *pendingLayers =
        [NSMutableArray arrayWithArray:hostView.layer.sublayers ?: @[]];
    NSMutableArray<NSString *> *candidateViewClasses = [NSMutableArray array];
    NSMutableArray<NSString *> *candidateLayerClasses = [NSMutableArray array];
    NSUInteger viewCount = 0;
    NSUInteger visibleViewCount = 0;
    NSUInteger layerCount = 0;
    NSUInteger visibleLayerCount = 0;
    NSUInteger visibleCandidateCount = 0;
    NSUInteger visibleCandidateViewCount = 0;
    NSUInteger visibleCandidateLayerCount = 0;
    NSUInteger visibleContentsLayerCount = 0;
    BOOL viewTraversalTruncated = NO;
    BOOL layerTraversalTruncated = NO;

    while (pendingViews.count > 0) {
        if (viewCount >= maximumViews) {
            viewTraversalTruncated = YES;
            break;
        }
        UIView *view = pendingViews.firstObject;
        [pendingViews removeObjectAtIndex:0];
        viewCount += 1;
        BOOL visible = !view.hidden && view.alpha > 0.01 &&
            !CGRectIsEmpty(view.bounds) && !CGRectIsNull(view.bounds) &&
            !CGRectIsInfinite(view.bounds);
        if (visible) {
            visibleViewCount += 1;
        }
        if (MFShellClassDescribesClientSurface(view.class)) {
            if (candidateViewClasses.count < 12) {
                [candidateViewClasses addObject:NSStringFromClass(view.class)];
            }
            if (visible) {
                visibleCandidateCount += 1;
                visibleCandidateViewCount += 1;
            }
        }
        [pendingViews addObjectsFromArray:view.subviews ?: @[]];
    }

    while (pendingLayers.count > 0) {
        if (layerCount >= maximumLayers) {
            layerTraversalTruncated = YES;
            break;
        }
        CALayer *layer = pendingLayers.firstObject;
        [pendingLayers removeObjectAtIndex:0];
        layerCount += 1;
        BOOL visible = !layer.hidden && layer.opacity > 0.01 &&
            !CGRectIsEmpty(layer.bounds) && !CGRectIsNull(layer.bounds) &&
            !CGRectIsInfinite(layer.bounds);
        if (visible) {
            visibleLayerCount += 1;
        }
        if (visible && layer.contents != nil) {
            visibleContentsLayerCount += 1;
        }
        if (MFShellClassDescribesClientSurface(layer.class)) {
            if (candidateLayerClasses.count < 12) {
                [candidateLayerClasses addObject:NSStringFromClass(layer.class)];
            }
            if (visible) {
                visibleCandidateCount += 1;
                visibleCandidateLayerCount += 1;
            }
        }
        [pendingLayers addObjectsFromArray:layer.sublayers ?: @[]];
    }

    BOOL available = hostView.layer != nil &&
        (viewCount > 0 || layerCount > 0);
    BOOL live = available &&
        (visibleCandidateCount > 0 || visibleContentsLayerCount > 0);
    return @{
        @"available": @(available),
        @"live": @(live),
        @"descendantViewCount": @(viewCount),
        @"visibleDescendantViewCount": @(visibleViewCount),
        @"descendantLayerCount": @(layerCount),
        @"visibleDescendantLayerCount": @(visibleLayerCount),
        @"visibleClientCandidateCount": @(visibleCandidateCount),
        @"visibleClientCandidateViewCount": @(
            visibleCandidateViewCount),
        @"visibleClientCandidateLayerCount": @(
            visibleCandidateLayerCount),
        @"visibleContentsLayerCount": @(visibleContentsLayerCount),
        @"candidateViewClasses": [candidateViewClasses copy],
        @"candidateLayerClasses": [candidateLayerClasses copy],
        @"viewTraversalTruncated": @(viewTraversalTruncated),
        @"layerTraversalTruncated": @(layerTraversalTruncated),
        @"evidenceSource":
            @"public-view-layer-hierarchy-and-visible-nonempty-client-candidates"
    };
}

@interface MFSmallWindowShellPresenter () <UIGestureRecognizerDelegate>

@property (nonatomic, strong, nullable) MFPassThroughWindow *overlayWindow;
@property (nonatomic, strong, nullable) UIView *shellView;
@property (nonatomic, strong, nullable) UIView *contentCardView;
@property (nonatomic, strong, nullable) UIView *bottomIndicatorView;
@property (nonatomic, strong, nullable) MFQuickSessionDockView
    *quickSessionDockView;
@property (nonatomic, copy, nullable) MFQuickSessionDockSnapshot
    *quickSessionDockSnapshot;
@property (nonatomic, strong, nullable) UITapGestureRecognizer
    *bottomIndicatorDoubleTapGesture;
@property (nonatomic, strong, nullable) UIView *topInteractionView;
@property (nonatomic, strong, nullable) UIView *bottomInteractionView;
@property (nonatomic, strong, nullable) UIView *bottomLeftResizeInteractionView;
@property (nonatomic, strong, nullable) UIView
    *bottomLeftResizeHorizontalInteractionView;
@property (nonatomic, strong, nullable) UIView *bottomRightResizeInteractionView;
@property (nonatomic, strong, nullable) UIView
    *bottomRightResizeHorizontalInteractionView;
@property (nonatomic, strong, nullable) UIPanGestureRecognizer *topDragGesture;
@property (nonatomic, strong, nullable) UIPanGestureRecognizer *bottomActionGesture;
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
@property (nonatomic, assign, readwrite) BOOL landscapeWorkspaceActive;
@property (nonatomic, assign) UIInterfaceOrientation
    landscapeWorkspaceOrientation;
@property (nonatomic, assign) CGRect landscapeDisplayBounds;
@property (nonatomic, assign) MFSmallWindowLandscapeWorkspaceGeometry
    landscapeWorkspaceGeometry;
@property (nonatomic, assign) MFSmallWindowPresentationGeometry
    presentationGeometry;
@property (nonatomic, assign) BOOL lastPublishedQuickDockVisibility;
@property (nonatomic, copy) NSDictionary<NSString *, id>
    *targetOrientationPolicy;
@property (nonatomic, assign) CGSize targetContentSize;
@property (nonatomic, assign) BOOL portraitLandscapeCardActive;
@property (nonatomic, copy) NSDictionary<NSString *, id>
    *displayCoordinateMappingDetails;
@property (nonatomic, assign) BOOL displayWorkspaceReflowInProgress;
@property (nonatomic, assign) BOOL displayWorkspaceReflowPending;
@property (nonatomic, assign) BOOL hiddenBootstrapDisplayReflowAuthorized;
@property (nonatomic, copy) NSString *displayWorkspaceEvidenceSignature;

- (CGPoint)compactCenterForLeft:(BOOL)left;
- (CGPoint)compactCenterForLeft:(BOOL)left preferredY:(CGFloat)preferredY;
- (CGPoint)clampedCompactDragCenter:(CGPoint)center;
- (CGFloat)defaultCompactCenterY;
- (void)reloadGlobalLightweightGeometry;
- (CGRect)bottomIndicatorDoubleTapLocalHitFrame;
- (CGRect)bottomIndicatorDoubleTapHitFrame;
- (BOOL)lightweightPanTransitionActive;
- (void)handleBottomIndicatorDoubleTap:(UITapGestureRecognizer *)gesture;
- (void)handleBottomCornerResize:(UIPanGestureRecognizer *)gesture;
- (void)applyWindowLevelForCurrentPresentationRole;
- (void)updateCompactInputControlFrame;
- (void)updateInputOwnership;
- (CGRect)currentMiniVisualFrame;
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
- (MFSmallWindowPresentationGeometry)currentPresentationGeometryForDisplayBounds:
    (CGRect)displayBounds nativeContentSize:(CGSize)nativeContentSize;
- (CGPoint)overlayPointForPhysicalPoint:(MFSmallWindowGeometryPoint)point;
- (CGFloat)physicalMiniCenterYRatio;

@end

@implementation MFSmallWindowShellPresenter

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
    NSString *miniCenterYComponent = usesPortraitLandscapeMiniProfile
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
    switch (self.presentationMode) {
        case MFSmallWindowShellPresentationModeLightweight:
            return MFSmallWindowShellInputContractLightweightClientAndShell;
        case MFSmallWindowShellPresentationModeMini:
            return MFSmallWindowShellInputContractMiniShield;
        case MFSmallWindowShellPresentationModeEdgeHidden:
            return MFSmallWindowShellInputContractEdgeCapsule;
        case MFSmallWindowShellPresentationModeTransition:
            return MFSmallWindowShellInputContractTransitionShield;
        case MFSmallWindowShellPresentationModeFrozenHandoff:
            return MFSmallWindowShellInputContractPassThrough;
        case MFSmallWindowShellPresentationModeDetached:
        case MFSmallWindowShellPresentationModeStaged:
            return MFSmallWindowShellInputContractNone;
    }
    return MFSmallWindowShellInputContractNone;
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
    BOOL bottomIndicatorDoubleTapArmed =
        self.bottomIndicatorDoubleTapGesture != nil &&
        self.bottomIndicatorDoubleTapGesture.enabled &&
        self.bottomIndicatorDoubleTapGesture.view ==
            self.overlayWindow.rootViewController.view &&
        self.bottomIndicatorDoubleTapGesture.numberOfTapsRequired == 2 &&
        self.bottomIndicatorDoubleTapGesture.numberOfTouchesRequired == 1;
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
    // Chrome ownership is authored in the shell's untransformed local space.
    // In a landscape workspace the display-basis transform maps this local
    // trailing band to the physical right side of a portrait card.  Mixing a
    // transformed window rect with shell.frame made the valid band appear
    // empty and rejected the entire floating transaction.
    BOOL bottomIndicatorDoubleTapStaysOutsideContent =
        !CGRectIsNull(bottomIndicatorDoubleTapLocalHitFrame) &&
        !CGRectIsEmpty(bottomIndicatorDoubleTapLocalHitFrame) &&
        !CGRectIsNull(contentLocalFrame) &&
        CGRectGetMinY(bottomIndicatorDoubleTapLocalHitFrame) >=
            CGRectGetMaxY(contentLocalFrame) - 0.5;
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
            BOOL primaryChromeOwnsPoint =
                (self.topInteractionView != nil &&
                 !self.topInteractionView.hidden &&
                 self.topInteractionView.userInteractionEnabled &&
                 CGRectContainsPoint(self.topInteractionView.frame,
                                     candidate)) ||
                (self.bottomActionGesture.enabled &&
                 self.bottomInteractionView != nil &&
                 CGRectContainsPoint(self.bottomInteractionView.frame,
                                     candidate)) ||
                (self.bottomLeftResizeGesture.enabled &&
                 ((self.bottomLeftResizeInteractionView != nil &&
                   !self.bottomLeftResizeInteractionView.hidden &&
                   CGRectContainsPoint(
                       self.bottomLeftResizeInteractionView.frame,
                       candidate)) ||
                  (self.bottomLeftResizeHorizontalInteractionView != nil &&
                   !self.bottomLeftResizeHorizontalInteractionView.hidden &&
                   CGRectContainsPoint(
                       self.bottomLeftResizeHorizontalInteractionView.frame,
                       candidate)))) ||
                (self.bottomRightResizeGesture.enabled &&
                 ((self.bottomRightResizeInteractionView != nil &&
                   !self.bottomRightResizeInteractionView.hidden &&
                   CGRectContainsPoint(
                       self.bottomRightResizeInteractionView.frame,
                       candidate)) ||
                  (self.bottomRightResizeHorizontalInteractionView != nil &&
                   !self.bottomRightResizeHorizontalInteractionView.hidden &&
                   CGRectContainsPoint(
                       self.bottomRightResizeHorizontalInteractionView.frame,
                       candidate)))) ||
                (self.bottomIndicatorDoubleTapGesture.enabled &&
                 !CGRectIsNull(bottomIndicatorDoubleTapHitFrame) &&
                 CGRectContainsPoint(bottomIndicatorDoubleTapHitFrame,
                                     candidate)) ||
                (self.edgeHiddenControl != nil &&
                 !self.edgeHiddenControl.hidden &&
                 self.edgeHiddenControl.userInteractionEnabled &&
                 CGRectContainsPoint(self.edgeHiddenControl.frame,
                                     candidate));
            if (CGRectContainsPoint(self.shellView.frame, candidate) ||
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
    BOOL satisfied = NO;
    switch (contract) {
        case MFSmallWindowShellInputContractNone:
            satisfied = !hostInteractionEnabled &&
                self.miniSystemTargetIdentity.length == 0 &&
                windowsNeverMadeKey && windowVisualContractSatisfied;
            break;
        case MFSmallWindowShellInputContractLightweightClientAndShell:
            satisfied = self.hostRevealed && hostInteractionEnabled &&
                shellInteractionEnabled &&
                self.miniSystemTargetIdentity.length == 0 &&
                bottomIndicatorDoubleTapArmed &&
                bottomIndicatorDoubleTapStaysOutsideContent &&
                outsideTouchPassesThrough &&
                windowsNeverMadeKey && windowVisualContractSatisfied;
            break;
        case MFSmallWindowShellInputContractMiniShield:
            satisfied = !hostInteractionEnabled &&
                !shellInteractionEnabled && self.hostRevealed &&
                miniSystemOwnerArmed && windowsNeverMadeKey &&
                windowVisualContractSatisfied;
            break;
        case MFSmallWindowShellInputContractEdgeCapsule:
            satisfied = !hostInteractionEnabled &&
                !shellInteractionEnabled &&
                self.miniSystemTargetIdentity.length == 0 &&
                self.hostRevealed &&
                edgeCapsuleReady &&
                (self.systemSwitcherVisuallyOccluded ||
                    edgeCapsuleOwnsCenterHit) &&
                windowsNeverMadeKey && windowVisualContractSatisfied;
            break;
        case MFSmallWindowShellInputContractTransitionShield:
            // No stable transaction may commit a local transition shield.
            satisfied = NO;
            break;
        case MFSmallWindowShellInputContractPassThrough:
            satisfied = !hostInteractionEnabled &&
                self.miniSystemTargetIdentity.length == 0 &&
                !shellInteractionEnabled &&
                outsideTouchPassesThrough && windowsNeverMadeKey &&
                windowVisualContractSatisfied;
            break;
    }
    return @{
        @"contract": MFSmallWindowInputContractName(contract),
        @"contractValue": @(contract),
        @"hostRevealed": @(self.hostRevealed),
        @"hostInteractionEnabled": @(hostInteractionEnabled),
        @"shellInteractionEnabled": @(shellInteractionEnabled),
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
        @"bottomDoubleTapPhysicalEdge": self.landscapeWorkspaceActive ?
            @"right" : @"bottom",
        @"bottomDoubleTapLocalHitFrame": NSStringFromCGRect(
            bottomIndicatorDoubleTapLocalHitFrame),
        @"bottomDoubleTapHitFrame": NSStringFromCGRect(
            bottomIndicatorDoubleTapHitFrame),
        @"contentVisualFrame": CGRectIsNull(contentVisualFrame) ? @"" :
            NSStringFromCGRect(contentVisualFrame),
        @"outsideTouchPassesThrough": @(outsideTouchPassesThrough),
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
        @"overlayToken": MFShellObjectToken(self.overlayWindow),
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

    self.hostView.userInteractionEnabled = lightweightInput;
    self.shellView.userInteractionEnabled = lightweightInput;
    [self updateMiniSystemInputPublication];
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
            @"transition-deferral-cleared-v183"];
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
          MFGestureRecognizerIsInActiveTransition(self.bottomActionGesture),
          self.systemSwitcherVisuallyOccluded,
          self.shellView.hidden);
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
    UIAlertController *alert = [UIAlertController
        alertControllerWithTitle:@"隐藏这个会话头像？"
                         message:@"确认后该会话不会再出现在头像 Dock；可在魅流设置的“会话黑名单”中恢复。"
                  preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消"
                                             style:UIAlertActionStyleCancel
                                           handler:nil]];
    __weak typeof(self) weakSelf = self;
    NSString *handle = [opaqueHandle copy];
    [alert addAction:[UIAlertAction actionWithTitle:@"加入黑名单"
                                             style:UIAlertActionStyleDestructive
                                           handler:^(__unused UIAlertAction *action) {
        void (^handler)(NSString *) =
            weakSelf.quickSessionBlacklistRequestHandler;
        if (handler != nil) {
            handler(handle);
        }
    }]];
    [rootController presentViewController:alert animated:YES completion:nil];
}

- (BOOL)shouldShowQuickSessionDock {
    return self.quickSessionDockView != nil &&
        self.quickSessionDockView.hasRenderableItems &&
        self.overlayWindow != nil && self.shellView != nil &&
        self.hostRevealed && !self.compact && !self.edgeHidden &&
        !self.clientSurfaceFrozen &&
        !self.quickSessionDockTransitionActive &&
        !MFGestureRecognizerIsInActiveTransition(self.bottomActionGesture) &&
        !self.systemSwitcherVisuallyOccluded &&
        !self.shellView.hidden;
}

- (void)updateQuickSessionDockVisibilityAndLayout {
    MFQuickSessionDockView *dockView = self.quickSessionDockView;
    if (dockView == nil) {
        return;
    }
    BOOL visible = [self shouldShowQuickSessionDock];
    dockView.hidden = !visible;
    dockView.userInteractionEnabled = visible;
    if (visible != self.lastPublishedQuickDockVisibility) {
        self.lastPublishedQuickDockVisibility = visible;
        if (self.quickSessionDockVisibilityHandler != nil) {
            self.quickSessionDockVisibilityHandler(visible);
        }
    }
    if (!visible) {
        return;
    }
    if (self.landscapeWorkspaceActive) {
        MFSmallWindowGeometryRect rail =
            self.presentationGeometry.quickDockRailFrame;
        UIScreen *screen = self.overlayWindow.screen ?: UIScreen.mainScreen;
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
            return;
        }
        self.displayCoordinateMappingDetails = mappingDetails ?: @{};
        dockView.transform = displayTransform;
        [dockView setNeedsLayout];
        [dockView layoutIfNeeded];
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

- (void)reconcileQuickSessionDockJointEnvelopeAnimated:(BOOL)animated {
    if (self.overlayWindow == nil || self.shellView == nil ||
        !self.quickSessionDockView.hasRenderableItems) {
        return;
    }
    if (self.landscapeWorkspaceActive) {
        [self updateQuickSessionDockVisibilityAndLayout];
        return;
    }
    CGPoint sourceCenter = (self.compact || self.edgeHidden)
        ? self.normalCenter : self.shellView.center;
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
        [UIView animateWithDuration:0.18
                         animations:changes];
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

- (NSString *)currentMiniSystemTargetIdentity {
    if (self.hostView == nil || self.geometryBundleIdentifier.length == 0) {
        return @"";
    }
    return [NSString stringWithFormat:
        @"presenter=%@;host=%@;bundle=%@",
        MFShellObjectToken(self),
        MFShellObjectToken(self.hostView),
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
    BOOL shouldPublish = self.compact && !self.edgeHidden &&
        self.hostRevealed && !self.clientSurfaceFrozen &&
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
        CGRect visualFrame = [self currentMiniVisualFrame];
        CGRect displayBounds = self.overlayWindow.bounds;
        BOOL anchoredAtTop = fabs(CGRectGetMidY(visualFrame) -
            [self defaultCompactCenterY]) <= 2.0;
        return [[MFSystemMiniGestureTarget alloc]
            initWithIdentity:identity
                  generation:generation
                 visualFrame:visualFrame
               displayBounds:displayBounds
                anchoredLeft:self.compactOnLeft
               anchoredAtTop:anchoredAtTop];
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
    NSLog(@"[MeiFlow] small-window interaction event=%@ details=%@",
          event,
          details ?: @{});
    MFSmallWindowInteractionEventHandler handler = self.interactionEventHandler;
    if (handler != nil) {
        handler(event, details ?: @{});
    }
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
            (MFSmallWindowBottomAction)self.bottomThresholdState,
            translation.x,
            translation.y,
            MFSmallWindowLightweightTransitionThreshold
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
    [self emitInteractionEvent:@"bottom-intent-latched"
                       details:@{
        @"action": [self nameForBottomThresholdState:next],
        @"translation": NSStringFromCGPoint(translation)
    }];
}

- (void)setPrimaryInteractionRegionsHidden:(BOOL)hidden {
    // The main interactive shell always owns the full top move edge, the
    // central mode-transition bar, and two independent diagonal resize corners.
    self.topInteractionView.hidden = hidden;
    // The bottom view is geometry-only. Keeping the pan on the root view lets
    // controls beneath this region still receive taps and scrolling.
    self.bottomInteractionView.hidden = YES;
    self.bottomLeftResizeInteractionView.hidden = hidden;
    self.bottomLeftResizeHorizontalInteractionView.hidden = hidden;
    self.bottomRightResizeInteractionView.hidden = hidden;
    self.bottomRightResizeHorizontalInteractionView.hidden = hidden;
    self.bottomActionGesture.enabled = !hidden;
    self.bottomIndicatorDoubleTapGesture.enabled = !hidden;
    self.topDragGesture.enabled = !hidden;
    self.bottomLeftResizeGesture.enabled = !hidden;
    self.bottomRightResizeGesture.enabled = !hidden;
    self.bottomIndicatorView.hidden = hidden;
}

- (void)updateEdgeHiddenControlFrame {
    if (self.edgeHiddenControl == nil || self.overlayWindow == nil) {
        return;
    }
    CGRect bounds = self.overlayWindow.bounds;
    UIEdgeInsets safeInsets = self.overlayWindow.safeAreaInsets;
    CGFloat halfHeight = MFSmallWindowEdgeHandleHitHeight * 0.5;
    CGFloat minimumY = CGRectGetMinY(bounds) + safeInsets.top + halfHeight;
    CGFloat maximumY = CGRectGetMaxY(bounds) - safeInsets.bottom - halfHeight;
    CGFloat requestedY = self.compactCenter.y > 0.0
        ? self.compactCenter.y : CGRectGetMidY(bounds);
    CGFloat centerY = MFClamp(requestedY, minimumY, MAX(minimumY, maximumY));
    CGFloat originX = self.compactOnLeft
        ? CGRectGetMinX(bounds)
        : CGRectGetMaxX(bounds) - MFSmallWindowEdgeHandleHitWidth;
    self.edgeHiddenControl.frame = CGRectMake(
        originX,
        centerY - halfHeight,
        MFSmallWindowEdgeHandleHitWidth,
        MFSmallWindowEdgeHandleHitHeight
    );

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
    CGRect visualFrame = self.shellView.frame;
    CGRect contentVisualFrame = [self.contentCardView
        convertRect:self.contentCardView.bounds toView:self.overlayWindow];
    CGRect bounds = self.overlayWindow.bounds;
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
    self.topInteractionView.frame = MFCGRectFromInteractionRect(regions.top);
    self.bottomInteractionView.frame =
        MFCGRectFromInteractionRect(regions.bottom);
    self.bottomLeftResizeInteractionView.frame =
        MFCGRectFromInteractionRect(regions.bottomLeftResizeVertical);
    self.bottomLeftResizeHorizontalInteractionView.frame =
        MFCGRectFromInteractionRect(regions.bottomLeftResizeHorizontal);
    self.bottomRightResizeInteractionView.frame =
        MFCGRectFromInteractionRect(regions.bottomRightResizeVertical);
    self.bottomRightResizeHorizontalInteractionView.frame =
        MFCGRectFromInteractionRect(regions.bottomRightResizeHorizontal);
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
    CGRect bounds = self.overlayWindow.bounds;
    CGSize shellSize = self.shellView.bounds.size;
    CGFloat halfWidth = shellSize.width * scale * 0.5;
    CGFloat halfHeight = shellSize.height * scale * 0.5;
    UIEdgeInsets safeInsets = self.overlayWindow.safeAreaInsets;
    CGFloat minimumX = MAX(18.0, halfWidth * 0.72);
    CGFloat maximumX = MAX(minimumX, bounds.size.width - minimumX);
    CGFloat minimumY = MAX(safeInsets.top + 8.0, halfHeight * 0.72);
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
    return CGPointMake(MFClamp(center.x, minimumX, maximumX),
                       MFClamp(center.y, minimumY, maximumY));
}

- (void)persistGeometry {
    if (self.landscapeWorkspaceActive) {
        return;
    }
    CGSize boundsSize = self.overlayWindow.bounds.size;
    if (boundsSize.width <= 0.0 || boundsSize.height <= 0.0 ||
        self.geometryBundleIdentifier.length == 0) {
        return;
    }
    CGPoint center = (self.edgeHidden || self.compact)
        ? self.normalCenter
        : self.shellView.center;
    NSString *miniCenterYComponent = self.presentationGeometry.valid &&
            !self.presentationGeometry.displayLandscape &&
            self.presentationGeometry.targetLandscape
        ? @"LandscapeMiniCenterYRatio" : @"MiniCenterYRatio";
    if (self.portraitLandscapeCardActive) {
        if (self.compactCenter.y > 0.0) {
            MFSetSmallWindowGlobalGeometryPreferenceCGFloat(
                miniCenterYComponent,
                [self physicalMiniCenterYRatio]);
        }
        if (self.persistedCompactSideValid) {
            MFSetSmallWindowGlobalGeometryPreferenceCGFloat(
                @"MiniOnLeft", self.compactOnLeft ? 1.0 : 0.0);
        }
        return;
    }
    MFSetSmallWindowGlobalGeometryPreferenceCGFloat(
        @"CenterXRatio", center.x / boundsSize.width);
    MFSetSmallWindowGlobalGeometryPreferenceCGFloat(
        @"CenterYRatio", center.y / boundsSize.height);
    MFSetSmallWindowGlobalGeometryPreferenceCGFloat(
        @"Scale", MFClamp(self.currentScale,
                           MFSmallWindowMinimumScale,
                           MFSmallWindowMaximumScale));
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
    if (self.landscapeWorkspaceActive || self.portraitLandscapeCardActive) {
        return;
    }
    CGRect bounds = self.overlayWindow.bounds;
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
    self.normalCenter = [self clampedCenter:requestedCenter
                                      scale:self.currentScale];
}

- (BOOL)attachHostView:(UIView *)hostView
            forRequest:(MFSmallWindowRequest *)request
                 error:(NSError **)error {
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
    CGRect sceneBounds = windowScene.coordinateSpace.bounds;
    CGSize nativeHostSize = hostView.bounds.size;
    if (CGRectIsEmpty(sceneBounds) ||
        nativeHostSize.width <= 0.0 || nativeHostSize.height <= 0.0) {
        if (error != NULL) {
            *error = MFShellError(3, @"The Scene or native host geometry is invalid.");
        }
        return NO;
    }

    self.sceneWindowCountBeforeAttach = windowScene.windows.count;
    MFPassThroughWindow *window = [[MFPassThroughWindow alloc]
        initWithWindowScene:windowScene];
    window.frame = sceneBounds;
    window.backgroundColor = UIColor.clearColor;
    window.windowLevel = MFSmallWindowStablePresentationBaseWindowLevel();
    window.accessibilityIdentifier = MFSmallWindowShellWindowAccessibilityIdentifier;

    MFSmallWindowShellRootController *rootController = [MFSmallWindowShellRootController new];
    rootController.view.backgroundColor = UIColor.clearColor;
    rootController.view.frame = window.bounds;
    window.rootViewController = rootController;
    window.passThroughBackgroundView = rootController.view;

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
    MFSmallWindowOrientationAspect targetAspect =
        (MFSmallWindowOrientationAspect)[
            targetOrientationPolicy[@"aspectValue"] integerValue];
    CGRect fixedBounds = UIScreen.mainScreen.fixedCoordinateSpace.bounds;
    CGSize targetContentSize = nativeHostSize;
    BOOL targetConstrained =
        [targetOrientationPolicy[@"constrained"] boolValue] &&
        targetAspect != MFSmallWindowOrientationAspectUnresolved;
    if (targetConstrained) {
        MFSmallWindowOrientationSize oriented =
            MFSmallWindowOrientationSizeForAspect(
                (MFSmallWindowOrientationSize){
                    fixedBounds.size.width, fixedBounds.size.height},
                targetAspect);
        if (oriented.width > 0.0 && oriented.height > 0.0) {
            targetContentSize = CGSizeMake(oriented.width, oriented.height);
        }
    }
    BOOL portraitLandscapeCardActive = targetConstrained &&
        targetAspect == MFSmallWindowOrientationAspectLandscape &&
        (!displayOrientationResolved ||
         UIInterfaceOrientationIsPortrait(displayOrientation));
    MFSmallWindowLightweightGeometry lightweightGeometry =
        portraitLandscapeCardActive ?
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
    UIScreen *screen = window.screen ?: UIScreen.mainScreen;
    CGRect displayBounds = screen.coordinateSpace.bounds;
    CGRect physicalSafeBounds = CGRectGetWidth(displayBounds) >
            CGRectGetHeight(displayBounds)
        ? displayBounds
        : UIEdgeInsetsInsetRect(displayBounds, window.safeAreaInsets);
    BOOL usesPortraitLandscapeMiniProfile =
        CGRectGetWidth(displayBounds) < CGRectGetHeight(displayBounds) &&
        targetContentSize.width > targetContentSize.height;
    NSString *miniCenterYComponent = usesPortraitLandscapeMiniProfile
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
    BOOL landscapeWorkspaceActive = displayOrientationResolved &&
        UIInterfaceOrientationIsLandscape(displayOrientation) &&
        landscapeGeometry.valid;
    CGFloat contentWidth = landscapeWorkspaceActive
        ? landscapeGeometry.contentSize.width
        : lightweightGeometry.contentSize.width;
    CGFloat contentHeight = landscapeWorkspaceActive
        ? landscapeGeometry.contentSize.height
        : lightweightGeometry.contentSize.height;
    CGFloat shellHeight = landscapeWorkspaceActive
        ? landscapeGeometry.shellSize.height
        : lightweightGeometry.shellSize.height;
    UIView *shell = [[UIView alloc]
        initWithFrame:CGRectMake(0.0, 0.0, contentWidth, shellHeight)];
    shell.backgroundColor = UIColor.clearColor;
    shell.layer.shadowColor = UIColor.blackColor.CGColor;
    shell.layer.shadowOpacity = 0.30;
    shell.layer.shadowRadius = 18.0;
    shell.layer.shadowOffset = CGSizeMake(0.0, 8.0);

    UIView *contentCard = [[UIView alloc]
        initWithFrame:CGRectMake(0.0, 0.0, contentWidth, contentHeight)];
    contentCard.backgroundColor = portraitLandscapeCardActive ?
        UIColor.blackColor : UIColor.systemBackgroundColor;
    contentCard.layer.cornerRadius = 18.0;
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

    UIView *bottomIndicator = [UIView new];
    bottomIndicator.frame = CGRectMake(
        floor((contentWidth - MFSmallWindowBottomIndicatorWidth) * 0.5),
        contentHeight + MFSmallWindowBottomIndicatorTopSpacing,
        MFSmallWindowBottomIndicatorWidth,
        MFSmallWindowBottomIndicatorHeight
    );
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

    UIPanGestureRecognizer *bottomPan = [[UIPanGestureRecognizer alloc]
        initWithTarget:self action:@selector(handleBottomActionDrag:)];
    bottomPan.delegate = self;
    bottomPan.cancelsTouchesInView = YES;

    UITapGestureRecognizer *bottomIndicatorDoubleTap =
        [[UITapGestureRecognizer alloc]
            initWithTarget:self
                    action:@selector(handleBottomIndicatorDoubleTap:)];
    bottomIndicatorDoubleTap.delegate = self;
    bottomIndicatorDoubleTap.cancelsTouchesInView = YES;
    bottomIndicatorDoubleTap.delaysTouchesEnded = YES;
    bottomIndicatorDoubleTap.numberOfTapsRequired = 2;
    bottomIndicatorDoubleTap.numberOfTouchesRequired = 1;
    bottomIndicatorDoubleTap.enabled = NO;
    // A drag owns the same central white-bar region.  Requiring that pan to
    // fail prevents the second tap from racing an up/down mode transition.
    [bottomIndicatorDoubleTap requireGestureRecognizerToFail:bottomPan];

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
    [rootController.view addGestureRecognizer:bottomPan];
    [rootController.view addGestureRecognizer:bottomIndicatorDoubleTap];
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

    __weak typeof(self) weakSelf = self;
    MFQuickSessionDockView *quickSessionDock =
        [[MFQuickSessionDockView alloc] initWithFrame:CGRectZero];
    quickSessionDock.hidden = YES;
    quickSessionDock.userInteractionEnabled = NO;
    quickSessionDock.selectionRequestHandler = ^(NSString *opaqueHandle) {
        void (^handler)(NSString *) =
            weakSelf.quickSessionSelectionRequestHandler;
        if (handler != nil) {
            handler(opaqueHandle);
        }
    };
    quickSessionDock.pinRequestHandler = ^BOOL(NSString *opaqueHandle) {
        BOOL (^handler)(NSString *) = weakSelf.quickSessionPinRequestHandler;
        return handler != nil && handler(opaqueHandle);
    };
    quickSessionDock.blacklistRequestHandler = ^(NSString *opaqueHandle) {
        [weakSelf presentQuickSessionBlacklistConfirmationForHandle:
            opaqueHandle];
    };
    [rootController.view addSubview:shell];
    [rootController.view addSubview:topInteractionView];
    [rootController.view addSubview:bottomInteractionView];
    [rootController.view addSubview:bottomLeftResizeInteractionView];
    [rootController.view addSubview:bottomLeftResizeHorizontalInteractionView];
    [rootController.view addSubview:bottomRightResizeInteractionView];
    [rootController.view addSubview:bottomRightResizeHorizontalInteractionView];
    [rootController.view addSubview:edgeHiddenControl];
    [rootController.view addSubview:quickSessionDock];

    self.overlayWindow = window;
    self.shellView = shell;
    self.contentCardView = contentCard;
    self.bottomIndicatorView = bottomIndicator;
    self.quickSessionDockView = quickSessionDock;
    self.bottomIndicatorDoubleTapGesture = bottomIndicatorDoubleTap;
    self.topInteractionView = topInteractionView;
    self.bottomInteractionView = bottomInteractionView;
    self.bottomLeftResizeInteractionView = bottomLeftResizeInteractionView;
    self.bottomLeftResizeHorizontalInteractionView =
        bottomLeftResizeHorizontalInteractionView;
    self.bottomRightResizeInteractionView = bottomRightResizeInteractionView;
    self.bottomRightResizeHorizontalInteractionView =
        bottomRightResizeHorizontalInteractionView;
    self.topDragGesture = topPan;
    self.bottomActionGesture = bottomPan;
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
    self.landscapeWorkspaceOrientation = displayOrientation;
    self.landscapeDisplayBounds = displayBounds;
    self.landscapeWorkspaceGeometry = landscapeGeometry;
    self.presentationGeometry = presentationGeometry;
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
    CGFloat miniOnLeft = MFSmallWindowGlobalGeometryPreferenceCGFloat(
        @"MiniOnLeft", geometryBundleIdentifier, -1.0);
    self.persistedCompactSideValid = miniOnLeft >= 0.0 && miniOnLeft <= 1.0;
    if (self.persistedCompactSideValid) {
        self.compactOnLeft = miniOnLeft >= 0.5;
    }
    self.compactCenter = [self compactCenterForLeft:self.compactOnLeft];
    shell.transform = [self shellTransformForScale:self.currentScale];
    shell.alpha = 0.0;
    self.clientLayerRevealAuthorized = NO;
    self.hostRevealed = NO;
    self.pendingCompactSideValid = NO;
    self.bottomThresholdState = MFSmallWindowBottomThresholdStateNone;
    self.edgeRestoreIntentLatched = NO;
    self.bottomThresholdFeedback = [[UIImpactFeedbackGenerator alloc]
        initWithStyle:UIImpactFeedbackStyleMedium];
    self.lastInteraction = @"attached";
    self.miniSystemTargetIdentity = @"";
    self.miniSystemTargetGeneration = 0;
    self.miniSystemRegistrationDetails = @{};
    self.miniSystemInputFailClosed = NO;
    quickSessionDock.layoutAxis = landscapeWorkspaceActive
        ? MFQuickSessionDockLayoutAxisVertical
        : MFQuickSessionDockLayoutAxisHorizontal;
    [quickSessionDock applySnapshot:self.quickSessionDockSnapshot animated:NO];
    [self reconcileQuickSessionDockJointEnvelopeAnimated:NO];
    [self applyWindowLevelForCurrentPresentationRole];
    // This is also the one-time per-bundle -> global migration commit. Once
    // seeded, every subsequent App reads the exact same geometry components.
    if (!landscapeWorkspaceActive) {
        [self persistGeometry];
    }
    window.hidden = NO;
    [self updateInputOwnership];
    [self applySystemSwitcherVisualOcclusion];

    rootController.sizeTransitionHandler = ^(CGSize size, NSString *reason) {
        [weakSelf updateForSceneSize:size reason:reason];
    };

    NSLog(@"[MeiFlow] small-window shell stage=attached frame=%@ scale=%.3f center=%@ landscapeWorkspace=%d portraitLandscapeCard=%d displayOrientation=%ld displayBounds=%@ targetContentSize=%@ nativeHostSize=%@ nativeHostAspectMatches=%d clientSurfaceRotationApplied=0 interactionModel=flyme-aios2-small-window-6",
          NSStringFromCGRect(shell.frame),
          self.currentScale,
          NSStringFromCGPoint(shell.center),
          landscapeWorkspaceActive,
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
            @"bootstrap-hidden-final-geometry-v184"];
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
    NSLog(@"[MeiFlow] small-window evidence stage=bootstrap-hidden-geometry-prepared-v184 bundle=%@ prepared=%d retryable=%d expectedDisplayLandscape=%d shellFrame=%@ contentFrame=%@ displayWorkspace=%@ hostRevealed=0 shellAlpha=%.3f clientSurfaceRotationApplied=0 businessMutation=hidden-presenter-layout-only",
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

- (void)updateForSceneSize:(CGSize)size reason:(NSString *)reason {
    if (self.overlayWindow == nil || self.shellView == nil ||
        self.contentCardView == nil || self.hostView == nil ||
        size.width <= 0.0 || size.height <= 0.0 ||
        self.displayWorkspaceReflowInProgress) {
        return;
    }
    CGSize previousSceneSize = self.overlayWindow.bounds.size;
    if (!CGSizeEqualToSize(previousSceneSize, size)) {
        self.overlayWindow.frame = CGRectMake(
            0.0, 0.0, size.width, size.height);
    }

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
            NSLog(@"[MeiFlow] small-window evidence stage=native-presentation-reflow-v129 reason=%@ committed=0 stableDisplayBasis=0 orientationResolved=%d displayOrientation=%ld displayBounds=%@ sceneSize=%@ failure=orientation-bounds-transitional clientSurfaceRotationApplied=0 businessMutation=0",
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
        !(self.hiddenBootstrapDisplayReflowAuthorized &&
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
            NSLog(@"[MeiFlow] small-window evidence stage=native-presentation-reflow-v129 reason=%@ committed=0 stableDisplayBasis=1 displayOrientation=%ld displayBounds=%@ sceneSize=%@ presentation=%lu compact=%d edgeHidden=%d clientSurfaceFrozen=%d quickDockTransition=%d panTransition=%d miniTransition=%d failure=presentation-role-defers-reflow clientSurfaceRotationApplied=0 businessMutation=0",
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

    CGSize nativeHostSize = self.hostView.bounds.size;
    CGSize targetContentSize = self.targetContentSize.width > 0.0 &&
        self.targetContentSize.height > 0.0 ? self.targetContentSize :
        nativeHostSize;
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
    BOOL targetConstrained =
        [self.targetOrientationPolicy[@"constrained"] boolValue] &&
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
    if (!sceneSizeChanged && !workspaceChanged && !orientationChanged &&
        !displayBoundsChanged && !portraitCardChanged) {
        self.displayWorkspaceReflowPending = NO;
        return;
    }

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
                NSLog(@"[MeiFlow] small-window evidence stage=native-presentation-reflow-v129 reason=%@ committed=0 stableDisplayBasis=1 displayOrientation=%ld displayBounds=%@ sceneSize=%@ geometryReady=%d mappingReady=%d mapping=%@ failure=landscape-geometry-or-coordinate-mapping-unavailable clientSurfaceRotationApplied=0 businessMutation=0",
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
        CGRect sceneBounds = self.overlayWindow.bounds;
        lightweightGeometry = desiredPortraitLandscapeCard ?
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

    NSString *shellTokenBefore = MFShellObjectToken(self.shellView);
    NSString *hostTokenBefore = MFShellObjectToken(self.hostView);
    CGRect shellFrameBefore = self.shellView.frame;
    CGRect contentFrameBefore = [self.contentCardView
        convertRect:self.contentCardView.bounds toView:self.overlayWindow];
    BOOL oldLandscapeWorkspace = self.landscapeWorkspaceActive;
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
        self.landscapeWorkspaceOrientation = orientation;
        self.landscapeDisplayBounds = displayBounds;
        self.landscapeWorkspaceGeometry = landscapeGeometry;
        self.portraitLandscapeCardActive = NO;
        self.displayCoordinateMappingDetails = mappingDetails ?: @{};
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
        self.landscapeWorkspaceActive = NO;
        self.landscapeWorkspaceOrientation = orientation;
        self.landscapeDisplayBounds = displayBounds;
        self.landscapeWorkspaceGeometry =
            (MFSmallWindowLandscapeWorkspaceGeometry){0};
        self.portraitLandscapeCardActive =
            desiredPortraitLandscapeCard;
        self.displayCoordinateMappingDetails = @{};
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
    self.bottomIndicatorView.frame = CGRectMake(
        floor((contentSize.width - MFSmallWindowBottomIndicatorWidth) * 0.5),
        contentSize.height + MFSmallWindowBottomIndicatorTopSpacing,
        MFSmallWindowBottomIndicatorWidth,
        MFSmallWindowBottomIndicatorHeight);
    self.shellView.center = shellCenter;
    self.normalCenter = shellCenter;
    self.presentationGeometry = presentationGeometry;
    if (self.compact || self.edgeHidden) {
        self.compactCenter = [self compactCenterForLeft:self.compactOnLeft];
        self.shellView.center = self.compactCenter;
        self.shellView.transform = [self shellTransformForScale:
            self.presentationGeometry.miniRoleScale];
    } else {
        self.shellView.transform = desiredLandscapeWorkspace ?
            CGAffineTransformScale(displayTransform, 1.0, 1.0) :
            [self shellTransformForScale:self.currentScale];
    }
    self.shellView.hidden = self.edgeHidden;
    self.shellView.alpha = self.hostRevealed && !self.edgeHidden ? 1.0 : 0.0;
    self.lastInteraction = @"native-presentation-reflow-v129";
    [self updateInteractionRegions];
    [self applyWindowLevelForCurrentPresentationRole];
    self.displayWorkspaceReflowPending = NO;
    self.displayWorkspaceReflowInProgress = NO;

    CGRect shellFrameAfter = self.shellView.frame;
    CGRect contentFrameAfter = [self.contentCardView
        convertRect:self.contentCardView.bounds toView:self.overlayWindow];
    BOOL shellIdentityPreserved = [shellTokenBefore isEqualToString:
        MFShellObjectToken(self.shellView)];
    BOOL hostIdentityPreserved = [hostTokenBefore isEqualToString:
        MFShellObjectToken(self.hostView)];
    NSString *signature = [NSString stringWithFormat:
        @"committed;landscape=%d;orientation=%ld;bounds=%@;shell=%@;content=%@",
        desiredLandscapeWorkspace,
        (long)orientation,
        NSStringFromCGRect(displayBounds),
        NSStringFromCGRect(shellFrameAfter),
        NSStringFromCGRect(contentFrameAfter)];
    self.displayWorkspaceEvidenceSignature = signature;
    NSLog(@"[MeiFlow] small-window evidence stage=native-presentation-reflow-v129 reason=%@ committed=1 stableDisplayBasis=1 oldLandscapeWorkspace=%d newLandscapeWorkspace=%d displayOrientation=%ld displayBounds=%@ sceneSize=%@ targetContentSize=%@ nativeHostSize=%@ shellBefore=%@ shellAfter=%@ contentBefore=%@ contentAfter=%@ presentationScale=%.6f mappingReady=%d shellIdentityPreserved=%d hostIdentityPreserved=%d inputContractSatisfied=%d clientSurfaceRotationApplied=0 businessMutation=presenter-layout-only",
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
        self.bottomIndicatorView.frame = CGRectMake(
            floor((contentSize.width - MFSmallWindowBottomIndicatorWidth) * 0.5),
            contentSize.height + MFSmallWindowBottomIndicatorTopSpacing,
            MFSmallWindowBottomIndicatorWidth,
            MFSmallWindowBottomIndicatorHeight);
        UIScreen *screen = presentationScreen;
        MFSmallWindowGeometryRect visual = geometry.shellVisualFrame;
        CGPoint physicalCenter = CGPointMake(
            visual.x + visual.width * 0.5,
            visual.y + visual.height * 0.5);
        self.shellView.center = [self.overlayWindow.rootViewController.view
            convertPoint:physicalCenter
            fromCoordinateSpace:screen.coordinateSpace];
        self.normalCenter = self.shellView.center;
        self.currentScale = 1.0;
        self.shellView.transform = [self shellTransformForScale:1.0];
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
                @"presentationScale": @1.0,
                @"clientSurfaceRotationApplied": @NO,
                @"nativeHostAspectMatches": @(nativeHostAspectMatches),
                @"displayCoordinateMapping":
                    self.displayCoordinateMappingDetails ?: @{},
                @"displayOrientation": @(
                    self.landscapeWorkspaceOrientation),
                @"source": @"landscape-workspace-system-host-bounds"
            };
        }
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
        self.bottomIndicatorView.frame = CGRectMake(
            floor((expectedContentSize.width -
                MFSmallWindowBottomIndicatorWidth) * 0.5),
            expectedContentSize.height +
                MFSmallWindowBottomIndicatorTopSpacing,
            MFSmallWindowBottomIndicatorWidth,
            MFSmallWindowBottomIndicatorHeight);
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
        targetScale * 0.92];
    [UIView animateWithDuration:0.24
                          delay:0.0
         usingSpringWithDamping:0.82
          initialSpringVelocity:0.25
                        options:UIViewAnimationOptionBeginFromCurrentState
                     animations:^{
        self.shellView.alpha = 1.0;
        self.shellView.transform = [self shellTransformForScale:targetScale];
        [self updateQuickSessionDockVisibilityAndLayout];
        [self updateCompactInputControlFrame];
    } completion:nil];
    [self updateInteractionRegions];
    self.lastInteraction = @"client-layer-revealed";
    [self emitInteractionEvent:@"shell-revealed"
                       details:@{
        @"shellFrame": NSStringFromCGRect(self.shellView.frame),
        @"presentationMode": self.compact ? @"mini" : @"lightweight",
        @"presentationScale": @(targetScale)
    }];
    return YES;
}

- (BOOL)revealClientLayerForRequest:(MFSmallWindowRequest *)request
                              error:(NSError **)error {
    self.clientLayerRevealAuthorized = YES;
    return [self revealHostViewForRequest:request error:error];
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
    [self.hostView removeFromSuperview];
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
    self.lastInteraction = @"client-snapshot-captured";
    [self emitInteractionEvent:@"client-snapshot-captured"
                       details:@{ @"reason": reason ?: @"unspecified" }];
    return YES;
}

- (BOOL)freezeClientSurfaceWithReason:(NSString *)reason
                                error:(NSError **)error {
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
            @"client-surface-resumed-v183"];
    }
    [self updateInteractionRegions];
    self.lastInteraction = @"client-surface-resumed";
    [self emitInteractionEvent:@"client-surface-resumed"
                       details:@{ @"reason": reason ?: @"unspecified" }];
    return YES;
}

- (void)applyWindowLevelForCurrentPresentationRole {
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
        ((self.compact || self.edgeHidden)
            ? MFSmallWindowMountedShellLevelOffset : 0.0);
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
        @"overlayToken": MFShellObjectToken(self.overlayWindow),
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
    if (self.shellView == nil) {
        if (error != NULL) {
            *error = MFShellError(5, @"No shell is available to minimize.");
        }
        return NO;
    }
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
        @"MiniOnLeft", self.geometryBundleIdentifier, -1.0);
    if (persistedMiniSide >= 0.0 && persistedMiniSide <= 1.0) {
        self.compactOnLeft = persistedMiniSide >= 0.5;
        self.persistedCompactSideValid = YES;
    }
    BOOL minimizeLeft = self.pendingCompactSideValid
        ? self.pendingCompactOnLeft
        : (self.persistedCompactSideValid
            ? self.compactOnLeft
            : self.shellView.center.x <
                CGRectGetMidX(self.overlayWindow.bounds));
    self.pendingCompactSideValid = NO;
    self.persistedCompactSideValid = YES;
    self.presentationTransitionGeneration += 1;
    self.miniSystemInputFailClosed = NO;
    self.normalCenter = [self clampedCenter:self.shellView.center
                                      scale:self.currentScale];
    self.edgeHidden = NO;
    self.compact = YES;
    self.compactOnLeft = minimizeLeft;
    self.compactCenter = [self compactCenterForLeft:minimizeLeft];
    CGFloat miniRoleScale = self.presentationGeometry.valid
        ? self.presentationGeometry.miniRoleScale
        : MFSmallWindowCompactScale;
    [self applyWindowLevelForCurrentPresentationRole];
    self.shellView.hidden = NO;
    self.shellView.alpha = self.hostRevealed ? 1.0 : 0.0;
    if (self.hostRevealed) {
        [UIView animateWithDuration:0.25
                              delay:0.0
             usingSpringWithDamping:0.84
              initialSpringVelocity:0.2
                            options:UIViewAnimationOptionBeginFromCurrentState
                         animations:^{
            self.shellView.center = self.compactCenter;
            self.shellView.transform = [self shellTransformForScale:
                miniRoleScale];
            [self updateCompactInputControlFrame];
        } completion:nil];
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
    [self persistGeometry];
    return YES;
}

- (void)setNextMiniAnchorOnLeft:(BOOL)onLeft {
    self.pendingCompactOnLeft = onLeft;
    self.pendingCompactSideValid = YES;
}

- (void)clearPendingMiniAnchorOverride {
    self.pendingCompactSideValid = NO;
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
    self.presentationTransitionGeneration += 1;
    NSUInteger generation = self.presentationTransitionGeneration;
    self.miniSystemInputFailClosed = NO;
    self.edgeHidden = NO;
    self.compact = YES;
    CGFloat miniRoleScale = self.presentationGeometry.valid
        ? self.presentationGeometry.miniRoleScale
        : MFSmallWindowCompactScale;
    [self applyWindowLevelForCurrentPresentationRole];
    self.shellView.hidden = NO;
    self.shellView.alpha = 0.0;
    self.shellView.center = self.compactCenter;
    self.shellView.transform = [self shellTransformForScale:
        miniRoleScale];
    self.edgeHiddenControl.userInteractionEnabled = NO;
    [self setPrimaryInteractionRegionsHidden:YES];
    [self updateInputOwnership];
    [UIView animateWithDuration:0.22
                          delay:0.0
         usingSpringWithDamping:0.86
          initialSpringVelocity:0.18
                        options:UIViewAnimationOptionBeginFromCurrentState
                     animations:^{
        self.edgeHiddenControl.alpha = 0.0;
        self.shellView.alpha = 1.0;
        self.shellView.center = self.compactCenter;
        self.shellView.transform = [self shellTransformForScale:
            miniRoleScale];
        [self updateCompactInputControlFrame];
    } completion:^(__unused BOOL finished) {
        if (self.presentationTransitionGeneration != generation) {
            return;
        }
        self.edgeHiddenControl.hidden = YES;
        self.edgeHiddenControl.alpha = 1.0;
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
    self.edgeHidden = NO;
    self.compact = NO;
    [self updateForSceneSize:self.overlayWindow.bounds.size
                      reason:@"restore-lightweight-role"];
    [self reloadGlobalLightweightGeometry];
    self.presentationTransitionGeneration += 1;
    NSUInteger generation = self.presentationTransitionGeneration;
    [self applyWindowLevelForCurrentPresentationRole];
    self.shellView.hidden = NO;
    self.shellView.alpha = 1.0;
    CGPoint restoredCenter = self.landscapeWorkspaceActive ?
        self.normalCenter : [self clampedCenter:self.normalCenter
                                           scale:self.currentScale];
    // The synchronous API must return with the target input contract already
    // active. Switch ownership before starting the visual expansion: the Mini
    // input window disappears and the hosted client becomes interactive now,
    // not from a later animation completion.
    [self updateInteractionRegions];
    [UIView animateWithDuration:0.27
                          delay:0.0
         usingSpringWithDamping:0.82
          initialSpringVelocity:0.2
                        options:UIViewAnimationOptionBeginFromCurrentState
                     animations:^{
        self.shellView.center = restoredCenter;
        self.shellView.transform = [self shellTransformForScale:
            self.currentScale];
        [self updateInteractionRegions];
    } completion:^(__unused BOOL finished) {
        if (self.presentationTransitionGeneration != generation) {
            return;
        }
        [self updateInteractionRegions];
    }];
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
    CGRect bounds = self.overlayWindow.bounds;
    BOOL hideLeft = self.compact
        ? self.compactOnLeft
        : self.shellView.center.x < CGRectGetMidX(bounds);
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
    self.edgeHiddenControl.alpha = 0.0;
    [self updateEdgeHiddenControlFrame];
    [UIView animateWithDuration:0.24 animations:^{
        self.shellView.alpha = 0.0;
        self.shellView.transform = [self shellTransformForScale:hiddenScale];
        self.edgeHiddenControl.alpha = 1.0;
    } completion:^(__unused BOOL finished) {
        if (self.presentationTransitionGeneration == generation &&
            self.edgeHidden) {
            self.shellView.hidden = YES;
        }
    }];
    self.lastInteraction = hideLeft ? @"edge-hidden-left" : @"edge-hidden-right";
    [self persistGeometry];
    return YES;
}

- (void)detachHostViewForRequest:(MFSmallWindowRequest *)request {
    (void)request;
    self.presentationTransitionGeneration += 1;
    [self relinquishMiniSystemInputOwnership];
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
    self.hostView.userInteractionEnabled = NO;
    [self.hostView removeFromSuperview];
    [self.bottomIndicatorView removeFromSuperview];
    [self.quickSessionDockView removeFromSuperview];
    [self.shellView removeFromSuperview];
    self.bottomIndicatorDoubleTapGesture.enabled = NO;
    [self.bottomIndicatorDoubleTapGesture.view
        removeGestureRecognizer:self.bottomIndicatorDoubleTapGesture];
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
    self.bottomIndicatorDoubleTapGesture = nil;
    self.bottomIndicatorView = nil;
    self.quickSessionDockView = nil;
    self.quickSessionDockSnapshot = nil;
    self.bottomActionGesture = nil;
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
    self.clientLayerRevealAuthorized = NO;
    self.hostRevealed = NO;
    self.clientSurfaceFrozen = NO;
    self.landscapeWorkspaceActive = NO;
    self.landscapeWorkspaceOrientation = UIInterfaceOrientationUnknown;
    self.landscapeDisplayBounds = CGRectZero;
    self.landscapeWorkspaceGeometry =
        (MFSmallWindowLandscapeWorkspaceGeometry){0};
    self.presentationGeometry = (MFSmallWindowPresentationGeometry){0};
    self.targetOrientationPolicy = @{};
    self.targetContentSize = CGSizeZero;
    self.portraitLandscapeCardActive = NO;
    self.displayCoordinateMappingDetails = @{};
    self.displayWorkspaceReflowInProgress = NO;
    self.displayWorkspaceReflowPending = NO;
    self.hiddenBootstrapDisplayReflowAuthorized = NO;
    self.displayWorkspaceEvidenceSignature = @"";
    self.miniSystemGestureRecognizer = nil;
    self.miniSystemRegistrationDetails = @{};
    self.miniSystemInputFailClosed = NO;
    self.geometryBundleIdentifier = @"";
    NSLog(@"[MeiFlow] small-window shell stage=detached");
}

- (BOOL)lightweightPanTransitionActive {
    return self.bottomThresholdState != MFSmallWindowBottomThresholdStateNone ||
        MFGestureRecognizerIsInActiveTransition(self.topDragGesture) ||
        MFGestureRecognizerIsInActiveTransition(self.bottomActionGesture) ||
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

- (void)handleBottomIndicatorDoubleTap:(UITapGestureRecognizer *)gesture {
    if (gesture != self.bottomIndicatorDoubleTapGesture ||
        gesture.state != UIGestureRecognizerStateRecognized ||
        self.presentationMode != MFSmallWindowShellPresentationModeLightweight ||
        [self lightweightPanTransitionActive]) {
        return;
    }
    self.lastInteraction =
        @"lightweight-white-bar-double-tap-close-keepalive-requested";
    [self emitInteractionEvent:self.lastInteraction details:@{}];
    if (self.closeRequestHandler != nil) {
        // One recognized double tap owns one routed close request. A terminal
        // rollback refreshes the stable Lightweight interaction regions.
        self.bottomIndicatorDoubleTapGesture.enabled = NO;
        self.closeRequestHandler();
    }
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
        self.edgeHiddenDragStartCenter = self.edgeHiddenControl.center;
        self.edgeRestoreIntentLatched = NO;
        self.lastInteraction = @"edge-hidden-inward-drag-began";
        return;
    }
    CGPoint translation = [gesture translationInView:self.overlayWindow];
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
        self.edgeHiddenControl.center = CGPointMake(
            self.edgeHiddenDragStartCenter.x +
                (self.compactOnLeft ? visualDistance : -visualDistance),
            self.edgeHiddenDragStartCenter.y
        );
        return;
    }
    if (gesture.state != UIGestureRecognizerStateEnded &&
        gesture.state != UIGestureRecognizerStateCancelled) {
        return;
    }
    CGPoint velocity = [gesture velocityInView:self.overlayWindow];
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
        self.edgeHiddenControl.center = self.edgeHiddenDragStartCenter;
        self.lastInteraction = @"edge-hidden-inward-drag-restore-mini";
        [self emitInteractionEvent:self.lastInteraction
                           details:@{
            @"translation": NSStringFromCGPoint(translation),
            @"velocity": NSStringFromCGPoint(velocity)
        }];
        self.restoreMinimizedRequestHandler();
        return;
    }
    [UIView animateWithDuration:0.16 animations:^{
        self.edgeHiddenControl.center = self.edgeHiddenDragStartCenter;
    }];
    self.lastInteraction = @"edge-hidden-inward-drag-cancelled";
}

- (CGFloat)defaultCompactCenterY {
    if (self.presentationGeometry.valid) {
        return [self overlayPointForPhysicalPoint:
            self.presentationGeometry.miniLeftCenter].y;
    }
    CGRect bounds = self.overlayWindow.bounds;
    UIEdgeInsets safeInsets = self.overlayWindow.safeAreaInsets;
    CGFloat halfHeight = self.shellView.bounds.size.height *
        MFSmallWindowCompactScale * 0.5;
    return CGRectGetMinY(bounds) + safeInsets.top + halfHeight + 12.0;
}

- (CGPoint)compactCenterForLeft:(BOOL)left preferredY:(CGFloat)preferredY {
    if (self.presentationGeometry.valid) {
        MFSmallWindowGeometryPoint physicalAnchor = left
            ? self.presentationGeometry.miniLeftCenter
            : self.presentationGeometry.miniRightCenter;
        if (preferredY > 0.0) {
            UIView *root = self.overlayWindow.rootViewController.view;
            UIScreen *screen = self.overlayWindow.screen ?: UIScreen.mainScreen;
            CGPoint localReference = CGPointMake(
                self.compactCenter.x, preferredY);
            CGPoint physicalReference = [root
                convertPoint:localReference
                toCoordinateSpace:screen.coordinateSpace];
            CGRect displayBounds = CGRectMake(
                self.presentationGeometry.displayBounds.x,
                self.presentationGeometry.displayBounds.y,
                self.presentationGeometry.displayBounds.width,
                self.presentationGeometry.displayBounds.height);
            CGFloat halfPhysicalHeight =
                self.presentationGeometry.shellSize.height *
                self.presentationGeometry.miniRoleScale * 0.5;
            CGFloat uniformScale = MIN(
                CGRectGetWidth(displayBounds) /
                    (self.presentationGeometry.displayLandscape
                        ? 852.0 : 393.0),
                CGRectGetHeight(displayBounds) /
                    (self.presentationGeometry.displayLandscape
                        ? 393.0 : 852.0));
            CGFloat minimumY = CGRectGetMinY(displayBounds) +
                halfPhysicalHeight + 12.0 * uniformScale;
            CGFloat maximumY = CGRectGetMaxY(displayBounds) -
                halfPhysicalHeight - 12.0 * uniformScale;
            physicalAnchor.y = MFClamp(
                physicalReference.y,
                minimumY,
                MAX(minimumY, maximumY));
        }
        return [self overlayPointForPhysicalPoint:physicalAnchor];
    }
    CGRect bounds = self.overlayWindow.bounds;
    UIEdgeInsets safeInsets = self.overlayWindow.safeAreaInsets;
    CGFloat halfWidth = self.shellView.bounds.size.width *
        MFSmallWindowCompactScale * 0.5;
    CGFloat halfHeight = self.shellView.bounds.size.height *
        MFSmallWindowCompactScale * 0.5;
    CGFloat leftX = CGRectGetMinX(bounds) + halfWidth + 10.0;
    CGFloat rightX = CGRectGetMaxX(bounds) - halfWidth - 10.0;
    CGFloat minimumY = [self defaultCompactCenterY];
    CGFloat maximumY = CGRectGetMaxY(bounds) - safeInsets.bottom -
        halfHeight - 12.0;
    CGFloat resolvedY = MFClamp(preferredY,
                               minimumY,
                               MAX(minimumY, maximumY));
    return CGPointMake(left ? leftX : MAX(leftX, rightX), resolvedY);
}

- (CGPoint)compactCenterForLeft:(BOOL)left {
    CGFloat preferredY = self.compactCenter.y > 0.0 ?
        self.compactCenter.y : [self defaultCompactCenterY];
    return [self compactCenterForLeft:left preferredY:preferredY];
}

- (CGPoint)clampedCompactDragCenter:(CGPoint)center {
    CGPoint leftAnchor = [self compactCenterForLeft:YES
                                         preferredY:center.y];
    CGPoint rightAnchor = [self compactCenterForLeft:NO
                                          preferredY:center.y];
    return CGPointMake(MFClamp(center.x,
                               leftAnchor.x,
                               rightAnchor.x),
                       leftAnchor.y);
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
        if (self.keyboardDismissRequestHandler != nil) {
            self.keyboardDismissRequestHandler();
        }
        self.compactDragStartCenter = self.shellView.center;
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
        self.shellView.center = [self clampedCompactDragCenter:CGPointMake(
            self.compactDragStartCenter.x + translation.x,
            self.compactDragStartCenter.y + translation.y
        )];
        self.lastInteraction = @"mini-system-owner-changed";
        return;
    }
    if (gesture.state == UIGestureRecognizerStateCancelled ||
        gesture.state == UIGestureRecognizerStateFailed) {
        CGPoint anchor = self.compactDragStartCenter;
        self.compactCenter = anchor;
        [UIView animateWithDuration:0.18 animations:^{
            self.shellView.center = anchor;
        }];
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

    CGPoint releasedCenter = self.shellView.center;
    MFSystemMiniGestureIntent intent = gesture.terminalIntent;
    if (intent == MFSystemMiniGestureIntentRestoreLightweight) {
        self.compactCenter = [self compactCenterForLeft:self.compactOnLeft
                                             preferredY:releasedCenter.y];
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
        self.shellView.center = self.compactDragStartCenter;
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
                                             preferredY:releasedCenter.y];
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
                                     preferredY:releasedCenter.y];
    self.compactOnLeft = targetLeft;
    self.persistedCompactSideValid = YES;
    self.compactCenter = anchor;
    [UIView animateWithDuration:0.18 animations:^{
        self.shellView.center = anchor;
    }];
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
        if (self.keyboardDismissRequestHandler != nil) {
            self.keyboardDismissRequestHandler();
        }
        self.dragStartCenter = self.shellView.center;
        self.lastInteraction = @"lightweight-top-drag-began";
        [self emitInteractionEvent:self.lastInteraction
                           details:@{
            @"shellFrame": NSStringFromCGRect(self.shellView.frame)
        }];
        return;
    }
    CGPoint translation = [gesture translationInView:self.overlayWindow];
    if (gesture.state == UIGestureRecognizerStateChanged) {
        self.shellView.center = CGPointMake(self.dragStartCenter.x + translation.x,
                                            self.dragStartCenter.y + translation.y);
        [self updateInteractionRegions];
        return;
    }
    if (gesture.state != UIGestureRecognizerStateEnded &&
        gesture.state != UIGestureRecognizerStateCancelled) {
        return;
    }
    if (gesture.state == UIGestureRecognizerStateCancelled) {
        [UIView animateWithDuration:0.18 animations:^{
            self.shellView.center = self.normalCenter;
            [self updateQuickSessionDockVisibilityAndLayout];
        }];
        self.lastInteraction = @"lightweight-top-drag-cancelled";
        [self updateInteractionRegions];
        [self emitInteractionEvent:self.lastInteraction details:@{}];
        return;
    }
    CGPoint clamped = [self clampedCenter:self.shellView.center
                                     scale:self.currentScale];
    [UIView animateWithDuration:0.18 animations:^{
        self.shellView.center = clamped;
        [self updateQuickSessionDockVisibilityAndLayout];
    }];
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
    CGPoint translation = [gesture translationInView:self.overlayWindow];
    CGSize shellSize = self.shellView.bounds.size;
    if (gesture.state == UIGestureRecognizerStateBegan) {
        self.resizeStartScale = self.currentScale;
        self.resizeStartCenter = self.shellView.center;
        CGFloat halfWidth = shellSize.width * self.currentScale * 0.5;
        CGFloat halfHeight = shellSize.height * self.currentScale * 0.5;
        self.resizeAnchor = CGPointMake(
            self.shellView.center.x + (fromLeft ? halfWidth : -halfWidth),
            self.shellView.center.y - halfHeight
        );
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
        CGRect bounds = self.overlayWindow.bounds;
        UIEdgeInsets safeInsets = self.overlayWindow.safeAreaInsets;
        CGFloat widthFit = (bounds.size.width - 16.0) / shellSize.width;
        CGFloat heightFit = (bounds.size.height - safeInsets.top -
            safeInsets.bottom - 16.0) / shellSize.height;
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
        self.shellView.center = CGPointMake(
            self.resizeAnchor.x + (fromLeft ? -halfWidth : halfWidth),
            self.resizeAnchor.y + halfHeight
        );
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
        self.shellView.center = self.resizeStartCenter;
        self.shellView.transform = [self shellTransformForScale:
            self.resizeStartScale];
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

- (void)handleBottomActionDrag:(UIPanGestureRecognizer *)gesture {
    if (self.shellView == nil) {
        return;
    }
    CGPoint translation = [gesture translationInView:self.overlayWindow];
    if (gesture.state == UIGestureRecognizerStateBegan) {
        self.bottomThresholdState = MFSmallWindowBottomThresholdStateNone;
        [self updateQuickSessionDockVisibilityAndLayout];
        [self.bottomThresholdFeedback prepare];
        self.lastInteraction = @"lightweight-bottom-transition-began";
        [self emitInteractionEvent:self.lastInteraction
                           details:@{
            @"regionFrame": NSStringFromCGRect(
                self.bottomInteractionView.frame
            ),
            @"startScale": @(self.currentScale)
        }];
        return;
    }
    if (gesture.state == UIGestureRecognizerStateChanged) {
        [self updateBottomThresholdForTranslation:translation];
        CGFloat fullscreenProgress = MFClamp(translation.y / 64.0, 0.0, 1.0);
        CGFloat miniProgress = MFClamp(-translation.y / 64.0, 0.0, 1.0);
        CGFloat committedProgress = MFSmallWindowLightweightTransitionThreshold /
            64.0;
        if (self.bottomThresholdState ==
                MFSmallWindowBottomThresholdStateFullscreen) {
            fullscreenProgress = MAX(fullscreenProgress, committedProgress);
        } else if (self.bottomThresholdState ==
                MFSmallWindowBottomThresholdStateMini) {
            miniProgress = MAX(miniProgress, committedProgress);
        }
        CGFloat previewScale = self.currentScale *
            (1.0 + fullscreenProgress * 0.05 - miniProgress * 0.04);
        self.shellView.transform = [self shellTransformForScale:previewScale];
        return;
    }
    if (gesture.state != UIGestureRecognizerStateEnded &&
        gesture.state != UIGestureRecognizerStateCancelled) {
        return;
    }
    CGPoint velocity = [gesture velocityInView:self.overlayWindow];
    if (gesture.state == UIGestureRecognizerStateEnded) {
        [self updateBottomThresholdForTranslation:translation];
    }
    MFSmallWindowBottomAction action = gesture.state ==
        UIGestureRecognizerStateEnded
        ? (MFSmallWindowBottomAction)self.bottomThresholdState
        : MFSmallWindowBottomActionNone;
    BOOL intentLatched = action != MFSmallWindowBottomActionNone;
    self.bottomThresholdState = MFSmallWindowBottomThresholdStateNone;
    NSString *actionName = action == MFSmallWindowBottomActionFullscreen ?
        @"fullscreen" : (action == MFSmallWindowBottomActionMini ?
        @"mini" : @"none");
    [self emitInteractionEvent:@"bottom-action-released"
                       details:@{
        @"action": actionName,
        @"intentLatched": @(intentLatched),
        @"translation": NSStringFromCGPoint(translation),
        @"velocity": NSStringFromCGPoint(velocity)
    }];
    if (action == MFSmallWindowBottomActionFullscreen &&
        self.fullscreenRequestHandler != nil) {
        self.shellView.transform = [self shellTransformForScale:
            self.currentScale];
        self.shellView.alpha = 1.0;
        self.lastInteraction = @"bottom-down-fullscreen-requested";
        self.fullscreenRequestHandler();
        [self updateQuickSessionDockVisibilityAndLayout];
        return;
    }
    if (action == MFSmallWindowBottomActionMini &&
        self.minimizeRequestHandler != nil) {
        self.shellView.transform = [self shellTransformForScale:
            self.currentScale];
        self.shellView.alpha = 1.0;
        CGPoint releaseLocation = [gesture locationInView:self.overlayWindow];
        self.pendingCompactOnLeft = releaseLocation.x <
            CGRectGetMidX(self.overlayWindow.bounds);
        self.pendingCompactSideValid = YES;
        self.lastInteraction = self.pendingCompactOnLeft
            ? @"lightweight-bottom-up-mini-left-requested"
            : @"lightweight-bottom-up-mini-right-requested";
        [self emitInteractionEvent:self.lastInteraction details:@{
            @"releaseLocation": NSStringFromCGPoint(releaseLocation)
        }];
        self.minimizeRequestHandler();
        [self updateQuickSessionDockVisibilityAndLayout];
        return;
    }
    [UIView animateWithDuration:0.16 animations:^{
        self.shellView.transform = [self shellTransformForScale:
            self.currentScale];
        self.shellView.alpha = 1.0;
    }];
    self.lastInteraction = @"bottom-action-cancelled";
    [self updateInteractionRegions];
}

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gestureRecognizer {
    if (gestureRecognizer == self.bottomIndicatorDoubleTapGesture) {
        return self.presentationMode ==
                MFSmallWindowShellPresentationModeLightweight &&
            ![self lightweightPanTransitionActive];
    }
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
    if (gestureRecognizer == self.bottomActionGesture) {
        // Direction and threshold are decided from the full sticky gesture
        // trajectory. Do not reject a slow white-bar drag from its first
        // velocity sample.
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
    if (gestureRecognizer == self.bottomIndicatorDoubleTapGesture) {
        return self.presentationMode ==
                MFSmallWindowShellPresentationModeLightweight &&
            ![self lightweightPanTransitionActive] &&
            CGRectContainsPoint(
                [self bottomIndicatorDoubleTapHitFrame], location);
    }
    if (gestureRecognizer == self.topDragGesture) {
        return CGRectContainsPoint(self.topInteractionView.frame, location);
    }
    if (gestureRecognizer == self.bottomActionGesture) {
        return CGRectContainsPoint(self.bottomInteractionView.frame, location);
    }
    if (gestureRecognizer == self.bottomLeftResizeGesture) {
        return CGRectContainsPoint(self.bottomLeftResizeInteractionView.frame,
                                   location) ||
            CGRectContainsPoint(
                self.bottomLeftResizeHorizontalInteractionView.frame,
                location);
    }
    if (gestureRecognizer == self.bottomRightResizeGesture) {
        return CGRectContainsPoint(self.bottomRightResizeInteractionView.frame,
                                   location) ||
            CGRectContainsPoint(
                self.bottomRightResizeHorizontalInteractionView.frame,
                location);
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
    UIView *presenterPresentationView = MFShellReadPresentationView(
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
    BOOL hostVisibleGeometry = MFShellViewHasVisibleGeometry(
        shellHost,
        overlayWindow,
        &hostFrameInWindow
    );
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
        hostVisibleGeometry && hostLayerVisible;

    NSDictionary<NSString *, id> *clientSurfaceEvidence =
        MFShellClientSurfaceEvidence(shellHost);
    NSDictionary<NSString *, id> *nativeContentSurfaceEvidence =
        MFShellClientSurfaceEvidence(expectedNativeContentView);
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
         MFShellClassDescribesClientSurface(nativeContentLayer.class));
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
    if (!hostVisibleGeometry) {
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
            MFShellObjectToken(containedPresentationView),
        @"dualCanvasObjectsAvailable": @(dualCanvasObjectsAvailable),
        @"nativeContentBelongsToControllerRoot": @(
            nativeContentBelongsToControllerRoot),
        @"controllerOwnerIdentityVerified": @(
            controllerOwnerIdentityVerified),
        @"expectedSceneViewControllerClass":
            expectedSceneViewController == nil ? @"" :
                NSStringFromClass([expectedSceneViewController class]),
        @"expectedSceneViewControllerToken":
            MFShellObjectToken(expectedSceneViewController),
        @"expectedControllerRootViewToken":
            MFShellObjectToken(expectedControllerRootView),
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
            MFShellObjectToken(controllerRootWindow),
        @"nativeContentViewToken":
            MFShellObjectToken(expectedNativeContentView),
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
            MFShellObjectToken(nativeContentWindow),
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
        @"expectedPresenterToken": MFShellObjectToken(expectedPresenter),
        @"expectedHostToken": MFShellObjectToken(expectedHost),
        @"presenterPresentationViewToken":
            MFShellObjectToken(presenterPresentationView),
        @"shellHostToken": MFShellObjectToken(shellHost),
        @"expectedWindowToken": MFShellObjectToken(overlayWindow),
        @"hostWindowToken": MFShellObjectToken(hostWindow),
        @"expectedSuperviewToken": MFShellObjectToken(expectedSuperview),
        @"hostSuperviewToken": MFShellObjectToken(hostSuperview),
        @"shellToken": MFShellObjectToken(self.shellView),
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
        @"hostFrame": shellHost == nil ? @"" :
            NSStringFromCGRect(shellHost.frame),
        @"hostBounds": shellHost == nil ? @"" :
            NSStringFromCGRect(shellHost.bounds),
        @"hostFrameInOverlayWindow": CGRectIsNull(hostFrameInWindow) ? @"" :
            NSStringFromCGRect(hostFrameInWindow),
        @"hostHidden": @(shellHost == nil ? YES : shellHost.hidden),
        @"hostAlpha": @(shellHost == nil ? -1.0 : shellHost.alpha),
        @"hostLayerVisible": @(hostLayerVisible),
        @"hostLayerToken": MFShellObjectToken(hostLayer),
        @"hostLayerClass": hostLayer == nil ? @"" :
            NSStringFromClass(hostLayer.class),
        @"hostLayerSublayerCount": @(hostLayer.sublayers.count),
        @"hostLayerContentsAvailable": @(hostLayer.contents != nil),
        @"hostPresentationLayerToken":
            MFShellObjectToken(hostPresentationLayer),
        @"hostPresentationLayerAvailable": @(hostPresentationLayer != nil),
        @"hostPresentationLayerFrame": hostPresentationLayer == nil ? @"" :
            NSStringFromCGRect(hostPresentationLayer.frame),
        @"hostPresentationLayerOpacity": hostPresentationLayer == nil ?
            @(-1) : @(hostPresentationLayer.opacity),
        @"hostLayerTree": hostLayer == nil ? @{} :
            MFShellLayerSnapshot(hostLayer, 3),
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
        @"overlayToken": MFShellObjectToken(self.overlayWindow),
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
            self.bottomIndicatorDoubleTapGesture != nil &&
            self.bottomIndicatorDoubleTapGesture.enabled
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
        @"hostSubviewClasses": MFSubviewClassNames(hostView),
        @"hostFrame": hostView == nil ? @"" : NSStringFromCGRect(hostView.frame),
        @"hostBounds": hostView == nil ? @"" : NSStringFromCGRect(hostView.bounds),
        @"hostWindowAttached": @(hostView.window != nil),
        @"hostTransform": hostView == nil ? @"" :
            NSStringFromCGAffineTransform(hostView.transform),
        @"hostAlpha": @(hostView == nil ? -1.0 : hostView.alpha),
        @"hostHidden": @(hostView == nil ? YES : hostView.hidden),
        @"hostUserInteractionEnabled": @(hostInteractionEnabled),
        @"hostLayerTree": hostView == nil ? @{} :
            MFShellLayerSnapshot(hostView.layer, 2),
        @"contentCardLayerTree": self.contentCardView == nil ? @{} :
            MFShellLayerSnapshot(self.contentCardView.layer, 1),
        @"shellLayerTree": self.shellView == nil ? @{} :
            MFShellLayerSnapshot(self.shellView.layer, 1)
    };
}

@end
