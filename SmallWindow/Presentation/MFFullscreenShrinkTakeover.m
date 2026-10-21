#import "MFFullscreenShrinkTakeover.h"
#import "Runtime/MFLiveObjects.h"
#import "../../Runtime/MFVerboseLogging.h"

#import <QuartzCore/QuartzCore.h>
#include <math.h>

#import "MFHomeGestureContinuation.h"
#import "MFOpenTimeline.h"
#import "MFPassThroughWindow.h"
#import "MFSmallWindowEnvironment.h"
#import "MFSmallWindowInstalledOrientationPolicy.h"
#import "MFSmallWindowInteractiveShrink.h"
#import "MFSmallWindowMotion.h"
#import "MFSmallWindowOrientationGeometry.h"
#import "MFSmallWindowPresentationGeometry.h"

typedef NS_ENUM(NSUInteger, MFFullscreenShrinkTakeoverPhase) {
    MFFullscreenShrinkTakeoverPhaseIdle = 0,
    MFFullscreenShrinkTakeoverPhaseTracking,
    MFFullscreenShrinkTakeoverPhaseHandedOver
};

// The live window normally adopts the card ~0.1 s after the commit.
static CFTimeInterval const MFFullscreenShrinkTakeoverHandoverDeadline = 0.9;
// SpringBoard reaches the Home underlay well inside this after a hand-over.
static CFTimeInterval const MFFullscreenShrinkTakeoverRestoreDeadline = 1.6;
// Visible shadow of the floating card at the commit size, in points.
static CGFloat const MFFullscreenShrinkTakeoverShadowRadius = 16.0;
static CGFloat const MFFullscreenShrinkTakeoverShadowOffset = 7.0;
// Pre-commit samples of the system card, for its velocity at the commit.
enum { MFFullscreenShrinkTakeoverSourceSampleCount = 4 };
// Samples closer than two frames read the same drawn pose (zero velocity).
static CFTimeInterval const MFFullscreenShrinkTakeoverSourceSampleMinimumGap = 0.03;
static CFTimeInterval const MFFullscreenShrinkTakeoverSourceSampleMaximumGap = 0.25;
static NSString *const MFFullscreenShrinkTakeoverPositionKey = @"mf-takeover-position";
static NSString *const MFFullscreenShrinkTakeoverTransformKey = @"mf-takeover-transform";

@interface MFFullscreenShrinkTakeoverTickTarget : NSObject
@property (nonatomic, weak) MFFullscreenShrinkTakeover *owner;
- (void)tick:(CADisplayLink *)link;
@end

// One hidden system layer. Its mask is restored only while ours is installed,
// so a mask SpringBoard set in the meantime is never undone.
@interface MFFullscreenShrinkTakeoverHiddenLayer : NSObject
@property (nonatomic, strong) CALayer *layer;
@property (nonatomic, strong, nullable) CALayer *previousMask;
@property (nonatomic, strong) CALayer *ownMask;
@end
@implementation MFFullscreenShrinkTakeoverHiddenLayer
@end

// Without SpringBoard's Home gesture in flight the pipeline asks for Home
// itself, and SpringBoard turns its Home screen to portrait with the bare
// window rotation while the system card is already hidden: the uncovered
// part of the screen is black. A still of the App, pinned to the physical
// screen, stays under the card through that turn and then fades to Home.
static CFTimeInterval const MFFullscreenShrinkTakeoverBackdropHold = 0.45;
static CFTimeInterval const MFFullscreenShrinkTakeoverBackdropFade = 0.25;

static CGAffineTransform MFFullscreenShrinkTakeoverAffine(id<UICoordinateSpace> from, id<UICoordinateSpace> to) {
    CGPoint o = [from convertPoint:CGPointZero toCoordinateSpace:to];
    CGPoint x = [from convertPoint:CGPointMake(1, 0) toCoordinateSpace:to];
    CGPoint y = [from convertPoint:CGPointMake(0, 1) toCoordinateSpace:to];
    return CGAffineTransformMake(x.x - o.x, x.y - o.y, y.x - o.x, y.y - o.y, o.x, o.y);
}

// The takeover window's root view: it may turn with the display, and says so.
@interface MFFullscreenShrinkTakeoverCanvas : UIView
@property (nonatomic, copy, nullable) void (^layoutHandler)(MFFullscreenShrinkTakeoverCanvas *canvas);
@end
@implementation MFFullscreenShrinkTakeoverCanvas
MF_LIVE_OBJECTS_TRACK(MFFullscreenShrinkTakeoverCanvas)
- (void)layoutSubviews {
    [super layoutSubviews];
    if (self.layoutHandler) self.layoutHandler(self);
}
@end

// 464 (B34 residual): the takeover window never rotates with UIKit, like the
// launcher (458), the shell overlay (461) and the keyboard carrier (463). The
// backdrop and the replica are placed through the fixed coordinate space
// already; a locked window removes the two-part rotation animation during a
// shrink and the frame taken from SpringBoard's main scene coordinate space,
// which lagged the display on the device.
@interface MFFullscreenShrinkTakeoverRootController : UIViewController
@end
@implementation MFFullscreenShrinkTakeoverRootController
- (UIInterfaceOrientationMask)supportedInterfaceOrientations {
    return UIInterfaceOrientationMaskPortrait;
}
- (BOOL)shouldAutorotate {
    return NO;
}
@end

@interface MFFullscreenShrinkTakeover ()
@property (nonatomic, assign, readwrite, getter=isActive) BOOL active;
@property (nonatomic, strong, nullable) UIView *backdropView;
@property (nonatomic, assign) CGAffineTransform backdropSourceToFixed;
@property (nonatomic, assign) CGRect backdropSourceBounds;
@property (nonatomic, assign) NSUInteger backdropGeneration;
@property (nonatomic, assign) MFFullscreenShrinkTakeoverPhase phase;
@property (nonatomic, strong, nullable) MFPassThroughWindow *window;
@property (nonatomic, strong, nullable) UIView *replicaView;
@property (nonatomic, strong, nullable) UIView *replicaClipView;
@property (nonatomic, strong, nullable) CADisplayLink *displayLink;
@property (nonatomic, strong) MFFullscreenShrinkTakeoverTickTarget *tickTarget;
@property (nonatomic, strong, nullable) MFSmallWindowInteractiveShrink *interaction;
@property (nonatomic, weak, nullable) id recognizer;
@property (nonatomic, assign) NSUInteger intentSequence;
@property (nonatomic, weak, nullable) UIView *sourceView;
@property (nonatomic, strong) NSMutableArray<MFFullscreenShrinkTakeoverHiddenLayer *> *hiddenLayers;
@property (nonatomic, assign) CFTimeInterval beganAt, handedOverAt;
@property (nonatomic, copy) NSString *cardRoute;
@property (nonatomic, copy) NSString *lastEndReason;
@property (nonatomic, assign) NSUInteger beganCount, handoverCount, cancelCount, rehiddenCount;
@property (nonatomic, copy, nullable) dispatch_block_t systemGestureRelease;
@property (nonatomic, copy, nullable) dispatch_block_t endedHandler;
@property (nonatomic, assign) BOOL continuesHome;
@property (nonatomic, assign) CFTimeInterval lastTickAt;
@property (nonatomic, assign) CFTimeInterval maxFrameGap;
@property (nonatomic, assign) NSUInteger slowFrameCount, frameCount;
@property (nonatomic, assign) NSUInteger planCount;
@property (nonatomic, assign, readwrite) BOOL systemGestureInFlight;
@property (nonatomic, weak, nullable) UIView *sourceSampleView;
@property (nonatomic, assign) NSUInteger sourceSampleCount;
- (void)tick:(CADisplayLink *)link;
@end

@implementation MFFullscreenShrinkTakeoverTickTarget
- (void)tick:(CADisplayLink *)link { [self.owner tick:link]; }
@end

static CGFloat MFFullscreenShrinkTakeoverVisibleScale(UIView *view) {
    UIWindow *window = view.window;
    if (window == nil || view.bounds.size.width <= 0) return 0;
    CALayer *layer = view.layer.presentationLayer ?: view.layer;
    CALayer *windowLayer = window.layer.presentationLayer ?: window.layer;
    CGPoint a = [layer convertPoint:CGPointMake(CGRectGetMinX(view.bounds), CGRectGetMinY(view.bounds)) toLayer:windowLayer];
    CGPoint b = [layer convertPoint:CGPointMake(CGRectGetMaxX(view.bounds), CGRectGetMinY(view.bounds)) toLayer:windowLayer];
    CGFloat scale = hypot(b.x - a.x, b.y - a.y) / view.bounds.size.width;
    return isfinite(scale) ? scale : 0;
}

// The one container that draws this App's card (content, clip and shadow).
// SpringBoard names it per switcher item; otherwise the outermost ancestor
// that is still smaller than the display on screen is the card.
static UIView *MFFullscreenShrinkTakeoverCardRoot(UIView *source, NSString **routeOut) {
    UIWindow *window = source.window;
    if (window == nil) return nil;
    UIView *itemContainer = nil, *pageView = nil;
    for (UIView *view = source.superview; view != nil && view != window; view = view.superview) {
        NSString *name = NSStringFromClass(view.class);
        if ([name containsString:@"SwitcherItemContainer"]) itemContainer = view;
        else if ([name containsString:@"SwitcherPageView"]) pageView = view;
    }
    if (itemContainer != nil || pageView != nil) {
        UIView *root = itemContainer ?: pageView;
        if (routeOut) *routeOut = NSStringFromClass(root.class);
        return root;
    }
    CGRect display = window.screen.bounds;
    CGFloat displayWidth = MIN(CGRectGetWidth(display), CGRectGetHeight(display));
    UIView *candidate = nil;
    for (UIView *view = source; view != nil && view != window; view = view.superview) {
        CGFloat visibleWidth = MFFullscreenShrinkTakeoverVisibleScale(view) * view.bounds.size.width;
        if (visibleWidth <= 0 || visibleWidth >= displayWidth * 0.92) break;
        candidate = view;
    }
    if (routeOut) *routeOut = candidate == nil ? @"unresolved" : @"card-sized-ancestor";
    return candidate;
}

static CGFloat MFFullscreenShrinkTakeoverVisibleCornerRadius(UIView *source, UIView *cardRoot) {
    for (UIView *view = source; view != nil; view = view.superview) {
        CALayer *layer = view.layer.presentationLayer ?: view.layer;
        if (layer.cornerRadius > 0.5 && (view.clipsToBounds || layer.masksToBounds)) {
            return layer.cornerRadius * MFFullscreenShrinkTakeoverVisibleScale(view);
        }
        if (view == cardRoot) break;
    }
    return 0;
}

static NSString *MFFullscreenShrinkTakeoverAncestry(UIView *source) {
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    for (UIView *view = source; view != nil && names.count < 14; view = view.superview) {
        [names addObject:NSStringFromClass(view.class)];
    }
    return [names componentsJoinedByString:@">"];
}

@implementation MFFullscreenShrinkTakeover {
    CFTimeInterval _sourceSampleTimes[MFFullscreenShrinkTakeoverSourceSampleCount];
    CGPoint _sourceSampleCenters[MFFullscreenShrinkTakeoverSourceSampleCount];
    CGFloat _sourceSampleWidths[MFFullscreenShrinkTakeoverSourceSampleCount];
}
MF_LIVE_OBJECTS_TRACK(MFFullscreenShrinkTakeover)

+ (instancetype)sharedTakeover {
    static MFFullscreenShrinkTakeover *takeover;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ takeover = [self new]; });
    return takeover;
}

- (instancetype)init {
    self = [super init];
    if (self != nil) {
        _tickTarget = [MFFullscreenShrinkTakeoverTickTarget new];
        _tickTarget.owner = self;
        _hiddenLayers = [NSMutableArray array];
        _cardRoute = @"";
        _lastEndReason = @"";
    }
    return self;
}

- (MFPassThroughWindow *)ensureWindow {
    UIWindowScene *scene = MFMainSpringBoardWindowScene();
    if (scene == nil) return nil;
    UIScreen *screen = scene.screen ?: UIScreen.mainScreen;
    CGRect fixedBounds = screen.fixedCoordinateSpace.bounds;
    if (CGRectIsEmpty(fixedBounds)) return nil;
    if (self.window == nil || self.window.windowScene != scene) {
        MFPassThroughWindow *window = [[MFPassThroughWindow alloc] initWithWindowScene:scene];
        window.backgroundColor = UIColor.clearColor;
        window.userInteractionEnabled = NO;
        MFFullscreenShrinkTakeoverRootController *root = [MFFullscreenShrinkTakeoverRootController new];
        MFFullscreenShrinkTakeoverCanvas *canvas =
            [[MFFullscreenShrinkTakeoverCanvas alloc] initWithFrame:fixedBounds];
        canvas.backgroundColor = UIColor.clearColor;
        canvas.userInteractionEnabled = NO;
        __weak typeof(self) weakSelf = self;
        canvas.layoutHandler = ^(MFFullscreenShrinkTakeoverCanvas *laidOut) { [weakSelf layoutBackdropInCanvas:laidOut]; };
        root.view = canvas;
        window.rootViewController = root;
        window.passThroughBackgroundView = canvas;
        self.window = window;
    }
    if (!CGRectEqualToRect(self.window.frame, fixedBounds)) self.window.frame = fixedBounds;
    self.window.windowLevel = MFSmallWindowStablePresentationBaseWindowLevel();
    return self.window;
}

// Keeps the backdrop's pixels on the physical screen area they came from,
// whatever the canvas's orientation now is (as the hand-off curtain does).
- (void)layoutBackdropInCanvas:(UIView *)canvas {
    UIView *backdrop = self.backdropView;
    UIScreen *screen = self.window.screen;
    if (backdrop == nil || canvas == nil || screen == nil || backdrop.superview != canvas) return;
    CGAffineTransform m = CGAffineTransformConcat(self.backdropSourceToFixed,
        MFFullscreenShrinkTakeoverAffine(screen.fixedCoordinateSpace, canvas));
    CGRect bounds = self.backdropSourceBounds;
    backdrop.bounds = bounds;
    backdrop.transform = CGAffineTransformMake(m.a, m.b, m.c, m.d, 0, 0);
    backdrop.center = CGPointApplyAffineTransform(CGPointMake(CGRectGetMidX(bounds), CGRectGetMidY(bounds)), m);
}

- (void)installBackdropFromSourceView:(UIView *)sourceView inCanvas:(UIView *)canvas {
    UIView *backdrop = [sourceView snapshotViewAfterScreenUpdates:NO];
    if (backdrop == nil) return;
    MFLiveSystemObjectTrack(backdrop, @"takeoverBackdrop");
    backdrop.userInteractionEnabled = NO;
    self.backdropSourceToFixed = MFFullscreenShrinkTakeoverAffine(sourceView, sourceView.window.screen.fixedCoordinateSpace);
    self.backdropSourceBounds = sourceView.bounds;
    self.backdropView = backdrop;
    self.backdropGeneration += 1;
    [canvas insertSubview:backdrop atIndex:0];
    [self layoutBackdropInCanvas:canvas];
}

- (void)dropBackdropAnimated:(BOOL)animated reason:(NSString *)reason {
    UIView *backdrop = self.backdropView;
    if (backdrop == nil) return;
    self.backdropView = nil;
    self.backdropGeneration += 1;
    UIWindow *window = self.window;
    void (^removed)(void) = ^{
        [backdrop removeFromSuperview];
        if (!self.active && window.rootViewController.view.subviews.count == 0) window.hidden = YES;
    };
    NSLog(@"[MeiFlow] fullscreen-shrink-takeover stage=backdrop-dropped-v379 reason=%@ animated=%d", reason ?: @"", animated);
    MFOpenTimelineMark(@"backdrop-drop");
    if (!animated || UIAccessibilityIsReduceMotionEnabled()) { removed(); return; }
    [UIView animateWithDuration:MFFullscreenShrinkTakeoverBackdropFade animations:^{ backdrop.alpha = 0; }
                     completion:^(__unused BOOL finished) { removed(); }];
}

// After the hand-over the backdrop outlives the Home screen's turn, then
// fades to it.
- (void)scheduleBackdropFadeAfterHandover {
    if (self.backdropView == nil) return;
    NSUInteger generation = self.backdropGeneration;
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(MFFullscreenShrinkTakeoverBackdropHold * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        __strong typeof(weakSelf) self = weakSelf;
        if (self == nil || self.backdropGeneration != generation) return;
        [self dropBackdropAnimated:YES reason:@"home-settled"];
    });
}

// The Mini card this gesture lands on, from the same geometry the live window
// will use, before that window exists. The live window corrects it exactly.
- (BOOL)predictMiniCardForBundleIdentifier:(NSString *)bundleIdentifier
                                anchorLeft:(BOOL)left
                                    center:(CGPoint *)centerOut
                                     width:(CGFloat *)widthOut
                                  rotation:(double *)rotationOut
                            sourceRotation:(double)sourceRotation
                                axisLength:(CGFloat *)axisOut {
    UIWindow *window = [self ensureWindow];
    UIScreen *screen = window.screen ?: UIScreen.mainScreen;
    // The geometry works in the display's current orientation; the path
    // model lives in the fixed space. Portrait content for a landscape
    // display is the fixed size; otherwise the display's own size.
    CGRect display = screen.coordinateSpace.bounds;
    CGRect fixedBounds = screen.fixedCoordinateSpace.bounds;
    if (window == nil || CGRectIsEmpty(display) || CGRectIsEmpty(fixedBounds)) return NO;
    BOOL displayLandscape = CGRectGetWidth(display) > CGRectGetHeight(display);
    CGRect safe = displayLandscape ? display : UIEdgeInsetsInsetRect(display, window.safeAreaInsets);
    CGSize content = fixedBounds.size;
    NSDictionary *policy = MFSmallWindowInstalledOrientationPolicy(bundleIdentifier, UIInterfaceOrientationPortrait);
    MFSmallWindowOrientationAspect aspect = (MFSmallWindowOrientationAspect)[policy[@"aspectValue"] integerValue];
    if ([policy[@"constrained"] boolValue] && aspect != MFSmallWindowOrientationAspectUnresolved) {
        MFSmallWindowOrientationSize oriented = MFSmallWindowOrientationSizeForAspect(
            (MFSmallWindowOrientationSize){fixedBounds.size.width, fixedBounds.size.height}, aspect);
        if (oriented.width > 0 && oriented.height > 0) content = CGSizeMake(oriented.width, oriented.height);
    } else if (displayLandscape) {
        content = CGSizeMake(fixedBounds.size.height, fixedBounds.size.width);
    }
    NSString *miniKey = content.width > content.height ? @"LandscapeMiniCenterYRatio" : @"MiniCenterYRatio";
    MFSmallWindowPresentationGeometry geometry = MFSmallWindowCalculatePresentationGeometry(
        (MFSmallWindowGeometryRect){display.origin.x, display.origin.y, display.size.width, display.size.height},
        (MFSmallWindowGeometryRect){safe.origin.x, safe.origin.y, safe.size.width, safe.size.height},
        (MFSmallWindowGeometrySize){content.width, content.height},
        MFSmallWindowGlobalGeometryPreferenceCGFloat(@"Scale", bundleIdentifier, 1.0),
        MFSmallWindowGlobalGeometryPreferenceCGFloat(@"CenterXRatio", bundleIdentifier, 0.50),
        MFSmallWindowGlobalGeometryPreferenceCGFloat(@"CenterYRatio", bundleIdentifier, 0.50),
        MFSmallWindowGlobalGeometryPreferenceCGFloat(miniKey, bundleIdentifier, -1.0));
    if (!geometry.valid || geometry.miniRoleScale <= 0) return NO;
    MFSmallWindowGeometryPoint shellCenter = left ? geometry.miniLeftCenter : geometry.miniRightCenter;
    // The content card sits at the shell's top; the chrome below it.
    CGPoint displayCenter = CGPointMake(shellCenter.x + (geometry.contentSize.width - geometry.shellSize.width) * geometry.miniRoleScale * 0.5,
                                        shellCenter.y + (geometry.contentSize.height - geometry.shellSize.height) * geometry.miniRoleScale * 0.5);
    *centerOut = [screen.coordinateSpace convertPoint:displayCenter toCoordinateSpace:screen.fixedCoordinateSpace];
    *widthOut = geometry.contentSize.width * geometry.miniRoleScale;
    // A landscape workspace keeps the card as the scene is turned; the
    // portrait Home screen shows it upright.
    *rotationOut = displayLandscape ? sourceRotation : 0;
    *axisOut = CGRectGetHeight(display);
    return isfinite(centerOut->x) && isfinite(centerOut->y) && isfinite(*widthOut) && *widthOut > 1;
}

- (BOOL)beginWithInteraction:(MFSmallWindowInteractiveShrink *)interaction
                  sourceView:(UIView *)sourceView
                  recognizer:(id)recognizer
              intentSequence:(NSUInteger)intentSequence
              miniAnchorLeft:(BOOL)miniAnchorLeft {
    if (!NSThread.isMainThread) return NO;
    MFOpenTimelineBegin(interaction.bundleIdentifier ?: @"");
    if (self.active) [self finishWithReason:@"superseded"];
    [self dropBackdropAnimated:NO reason:@"superseded"];
    if (!interaction.grabActive || interaction.grabSourceView != sourceView || sourceView.window == nil) return NO;
    NSString *route = @"";
    UIView *cardRoot = MFFullscreenShrinkTakeoverCardRoot(sourceView, &route);
    UIView *snapshot = cardRoot == nil ? nil : [sourceView snapshotViewAfterScreenUpdates:NO];
    MFLiveSystemObjectTrack(snapshot, @"takeoverSnapshot");
    MFPassThroughWindow *window = snapshot == nil ? nil : [self ensureWindow];
    if (window == nil) {
        NSLog(@"[MeiFlow] fullscreen-shrink-takeover stage=unavailable-v358 cardRoute=%@ snapshot=%d window=0 ancestry=%@",
              route, snapshot != nil, MFFullscreenShrinkTakeoverAncestry(sourceView));
        return NO;
    }
    CGRect bounds = sourceView.bounds;
    CGFloat startScale = MAX(interaction.sourceWidth / MAX(bounds.size.width, 1), 0.01);
    // SpringBoard's Home gesture is in flight only if it has already shrunk
    // the card. An App that defers system gestures (games) shows only the
    // home indicator on the first swipe: nothing of SpringBoard's is moving,
    // and there is no gesture end to continue Home from.
    self.systemGestureInFlight = startScale < 0.97;
    CGFloat visibleRadius = MFFullscreenShrinkTakeoverVisibleCornerRadius(sourceView, cardRoot);
    interaction.sourceCornerRadius = visibleRadius;
    CGFloat localRadius = visibleRadius > 0 ? visibleRadius / startScale : 0;

    UIView *replica = [[UIView alloc] initWithFrame:bounds];
    replica.userInteractionEnabled = NO;
    replica.layer.shadowColor = UIColor.blackColor.CGColor;
    replica.layer.shadowOpacity = 0;
    replica.layer.shadowRadius = MFFullscreenShrinkTakeoverShadowRadius / startScale;
    replica.layer.shadowOffset = CGSizeMake(0, MFFullscreenShrinkTakeoverShadowOffset / startScale);
    replica.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:bounds cornerRadius:localRadius].CGPath;
    UIView *clip = [[UIView alloc] initWithFrame:bounds];
    clip.userInteractionEnabled = NO;
    clip.clipsToBounds = YES;
    clip.layer.cornerRadius = localRadius;
    clip.layer.cornerCurve = kCACornerCurveContinuous;
    snapshot.frame = bounds;
    snapshot.userInteractionEnabled = NO;
    [clip addSubview:snapshot];
    [replica addSubview:clip];

    self.interaction = interaction;
    self.recognizer = recognizer;
    self.intentSequence = intentSequence;
    self.sourceView = sourceView;
    self.replicaView = replica;
    self.replicaClipView = clip;
    self.cardRoute = route;
    self.beganAt = CACurrentMediaTime();
    self.lastTickAt = 0;self.maxFrameGap = 0;self.slowFrameCount = 0;self.frameCount = 0;
    self.planCount = 0;
    [self adoptSourceVelocityForView:sourceView interaction:interaction];
    CGPoint miniCenter = CGPointZero;CGFloat miniWidth = 0, axisLength = 0;double miniRotation = 0;
    BOOL predicted = [self predictMiniCardForBundleIdentifier:interaction.bundleIdentifier anchorLeft:miniAnchorLeft
                                                       center:&miniCenter width:&miniWidth rotation:&miniRotation
                                               sourceRotation:interaction.sourceRotation axisLength:&axisLength];
    if (predicted) [interaction setPathTargetCenter:miniCenter width:miniWidth rotation:miniRotation axisLength:axisLength];
    self.systemGestureRelease = nil;self.endedHandler = nil;self.continuesHome = NO;
    self.phase = MFFullscreenShrinkTakeoverPhaseTracking;
    self.active = YES;
    self.beganCount += 1;

    // Replica and hidden card change in one transaction: the same frame that
    // stops drawing the system card draws its exact copy.
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    if (!self.systemGestureInFlight) [self installBackdropFromSourceView:sourceView inCanvas:window.rootViewController.view];
    [window.rootViewController.view addSubview:replica];
    window.hidden = NO;
    [self applyReplicaAtTime:self.beganAt];
    [self hideLayerOfView:cardRoot];
    [CATransaction commit];

    CABasicAnimation *shadow = [CABasicAnimation animationWithKeyPath:@"shadowOpacity"];
    shadow.fromValue = @0;
    shadow.toValue = @(MF_SMALL_WINDOW_MOTION_SHADOW_OPACITY);
    shadow.duration = MF_SMALL_WINDOW_MOTION_FADE_DURATION;
    replica.layer.shadowOpacity = MF_SMALL_WINDOW_MOTION_SHADOW_OPACITY;
    [replica.layer addAnimation:shadow forKey:@"mf-takeover-shadow"];

    interaction.systemCardHidden = YES;
    [self retargetReplicaAtTime:CACurrentMediaTime()];
    __weak typeof(self) weakSelf = self;
    __weak MFSmallWindowInteractiveShrink *weakInteraction = interaction;
    interaction.liveHandoverHandler = ^{
        [weakSelf handOverInteraction:weakInteraction];
    };
    [self.displayLink invalidate];
    self.displayLink = [CADisplayLink displayLinkWithTarget:self.tickTarget selector:@selector(tick:)];
    [self.displayLink addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
    MFOpenTimelineMark(@"takeover-began");
    NSLog(@"[MeiFlow] fullscreen-shrink-takeover stage=began-v358 bundle=%@ cardRoute=%@ cardClass=%@ visibleWidth=%.1f visibleRadius=%.1f center=%@ systemGestureInFlight=%d sourceVelocity=(%.0f,%.0f) miniPredicted=%d mini=(%.1f,%.1f,%.1f) pathDistance=%.0f sourceRotation=%.2f frontLandscape=%ld backdrop=%d ancestry=%@",
          interaction.bundleIdentifier ?: @"", route, NSStringFromClass(cardRoot.class),
          interaction.sourceWidth, visibleRadius, NSStringFromCGPoint(interaction.sourceCenter), self.systemGestureInFlight,
          interaction.sourceVelocity.x, interaction.sourceVelocity.y, predicted, miniCenter.x, miniCenter.y, miniWidth,
          interaction.pathDistance, (double)interaction.sourceRotation, (long)MFLastLandscapeMainDisplayInterfaceOrientation(),
          self.backdropView != nil, MFFullscreenShrinkTakeoverAncestry(sourceView));
    return YES;
}

- (void)adoptSystemGestureWithRelease:(dispatch_block_t)release
                         continuesHome:(BOOL)continuesHome
                                 ended:(dispatch_block_t)ended {
    if (!self.active) {
        if (ended) ended();
        if (release) release();
        return;
    }
    self.systemGestureRelease = release;
    self.continuesHome = continuesHome;
    self.endedHandler = ended;
}

// Ends SpringBoard's gesture once, outside the caller's stack: SpringBoard runs
// its own transition synchronously from the assertion.
- (void)releaseSystemGestureContinuingHome:(BOOL)continuingHome reason:(NSString *)reason {
    dispatch_block_t release = self.systemGestureRelease;
    self.systemGestureRelease = nil;
    if (!continuingHome) [MFHomeGestureContinuation disarmWithReason:reason];
    if (release == nil) return;
    dispatch_async(dispatch_get_main_queue(), release);
}

- (void)prewarm {
    if (!NSThread.isMainThread || self.active) return;
    MFPassThroughWindow *window = [self ensureWindow];
    window.hidden = YES;
    [MFHomeGestureContinuation isAvailable];
}

- (MFSmallWindowInteractiveShrink *)interactionForRecognizer:(id)recognizer
                                              intentSequence:(NSUInteger)intentSequence {
    if (!self.active || self.phase != MFFullscreenShrinkTakeoverPhaseTracking ||
        recognizer == nil || self.recognizer != recognizer ||
        self.intentSequence != intentSequence) return nil;
    return self.interaction;
}

// Replica geometry for a fixed-space card center and visible width.
- (BOOL)replicaCenter:(CGPoint *)centerOut transform:(CGAffineTransform *)transformOut
       forFixedCenter:(CGPoint)center width:(CGFloat)width rotation:(double)rotation {
    UIView *replica = self.replicaView;
    UIView *root = self.window.rootViewController.view;
    id<UICoordinateSpace> fixed = self.window.screen.fixedCoordinateSpace;
    CGFloat scale = width / MAX(replica.bounds.size.width, 1);
    if (!isfinite(rotation)) rotation = self.interaction.sourceRotation;
    if (replica == nil || root == nil || fixed == nil || !isfinite(center.x) || !isfinite(center.y) ||
        !isfinite(scale) || scale <= 0) return NO;
    CGPoint origin = [root convertPoint:CGPointZero fromCoordinateSpace:fixed];
    double a = cos(rotation) * scale, b = sin(rotation) * scale;
    CGPoint x = [root convertPoint:CGPointMake(a, b) fromCoordinateSpace:fixed];
    CGPoint y = [root convertPoint:CGPointMake(-b, a) fromCoordinateSpace:fixed];
    *centerOut = [root convertPoint:center fromCoordinateSpace:fixed];
    *transformOut = CGAffineTransformMake(x.x - origin.x, x.y - origin.y,
                                          y.x - origin.x, y.y - origin.y, 0, 0);
    return YES;
}

- (void)applyReplicaAtTime:(CFTimeInterval)time {
    MFSmallWindowInteractiveShrink *interaction = self.interaction;
    CGPoint center = CGPointZero;CGAffineTransform transform = CGAffineTransformIdentity;
    if (![self replicaCenter:&center transform:&transform
              forFixedCenter:[interaction grabCenterAtTime:time]
                       width:[interaction grabWidthAtTime:time]
                    rotation:[interaction grabRotationAtTime:time]]) return;
    [self.replicaView.layer removeAnimationForKey:MFFullscreenShrinkTakeoverPositionKey];
    [self.replicaView.layer removeAnimationForKey:MFFullscreenShrinkTakeoverTransformKey];
    self.replicaView.center = center;
    self.replicaView.transform = transform;
}

// Plays the interaction's plan as keyframes pinned to the clock: whenever
// SpringBoard commits them, the screen shows the pose planned for that moment,
// and a later plan continues from exactly what is drawn.
- (void)playTrajectory:(NSArray<NSValue *> *)samples anchoredAt:(CFTimeInterval)anchor {
    UIView *replica = self.replicaView;
    if (replica == nil || samples.count < 2) return;
    NSMutableArray<NSValue *> *positions = [NSMutableArray arrayWithCapacity:samples.count];
    NSMutableArray<NSValue *> *transforms = [NSMutableArray arrayWithCapacity:samples.count];
    CGPoint lastCenter = CGPointZero;CGAffineTransform lastTransform = CGAffineTransformIdentity;
    for (NSValue *value in samples) {
        MFInteractiveShrinkCardSample sample;[value getValue:&sample];
        if (![self replicaCenter:&lastCenter transform:&lastTransform forFixedCenter:sample.center width:sample.width
                        rotation:sample.rotation]) return;
        [positions addObject:[NSValue valueWithCGPoint:lastCenter]];
        [transforms addObject:[NSValue valueWithCATransform3D:CATransform3DMakeAffineTransform(lastTransform)]];
    }
    CFTimeInterval beginTime = [replica.layer convertTime:anchor fromLayer:nil];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    replica.center = lastCenter;
    replica.transform = lastTransform;
    CAKeyframeAnimation *position = [CAKeyframeAnimation animationWithKeyPath:@"position"];
    position.values = positions;
    CAKeyframeAnimation *transform = [CAKeyframeAnimation animationWithKeyPath:@"transform"];
    transform.values = transforms;
    for (CAKeyframeAnimation *animation in @[position, transform]) {
        animation.calculationMode = kCAAnimationLinear;
        animation.duration = MFInteractiveShrinkPlanDuration;
        animation.beginTime = beginTime;
    }
    [replica.layer addAnimation:position forKey:MFFullscreenShrinkTakeoverPositionKey];
    [replica.layer addAnimation:transform forKey:MFFullscreenShrinkTakeoverTransformKey];
    [CATransaction commit];
}

// SpringBoard's main thread may not run for hundreds of ms while the live
// window is built, so the replica's motion is handed to the render server.
// Every touch or tick re-plans from what is drawn.
- (void)retargetReplicaAtTime:(CFTimeInterval)time {
    MFSmallWindowInteractiveShrink *interaction = self.interaction;
    NSArray<NSValue *> *samples = [interaction planTrajectoryAtTime:time];
    if (samples == nil) return;
    self.planCount += 1;
    [self playTrajectory:samples anchoredAt:time];
    [self logTraceStage:@"replica-plan" atTime:time];
}

// Where the replica is drawn right now, in fixed display coordinates.
- (BOOL)drawnReplicaCenter:(CGPoint *)centerOut width:(CGFloat *)widthOut {
    if (self.replicaView == nil) return NO;
    return [self.interaction drawnCardAtTime:CACurrentMediaTime() center:centerOut width:widthOut velocity:NULL];
}

// One line per plan, enough to lay a screen recording over the model:
// finger, its velocity, travel, and the drawn card. No content, no identity.
- (void)logTraceStage:(NSString *)stage atTime:(CFTimeInterval)time {
    MFSmallWindowInteractiveShrink *interaction = self.interaction;
    CGPoint center = CGPointZero, velocity = CGPointZero;CGFloat width = 0;
    [interaction drawnCardAtTime:time center:&center width:&width velocity:&velocity];
    MFVerboseLog(@"[MeiFlow] shrink-trace stage=%@ t=%.3f released=%d drawn=(%.1f,%.1f,%.1f) v=(%.0f,%.0f) plans=%lu",
          stage, time, interaction.grabReleased, center.x, center.y, width, velocity.x, velocity.y,
          (unsigned long)self.planCount);
}

// The system card's pose at a pre-commit touch. Two samples give the card's
// velocity, which the first plan continues: SpringBoard's card lags the
// finger, so the finger's own speed would kick it.
- (void)sampleSourceCardView:(UIView *)view {
    if (!NSThread.isMainThread || view == nil || self.active) return;
    CGPoint center = CGPointZero;CGFloat width = 0;
    if (![MFSmallWindowInteractiveShrink measureSourceView:view center:&center width:&width rotation:NULL failure:NULL]) return;
    CFTimeInterval now = CACurrentMediaTime();
    if (self.sourceSampleView != view) self.sourceSampleCount = 0;
    self.sourceSampleView = view;
    if (self.sourceSampleCount > 0 &&
        now - _sourceSampleTimes[self.sourceSampleCount - 1] < MFFullscreenShrinkTakeoverSourceSampleMinimumGap) return;
    if (self.sourceSampleCount == MFFullscreenShrinkTakeoverSourceSampleCount) {
        for (NSUInteger i = 1; i < MFFullscreenShrinkTakeoverSourceSampleCount; i++) {
            _sourceSampleTimes[i - 1] = _sourceSampleTimes[i];
            _sourceSampleCenters[i - 1] = _sourceSampleCenters[i];
            _sourceSampleWidths[i - 1] = _sourceSampleWidths[i];
        }
        self.sourceSampleCount -= 1;
    }
    _sourceSampleTimes[self.sourceSampleCount] = now;
    _sourceSampleCenters[self.sourceSampleCount] = center;
    _sourceSampleWidths[self.sourceSampleCount] = width;
    self.sourceSampleCount += 1;
}

- (void)adoptSourceVelocityForView:(UIView *)view interaction:(MFSmallWindowInteractiveShrink *)interaction {
    NSUInteger count = self.sourceSampleCount;
    self.sourceSampleCount = 0;
    if (view == nil || self.sourceSampleView != view || count < 2) return;
    // Over the whole window the velocity is a mean across several frames.
    CFTimeInterval dt = _sourceSampleTimes[count - 1] - _sourceSampleTimes[0];
    if (dt < MFFullscreenShrinkTakeoverSourceSampleMinimumGap || dt > MFFullscreenShrinkTakeoverSourceSampleMaximumGap) return;
    CGPoint a = _sourceSampleCenters[0], b = _sourceSampleCenters[count - 1];
    [interaction setSourceVelocity:CGPointMake((b.x - a.x) / dt, (b.y - a.y) / dt)
                         widthRate:(_sourceSampleWidths[count - 1] - _sourceSampleWidths[0]) / dt];
}

- (void)refreshReplica {
    if (!NSThread.isMainThread || !self.active ||
        self.phase != MFFullscreenShrinkTakeoverPhaseTracking) return;
    [self retargetReplicaAtTime:CACurrentMediaTime()];
}

- (void)hideLayerOfView:(UIView *)view {
    CALayer *layer = view.layer;
    if (layer == nil) return;
    for (MFFullscreenShrinkTakeoverHiddenLayer *hidden in self.hiddenLayers) {
        if (hidden.layer == layer) return;
    }
    MFFullscreenShrinkTakeoverHiddenLayer *hidden = [MFFullscreenShrinkTakeoverHiddenLayer new];
    hidden.layer = layer;
    hidden.previousMask = layer.mask;
    // An empty mask removes the card, its clip and its shadow from the render
    // tree without touching hidden/alpha, which SpringBoard animates itself.
    hidden.ownMask = [CALayer layer];
    hidden.ownMask.frame = CGRectZero;
    layer.mask = hidden.ownMask;
    [self.hiddenLayers addObject:hidden];
}

- (void)restoreHiddenLayers {
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    for (MFFullscreenShrinkTakeoverHiddenLayer *hidden in self.hiddenLayers) {
        if (hidden.layer.mask == hidden.ownMask) hidden.layer.mask = hidden.previousMask;
    }
    [CATransaction commit];
    [self.hiddenLayers removeAllObjects];
}

- (BOOL)viewIsUnderHiddenLayer:(UIView *)view {
    for (UIView *ancestor = view; ancestor != nil; ancestor = ancestor.superview) {
        for (MFFullscreenShrinkTakeoverHiddenLayer *hidden in self.hiddenLayers) {
            if (hidden.layer == ancestor.layer && ancestor.layer.mask == hidden.ownMask) return YES;
        }
    }
    return NO;
}

// SpringBoard may move the live scene view into a new card while it settles
// the cancelled gesture; that card is the same App and stays hidden too. If
// the new container already fills the display, at least the App's own pixels
// stay off screen.
- (void)keepSystemCardHidden {
    UIView *source = self.sourceView;
    if (source.window == nil || [self viewIsUnderHiddenLayer:source]) return;
    NSString *route = @"";
    UIView *cardRoot = MFFullscreenShrinkTakeoverCardRoot(source, &route) ?: source;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    [self hideLayerOfView:cardRoot];
    [CATransaction commit];
    self.rehiddenCount += 1;
    NSLog(@"[MeiFlow] fullscreen-shrink-takeover stage=card-rehidden-v358 phase=%lu route=%@ cardClass=%@ ancestry=%@",
          (unsigned long)self.phase, route, NSStringFromClass(cardRoot.class),
          MFFullscreenShrinkTakeoverAncestry(source));
}

- (BOOL)systemCardLeftScreen {
    UIView *source = self.sourceView;
    UIWindow *window = source.window;
    return source == nil || window == nil || window.hidden || window.alpha <= 0.01;
}

- (void)handOverInteraction:(MFSmallWindowInteractiveShrink *)interaction {
    if (!self.active || self.phase != MFFullscreenShrinkTakeoverPhaseTracking ||
        interaction == nil || interaction != self.interaction) return;
    // The live window drew this exact pose in the current transaction.
    [self.replicaView removeFromSuperview];
    self.replicaView = nil;
    self.replicaClipView = nil;
    if (self.backdropView == nil) self.window.hidden = YES;
    else [self scheduleBackdropFadeAfterHandover];
    self.phase = MFFullscreenShrinkTakeoverPhaseHandedOver;
    self.handedOverAt = CACurrentMediaTime();
    self.handoverCount += 1;
    // The live card is on screen: SpringBoard may now finish its gesture.
    [self releaseSystemGestureContinuingHome:self.continuesHome reason:@"handed-over"];
    [self logTraceStage:@"handover" atTime:self.handedOverAt];
    MFOpenTimelineMark(@"handover");
    MFOpenTimelineFlush(@"handover");
    // From here SpringBoard animates Home behind the landing card; the main
    // thread must stay free for it.
    MFOpenTimelineBegin([@"landing:" stringByAppendingString:interaction.bundleIdentifier ?: @""]);
    NSLog(@"[MeiFlow] fullscreen-shrink-takeover stage=handed-over-v358 bundle=%@ afterMs=%.0f released=%d rehidden=%lu continuesHome=%d frames=%lu maxFrameGapMs=%.1f slowFrames=%lu plans=%lu",
          interaction.bundleIdentifier ?: @"", (self.handedOverAt - self.beganAt) * 1000.0,
          interaction.grabReleased, (unsigned long)self.rehiddenCount, self.continuesHome,
          (unsigned long)self.frameCount, self.maxFrameGap * 1000.0, (unsigned long)self.slowFrameCount,
          (unsigned long)self.planCount);
}

- (void)tick:(CADisplayLink *)link {
    (void)link;
    if (!self.active) {
        [self.displayLink invalidate];
        self.displayLink = nil;
        return;
    }
    CFTimeInterval now = CACurrentMediaTime();
    if (self.phase == MFFullscreenShrinkTakeoverPhaseTracking) {
        if (self.lastTickAt > 0) {
            CFTimeInterval gap = now - self.lastTickAt;
            self.maxFrameGap = MAX(self.maxFrameGap, gap);
            if (gap > 0.025) self.slowFrameCount += 1;
        }
        self.lastTickAt = now;
        self.frameCount += 1;
        if (!self.interaction.grabActive) {
            [self cancelForBundleIdentifier:nil reason:@"grab-ended-before-handover"];
            return;
        }
        if (now - self.beganAt > MFFullscreenShrinkTakeoverHandoverDeadline) {
            [self cancelForBundleIdentifier:nil reason:@"handover-deadline"];
            return;
        }
        [self keepSystemCardHidden];
        [self retargetReplicaAtTime:now];
        return;
    }
    if ([self systemCardLeftScreen]) {
        [self finishWithReason:@"system-card-left-screen"];
    } else if (now - self.handedOverAt > MFFullscreenShrinkTakeoverRestoreDeadline) {
        [self finishWithReason:@"restore-deadline"];
    } else {
        [self keepSystemCardHidden];
    }
}

- (void)cancelForBundleIdentifier:(NSString *)bundleIdentifier reason:(NSString *)reason {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self cancelForBundleIdentifier:bundleIdentifier reason:reason];
        });
        return;
    }
    if (!self.active) return;
    if (bundleIdentifier.length > 0 &&
        ![self.interaction.bundleIdentifier isEqualToString:bundleIdentifier]) return;
    self.cancelCount += 1;
    MFOpenTimelineFlush([@"takeover-cancelled:" stringByAppendingString:reason ?: @""]);
    UIView *replica = self.replicaView;
    UIWindow *window = self.window;
    MFSmallWindowInteractiveShrink *interaction = self.interaction;
    interaction.liveHandoverHandler = nil;
    interaction.systemCardHidden = NO;
    // Without a live card SpringBoard must keep the App: never continue Home.
    if (self.phase == MFFullscreenShrinkTakeoverPhaseTracking) {
        [self releaseSystemGestureContinuingHome:NO reason:reason ?: @"cancelled"];
        [interaction endGrab];
    }
    self.replicaView = nil;
    self.replicaClipView = nil;
    [self finishWithReason:reason ?: @"cancelled"];
    // The restored system card is underneath; the copies fade off it.
    [self dropBackdropAnimated:YES reason:reason ?: @"cancelled"];
    if (replica == nil) return;
    // The restored system card is underneath; the copy fades off it.
    [window.rootViewController.view addSubview:replica];
    window.hidden = NO;
    [UIView animateWithDuration:UIAccessibilityIsReduceMotionEnabled() ? 0 : MF_SMALL_WINDOW_MOTION_FADE_DURATION
                     animations:^{ replica.alpha = 0; }
                     completion:^(__unused BOOL finished) {
        [replica removeFromSuperview];
        if (!self.active && window.rootViewController.view.subviews.count == 0) window.hidden = YES;
    }];
}

- (void)finishWithReason:(NSString *)reason {
    MFOpenTimelineMark(@"takeover-finish");
    [self restoreHiddenLayers];
    MFOpenTimelineMark(@"layers-restored");
    if (self.systemGestureRelease != nil) {
        [self releaseSystemGestureContinuingHome:NO reason:reason ?: @"finished"];
    }
    dispatch_block_t ended = self.endedHandler;
    self.endedHandler = nil;
    if (ended) ended();
    MFOpenTimelineMark(@"takeover-ended-handler");
    [self.displayLink invalidate];
    self.displayLink = nil;
    [self.replicaView removeFromSuperview];
    self.replicaView = nil;
    self.replicaClipView = nil;
    if (self.window.rootViewController.view.subviews.count == 0) self.window.hidden = YES;
    MFSmallWindowInteractiveShrink *interaction = self.interaction;
    if (interaction.liveHandoverHandler != nil) interaction.liveHandoverHandler = nil;
    NSLog(@"[MeiFlow] fullscreen-shrink-takeover stage=finished-v358 bundle=%@ phase=%lu reason=%@ elapsedMs=%.0f",
          interaction.bundleIdentifier ?: @"", (unsigned long)self.phase, reason ?: @"",
          (CACurrentMediaTime() - self.beganAt) * 1000.0);
    MFOpenTimelineMark([@"takeover-finished:" stringByAppendingString:reason ?: @""]);
    self.lastEndReason = reason ?: @"";
    self.interaction = nil;
    self.recognizer = nil;
    self.sourceView = nil;
    self.phase = MFFullscreenShrinkTakeoverPhaseIdle;
    self.active = NO;
}

- (NSDictionary<NSString *, id> *)diagnosticSnapshot {
    return @{
        @"active": @(self.active),
        @"phase": @(self.phase),
        @"cardRoute": self.cardRoute ?: @"",
        @"hiddenLayerCount": @(self.hiddenLayers.count),
        @"beganCount": @(self.beganCount),
        @"handoverCount": @(self.handoverCount),
        @"cancelCount": @(self.cancelCount),
        @"rehiddenCount": @(self.rehiddenCount),
        @"continuesHome": @(self.continuesHome),
        @"homeGestureContinuation": [MFHomeGestureContinuation diagnosticSnapshot],
        @"lastEndReason": self.lastEndReason ?: @""
    };
}

@end
