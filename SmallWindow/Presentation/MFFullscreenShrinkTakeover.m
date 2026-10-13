#import "MFFullscreenShrinkTakeover.h"

#import <QuartzCore/QuartzCore.h>
#include <math.h>

#import "MFHomeGestureContinuation.h"
#import "MFPassThroughWindow.h"
#import "MFSmallWindowEnvironment.h"
#import "MFSmallWindowInteractiveShrink.h"
#import "MFSmallWindowMotion.h"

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
// Each replica trajectory: its length, sampling, and how fast it blends from
// the motion already drawn onto the finger model.
static CFTimeInterval const MFFullscreenShrinkTakeoverTrajectoryDuration = 0.40;
static NSUInteger const MFFullscreenShrinkTakeoverTrajectorySteps = 48;
static CFTimeInterval const MFFullscreenShrinkTakeoverTrajectoryConverge = 0.05;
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

@interface MFFullscreenShrinkTakeover ()
@property (nonatomic, assign, readwrite, getter=isActive) BOOL active;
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
// The replica's motion as handed to the render server, in fixed space: sample
// i is drawn at trajectoryAnchor + i * step. A zero anchor means it starts on
// SpringBoard's next commit, which has not happened yet.
@property (nonatomic, copy, nullable) NSArray<NSValue *> *trajectoryCenters;
@property (nonatomic, copy, nullable) NSArray<NSNumber *> *trajectoryWidths;
@property (nonatomic, assign) CFTimeInterval trajectoryAnchor;
@property (nonatomic, assign) NSUInteger heldBeforeCommitCount;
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

@implementation MFFullscreenShrinkTakeover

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
    if (self.window == nil || self.window.windowScene != scene) {
        MFPassThroughWindow *window = [[MFPassThroughWindow alloc] initWithWindowScene:scene];
        window.backgroundColor = UIColor.clearColor;
        window.userInteractionEnabled = NO;
        UIViewController *root = [UIViewController new];
        root.view.backgroundColor = UIColor.clearColor;
        root.view.userInteractionEnabled = NO;
        window.rootViewController = root;
        window.passThroughBackgroundView = root.view;
        self.window = window;
    }
    self.window.frame = scene.coordinateSpace.bounds;
    self.window.windowLevel = MFSmallWindowStablePresentationBaseWindowLevel();
    return self.window;
}

- (BOOL)beginWithInteraction:(MFSmallWindowInteractiveShrink *)interaction
                  sourceView:(UIView *)sourceView
                  recognizer:(id)recognizer
              intentSequence:(NSUInteger)intentSequence {
    if (!NSThread.isMainThread) return NO;
    if (self.active) [self finishWithReason:@"superseded"];
    if (!interaction.grabActive || interaction.grabSourceView != sourceView || sourceView.window == nil) return NO;
    NSString *route = @"";
    UIView *cardRoot = MFFullscreenShrinkTakeoverCardRoot(sourceView, &route);
    UIView *snapshot = cardRoot == nil ? nil : [sourceView snapshotViewAfterScreenUpdates:NO];
    MFPassThroughWindow *window = snapshot == nil ? nil : [self ensureWindow];
    if (window == nil) {
        NSLog(@"[MeiFlow] fullscreen-shrink-takeover stage=unavailable-v358 cardRoute=%@ snapshot=%d window=0 ancestry=%@",
              route, snapshot != nil, MFFullscreenShrinkTakeoverAncestry(sourceView));
        return NO;
    }
    CGRect bounds = sourceView.bounds;
    CGFloat startScale = MAX(interaction.sourceWidth / MAX(bounds.size.width, 1), 0.01);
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
    self.trajectoryCenters = nil;self.trajectoryWidths = nil;self.trajectoryAnchor = 0;self.heldBeforeCommitCount = 0;
    self.systemGestureRelease = nil;self.endedHandler = nil;self.continuesHome = NO;
    self.phase = MFFullscreenShrinkTakeoverPhaseTracking;
    self.active = YES;
    self.beganCount += 1;

    // Replica and hidden card change in one transaction: the same frame that
    // stops drawing the system card draws its exact copy.
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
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
    interaction.liveHandoverPrepareHandler = ^{
        __strong typeof(weakSelf) self = weakSelf;
        MFSmallWindowInteractiveShrink *current = weakInteraction;
        CGPoint center = CGPointZero;CGFloat width = 0;
        if (self.active && self.phase == MFFullscreenShrinkTakeoverPhaseTracking &&
            current == self.interaction && [self drawnReplicaCenter:&center width:&width]) {
            // The live window first draws exactly where the replica is drawn.
            [current beginHandoverOffsetFromCenter:center width:width];
        }
    };
    interaction.liveHandoverHandler = ^{
        [weakSelf handOverInteraction:weakInteraction];
    };
    [self.displayLink invalidate];
    self.displayLink = [CADisplayLink displayLinkWithTarget:self.tickTarget selector:@selector(tick:)];
    [self.displayLink addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
    NSLog(@"[MeiFlow] fullscreen-shrink-takeover stage=began-v358 bundle=%@ cardRoute=%@ cardClass=%@ visibleWidth=%.1f visibleRadius=%.1f center=%@ ancestry=%@",
          interaction.bundleIdentifier ?: @"", route, NSStringFromClass(cardRoot.class),
          interaction.sourceWidth, visibleRadius, NSStringFromCGPoint(interaction.sourceCenter),
          MFFullscreenShrinkTakeoverAncestry(sourceView));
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
       forFixedCenter:(CGPoint)center width:(CGFloat)width {
    UIView *replica = self.replicaView;
    UIView *root = self.window.rootViewController.view;
    id<UICoordinateSpace> fixed = self.window.screen.fixedCoordinateSpace;
    CGFloat scale = width / MAX(replica.bounds.size.width, 1);
    double rotation = self.interaction.sourceRotation;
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
                       width:[interaction grabWidthAtTime:time]]) return;
    [self.replicaView.layer removeAnimationForKey:MFFullscreenShrinkTakeoverPositionKey];
    [self.replicaView.layer removeAnimationForKey:MFFullscreenShrinkTakeoverTransformKey];
    self.replicaView.center = center;
    self.replicaView.transform = transform;
}

// The trajectory's own record of where the replica is at `elapsed` seconds
// after its first sample.
- (BOOL)trajectorySampleAtElapsed:(double)elapsed center:(CGPoint *)centerOut width:(CGFloat *)widthOut {
    NSArray<NSValue *> *centers = self.trajectoryCenters;
    NSArray<NSNumber *> *widths = self.trajectoryWidths;
    if (centers.count < 2 || widths.count != centers.count || !isfinite(elapsed)) return NO;
    double step = MFFullscreenShrinkTakeoverTrajectoryDuration / (centers.count - 1);
    double position = fmin(fmax(elapsed, 0) / step, centers.count - 1);
    NSUInteger i = MIN((NSUInteger)floor(position), centers.count - 2);
    double f = position - i;
    CGPoint a = centers[i].CGPointValue, b = centers[i + 1].CGPointValue;
    *centerOut = CGPointMake(a.x + (b.x - a.x) * f, a.y + (b.y - a.y) * f);
    *widthOut = widths[i].doubleValue + (widths[i + 1].doubleValue - widths[i].doubleValue) * f;
    return YES;
}

// A trajectory added without a begin time starts on the commit that carries
// it. Once SpringBoard has committed, its start is known (Core Animation
// stamps the commit time on it; otherwise the first time we see it drawn).
- (void)resolveTrajectoryAnchorAtTime:(CFTimeInterval)time {
    CALayer *layer = self.replicaView.layer;
    if (self.trajectoryAnchor > 0 || self.trajectoryCenters == nil || layer.presentationLayer == nil) return;
    CAAnimation *animation = [layer animationForKey:MFFullscreenShrinkTakeoverPositionKey];
    CFTimeInterval begin = animation.beginTime > 0 ? [layer convertTime:animation.beginTime toLayer:nil] : 0;
    self.trajectoryAnchor = begin > 0 && begin <= time ? begin : time;
}

// Where the replica is drawn at `time`, in fixed space - from the trajectory
// itself, never from the layer tree: SpringBoard may not have committed the
// last trajectory yet, and then the model holds its end pose and the
// presentation tree a pose from before it.
- (BOOL)drawnReplicaCenter:(CGPoint *)centerOut width:(CGFloat *)widthOut atTime:(CFTimeInterval)time {
    [self resolveTrajectoryAnchorAtTime:time];
    double elapsed = self.trajectoryAnchor > 0 ? time - self.trajectoryAnchor : 0;
    if ([self trajectorySampleAtElapsed:elapsed center:centerOut width:widthOut]) return YES;
    MFSmallWindowInteractiveShrink *interaction = self.interaction;
    if (interaction == nil) return NO;
    *centerOut = [interaction grabCenterAtTime:time];
    *widthOut = [interaction grabWidthAtTime:time];
    return isfinite(centerOut->x) && isfinite(centerOut->y) && isfinite(*widthOut) && *widthOut > 1;
}

// SpringBoard's main thread may not run for tens of ms while the live window
// is built, so the replica's motion is handed to the render server: it keeps
// the motion already drawn, blends onto the finger within a few frames and
// glides on with the finger's momentum. Every touch or tick re-plans it.
- (void)retargetReplicaAtTime:(CFTimeInterval)time {
    UIView *replica = self.replicaView;
    MFSmallWindowInteractiveShrink *interaction = self.interaction;
    if (replica == nil || interaction == nil) return;
    BOOL committed = replica.layer.presentationLayer != nil;
    // Until SpringBoard commits the frame that swaps its card for the replica,
    // the first trajectory has not started; it stays as planned (363: plans
    // made then started from the end of the previous one, a 110 pt jump).
    if (!committed && self.trajectoryCenters != nil) {
        self.heldBeforeCommitCount += 1;
        return;
    }
    [self resolveTrajectoryAnchorAtTime:time];
    double drawnElapsed = self.trajectoryAnchor > 0 ? time - self.trajectoryAnchor : 0;
    BOOL continues = self.trajectoryCenters != nil;
    CGPoint finger = [interaction grabCenterAtTime:time];
    CGFloat width = [interaction grabWidthAtTime:time];
    CGPoint velocity = [interaction grabVelocityAtTime:time];
    // A held finger keeps most of its speed through a stall; a released card
    // glides exactly like the grab model.
    double const tau = interaction.grabReleased ? 0.10 : 0.18;
    NSUInteger const steps = MFFullscreenShrinkTakeoverTrajectorySteps;
    NSMutableArray<NSValue *> *centers = [NSMutableArray arrayWithCapacity:steps + 1];
    NSMutableArray<NSNumber *> *widths = [NSMutableArray arrayWithCapacity:steps + 1];
    NSMutableArray<NSValue *> *positions = [NSMutableArray arrayWithCapacity:steps + 1];
    NSMutableArray<NSValue *> *transforms = [NSMutableArray arrayWithCapacity:steps + 1];
    CGPoint lastCenter = CGPointZero;CGAffineTransform lastTransform = CGAffineTransformIdentity;
    for (NSUInteger i = 0; i <= steps; i++) {
        double t = MFFullscreenShrinkTakeoverTrajectoryDuration * i / steps;
        double glide = tau * (1 - exp(-t / tau));
        CGPoint target = CGPointMake(finger.x + velocity.x * glide, finger.y + velocity.y * glide);
        CGPoint center = target;CGFloat sampleWidth = width;
        CGPoint drawn = CGPointZero;CGFloat drawnWidth = 0;
        // Continue the drawn motion (position and speed) and blend onto the finger.
        if (continues && [self trajectorySampleAtElapsed:drawnElapsed + t center:&drawn width:&drawnWidth]) {
            double u = fmin(t / MFFullscreenShrinkTakeoverTrajectoryConverge, 1);
            double blend = u * u * (3 - 2 * u);
            center = CGPointMake(drawn.x + (target.x - drawn.x) * blend, drawn.y + (target.y - drawn.y) * blend);
            sampleWidth = drawnWidth + (width - drawnWidth) * blend;
        }
        if (![self replicaCenter:&lastCenter transform:&lastTransform forFixedCenter:center width:sampleWidth]) return;
        [centers addObject:[NSValue valueWithCGPoint:center]];
        [widths addObject:@(sampleWidth)];
        [positions addObject:[NSValue valueWithCGPoint:lastCenter]];
        [transforms addObject:[NSValue valueWithCATransform3D:CATransform3DMakeAffineTransform(lastTransform)]];
    }
    // Once drawn, a trajectory is pinned to the clock: whenever SpringBoard
    // commits it, the screen shows the pose planned for that moment.
    CFTimeInterval beginTime = committed ? [replica.layer convertTime:time fromLayer:nil] : 0;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    replica.center = lastCenter;
    replica.transform = lastTransform;
    CAKeyframeAnimation *position = [CAKeyframeAnimation animationWithKeyPath:@"position"];
    position.values = positions;position.calculationMode = kCAAnimationLinear;
    CAKeyframeAnimation *transform = [CAKeyframeAnimation animationWithKeyPath:@"transform"];
    transform.values = transforms;transform.calculationMode = kCAAnimationLinear;
    for (CAKeyframeAnimation *animation in @[position, transform]) {
        animation.duration = MFFullscreenShrinkTakeoverTrajectoryDuration;
        animation.beginTime = beginTime;
    }
    [replica.layer addAnimation:position forKey:MFFullscreenShrinkTakeoverPositionKey];
    [replica.layer addAnimation:transform forKey:MFFullscreenShrinkTakeoverTransformKey];
    [CATransaction commit];
    self.trajectoryCenters = centers;
    self.trajectoryWidths = widths;
    self.trajectoryAnchor = committed ? time : 0;
}

// Where the replica is drawn right now, in fixed display coordinates.
- (BOOL)drawnReplicaCenter:(CGPoint *)centerOut width:(CGFloat *)widthOut {
    if (self.replicaView == nil) return NO;
    return [self drawnReplicaCenter:centerOut width:widthOut atTime:CACurrentMediaTime()];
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
    self.trajectoryCenters = nil;self.trajectoryWidths = nil;self.trajectoryAnchor = 0;
    self.window.hidden = YES;
    self.phase = MFFullscreenShrinkTakeoverPhaseHandedOver;
    self.handedOverAt = CACurrentMediaTime();
    self.handoverCount += 1;
    // The live card is on screen: SpringBoard may now finish its gesture.
    [self releaseSystemGestureContinuingHome:self.continuesHome reason:@"handed-over"];
    NSLog(@"[MeiFlow] fullscreen-shrink-takeover stage=handed-over-v358 bundle=%@ afterMs=%.0f released=%d rehidden=%lu continuesHome=%d frames=%lu maxFrameGapMs=%.1f slowFrames=%lu heldBeforeCommit=%lu",
          interaction.bundleIdentifier ?: @"", (self.handedOverAt - self.beganAt) * 1000.0,
          interaction.grabReleased, (unsigned long)self.rehiddenCount, self.continuesHome,
          (unsigned long)self.frameCount, self.maxFrameGap * 1000.0, (unsigned long)self.slowFrameCount,
          (unsigned long)self.heldBeforeCommitCount);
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
    UIView *replica = self.replicaView;
    UIWindow *window = self.window;
    MFSmallWindowInteractiveShrink *interaction = self.interaction;
    interaction.liveHandoverHandler = nil;
    interaction.liveHandoverPrepareHandler = nil;
    interaction.systemCardHidden = NO;
    // Without a live card SpringBoard must keep the App: never continue Home.
    if (self.phase == MFFullscreenShrinkTakeoverPhaseTracking) {
        [self releaseSystemGestureContinuingHome:NO reason:reason ?: @"cancelled"];
        [interaction endGrab];
    }
    self.replicaView = nil;
    self.replicaClipView = nil;
    [self finishWithReason:reason ?: @"cancelled"];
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
    [self restoreHiddenLayers];
    if (self.systemGestureRelease != nil) {
        [self releaseSystemGestureContinuingHome:NO reason:reason ?: @"finished"];
    }
    dispatch_block_t ended = self.endedHandler;
    self.endedHandler = nil;
    if (ended) ended();
    [self.displayLink invalidate];
    self.displayLink = nil;
    [self.replicaView removeFromSuperview];
    self.replicaView = nil;
    self.replicaClipView = nil;
    self.trajectoryCenters = nil;self.trajectoryWidths = nil;self.trajectoryAnchor = 0;
    if (self.window.rootViewController.view.subviews.count == 0) self.window.hidden = YES;
    MFSmallWindowInteractiveShrink *interaction = self.interaction;
    if (interaction.liveHandoverHandler != nil) interaction.liveHandoverHandler = nil;
    NSLog(@"[MeiFlow] fullscreen-shrink-takeover stage=finished-v358 bundle=%@ phase=%lu reason=%@ elapsedMs=%.0f",
          interaction.bundleIdentifier ?: @"", (unsigned long)self.phase, reason ?: @"",
          (CACurrentMediaTime() - self.beganAt) * 1000.0);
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
