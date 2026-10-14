#import "MFSmallWindowInteractiveShrink.h"
#include <math.h>
#import <QuartzCore/QuartzCore.h>
// Each plan covers this long; a renderer that is never re-planned (SpringBoard's
// main thread busy) keeps moving until the plan rests.
CFTimeInterval const MFInteractiveShrinkPlanDuration = 0.40;
NSUInteger const MFInteractiveShrinkPlanSteps = 48;
// A plan approaches the finger model from the drawn pose as a first-order lag
// (it can never pass the model, so plans cannot chase each other into a
// bounce): a short time constant when the previous plan is fresh, longer
// after a stall, where the finger may be far from where the card is drawn.
static CFTimeInterval const MFInteractiveShrinkFreshLagTau = 0.03;
static CFTimeInterval const MFInteractiveShrinkStaleLagTau = 0.08;
static CFTimeInterval const MFInteractiveShrinkStaleAfter = 0.20;
// Only the first plan carries momentum (the system card's), decaying.
static CFTimeInterval const MFInteractiveShrinkMomentumTau = 0.06;
// A held finger is predicted to keep moving for this time constant, at no
// more than this speed (so at most tau * limit ahead), and not at all below
// the dead-band: a flick that ends as the intent commits is not overrun, and
// the jitter of a resting finger never moves the card.
static CFTimeInterval const MFInteractiveShrinkHeldGlideTau = 0.08;
static CGFloat const MFInteractiveShrinkHeldGlideVelocityLimit = 600.0;
static CGFloat const MFInteractiveShrinkHeldGlideDeadband = 80.0;
// Release glide time constant; a flick travels velocity * tau before resting.
static CFTimeInterval const MFInteractiveShrinkGlideTau = 0.10;
// The path length is the grab point's travel between the poses, bounded as in
// the Lightweight -> Mini drag: a nearby anchor never makes a small drag
// complete the whole transform, a far one stays reachable.
static double const MFInteractiveShrinkPathMinimumAxisFraction = 0.25;
static double const MFInteractiveShrinkPathMaximumAxisFraction = 0.75;

static BOOL MFInteractiveShrinkPointIsFinite(CGPoint p) { return isfinite(p.x) && isfinite(p.y); }

@interface MFSmallWindowInteractiveShrink ()
@property (nonatomic, assign, readwrite) BOOL underlayReady;
@property (nonatomic, copy, readwrite) NSString *captureFailureReason;
@property (nonatomic, assign, readwrite) BOOL grabActive;
@property (nonatomic, assign, readwrite) BOOL grabReleased;
@property (nonatomic, weak, readwrite) UIView *grabSourceView;
@property (nonatomic, assign) CGPoint grabStartFinger, grabStartCenter, grabFinger, grabVelocity, grabOffset;
@property (nonatomic, assign) CGFloat grabStartWidth;
@property (nonatomic, assign) double grabStartRotation, pathTargetRotation, glideRotation;
@property (nonatomic, assign, readwrite) BOOL pathValid;
@property (nonatomic, assign, readwrite) CGPoint pathTargetCenter, pathDirection;
@property (nonatomic, assign, readwrite) CGFloat pathTargetWidth, pathDistance;
@property (nonatomic, assign, readwrite) CGPoint sourceVelocity;
@property (nonatomic, assign) CGFloat sourceWidthRate;
@property (nonatomic, assign) CGPoint glideCenter, glideVelocity;
@property (nonatomic, assign) CGFloat glideWidth;
@property (nonatomic, assign) CFTimeInterval glideStartedAt;
@property (nonatomic, copy, nullable, readwrite) NSArray<NSValue *> *trajectory;
@property (nonatomic, assign, readwrite) CFTimeInterval trajectoryAnchor;
@property (nonatomic, assign) CFTimeInterval previousTrajectoryAnchor;
@end
@implementation MFSmallWindowInteractiveShrink
- (void)markUnderlayReady {
    if(self.underlayReady)return;
    self.underlayReady=YES;
    if(self.updateHandler)self.updateHandler();
}
+ (BOOL)measureSourceView:(UIView *)view
                   center:(nullable CGPoint *)centerOut
                    width:(nullable CGFloat *)widthOut
                 rotation:(nullable double *)rotationOut
                  failure:(NSString * _Nullable __autoreleasing * _Nullable)failureOut {
    NSString *failure = @"source-not-attached";
    CGPoint c = CGPointZero; CGFloat width = 0; double rotation = 0; BOOL ok = NO;
    if ([view isKindOfClass:UIView.class] && view.window != nil && !CGRectIsEmpty(view.bounds)) {
        failure=@"source-not-visible";
        BOOL visible = !view.window.hidden && view.window.alpha > 0.01;
        for (UIView *ancestor=view;visible && ancestor!=nil;ancestor=ancestor.superview) {
            if (ancestor.hidden || ancestor.alpha<=0.01) visible = NO;
        }
        id<UICoordinateSpace> fixed = view.window.screen.fixedCoordinateSpace;
        CGRect display=fixed.bounds;
        if (visible && !CGRectIsEmpty(display) && !CGRectIsNull(display) && !CGRectIsInfinite(display)) {
            BOOL presentationPair=view.layer.presentationLayer!=nil && view.window.layer.presentationLayer!=nil;
            CALayer *sourceLayer=presentationPair?view.layer.presentationLayer:view.layer;
            CALayer *windowLayer=presentationPair?view.window.layer.presentationLayer:view.window.layer;
            CGPoint (^convert)(CGPoint)=^CGPoint(CGPoint p) {
                CGPoint windowPoint=[sourceLayer convertPoint:p toLayer:windowLayer];
                return [view.window convertPoint:windowPoint toCoordinateSpace:fixed];
            };
            c=convert(CGPointMake(CGRectGetMidX(view.bounds),CGRectGetMidY(view.bounds)));
            CGPoint a=convert(CGPointMake(CGRectGetMinX(view.bounds),CGRectGetMinY(view.bounds)));
            CGPoint b=convert(CGPointMake(CGRectGetMaxX(view.bounds),CGRectGetMinY(view.bounds)));
            CGPoint d=convert(CGPointMake(CGRectGetMinX(view.bounds),CGRectGetMaxY(view.bounds)));
            CGPoint e=convert(CGPointMake(CGRectGetMaxX(view.bounds),CGRectGetMaxY(view.bounds)));
            failure=@"source-nonfinite-geometry";
            BOOL finite = YES;
            for (NSUInteger i=0;i<5;i++) {
                CGPoint p=((CGPoint[]){a,b,c,d,e})[i];
                if (!isfinite(p.x)||!isfinite(p.y)) finite = NO;
            }
            if (finite) {
                CGFloat minX=MIN(MIN(a.x,b.x),MIN(d.x,e.x)),maxX=MAX(MAX(a.x,b.x),MAX(d.x,e.x));
                CGFloat minY=MIN(MIN(a.y,b.y),MIN(d.y,e.y)),maxY=MAX(MAX(a.y,b.y),MAX(d.y,e.y));
                failure=@"source-outside-display";
                if (!CGRectIsEmpty(CGRectIntersection(CGRectMake(minX,minY,maxX-minX,maxY-minY),display))) {
                    width = hypot(b.x-a.x,b.y-a.y);
                    rotation=atan2(b.y-a.y,b.x-a.x);
                    ok = isfinite(width) && width > 1;
                    if (ok) failure = @"";
                }
            }
        }
    }
    if (centerOut) *centerOut = c;
    if (widthOut) *widthOut = width;
    if (rotationOut) *rotationOut = rotation;
    if (failureOut) *failureOut = failure;
    return ok;
}
- (BOOL)captureSourceView:(UIView *)view {
    // Reject stale Home-card poses without closing or relaunching the Scene.
    self.sourceCaptured=NO;self.sourceWidth=0;
    CGPoint c = CGPointZero; CGFloat width = 0; double rotation = 0; NSString *failure = nil;
    BOOL ok = [self.class measureSourceView:view center:&c width:&width rotation:&rotation failure:&failure];
    self.captureFailureReason = failure ?: @"";
    if (!ok) return NO;
    self.sourceProgress=self.progress; self.sourceCenter=c; self.sourceWidth=width;
    self.sourceRotation=rotation; self.sourceCaptured=YES;
    return YES;
}
- (BOOL)beginGrabWithSourceView:(UIView *)sourceView
                fixedFingerPoint:(CGPoint)finger
                    upwardTravel:(CGFloat)travel
                       fullWidth:(CGFloat)fullWidth {
    (void)travel;
    [self endGrab];
    if (!self.sourceCaptured || sourceView == nil || !isfinite(finger.x) || !isfinite(finger.y) ||
        !isfinite(fullWidth) || fullWidth <= 1 || self.sourceWidth <= 1) return NO;
    self.grabSourceView = sourceView;
    self.grabStartFinger = finger;self.grabFinger = finger;self.grabVelocity = CGPointZero;
    self.grabStartCenter = self.sourceCenter;
    self.grabStartWidth = self.sourceWidth;
    self.grabStartRotation = self.sourceRotation;
    // The finger's point of the card, as a fraction of the card's width, so
    // the same point can be found on the card at any size.
    self.grabOffset = CGPointMake((finger.x - self.sourceCenter.x) / self.sourceWidth,
                                  (finger.y - self.sourceCenter.y) / self.sourceWidth);
    self.grabReleased = NO;
    self.grabActive = YES;
    return YES;
}

- (void)setPathTargetCenter:(CGPoint)center width:(CGFloat)width axisLength:(CGFloat)axisLength {
    [self setPathTargetCenter:center width:width rotation:self.pathValid ? self.pathTargetRotation : self.grabStartRotation
                   axisLength:axisLength];
}

- (void)setPathTargetCenter:(CGPoint)center width:(CGFloat)width rotation:(double)rotation
                 axisLength:(CGFloat)axisLength {
    if (!self.grabActive || !MFInteractiveShrinkPointIsFinite(center) || !isfinite(width) || width <= 1) return;
    if (!isfinite(rotation)) rotation = self.grabStartRotation;
    if (self.pathValid) {
        // The gesture's frame stays; only where the path ends moves.
        self.pathTargetCenter = center;
        self.pathTargetWidth = width;
        self.pathTargetRotation = rotation;
        return;
    }
    CGPoint grabSource = self.grabStartFinger;
    CGPoint grabTarget = CGPointMake(center.x + self.grabOffset.x * width, center.y + self.grabOffset.y * width);
    double travel = hypot(grabTarget.x - grabSource.x, grabTarget.y - grabSource.y);
    double distance = travel;
    if (isfinite(axisLength) && axisLength > 0) {
        distance = fmin(fmax(travel, axisLength * MFInteractiveShrinkPathMinimumAxisFraction),
                        axisLength * MFInteractiveShrinkPathMaximumAxisFraction);
    }
    self.pathTargetCenter = center;
    self.pathTargetWidth = width;
    self.pathTargetRotation = rotation;
    self.pathDistance = fmax(distance, 1);
    self.pathDirection = travel > 1 ? CGPointMake((grabTarget.x - grabSource.x) / travel, (grabTarget.y - grabSource.y) / travel)
                                    : CGPointMake(0, -1);
    self.pathValid = YES;
}

- (void)setSourceVelocity:(CGPoint)velocity widthRate:(CGFloat)widthRate {
    self.sourceVelocity = MFInteractiveShrinkPointIsFinite(velocity) ? velocity : CGPointZero;
    self.sourceWidthRate = isfinite(widthRate) ? widthRate : 0;
}

- (void)updateGrabWithFixedFingerPoint:(CGPoint)finger
                          upwardTravel:(CGFloat)travel
                         fixedVelocity:(CGPoint)velocity {
    [self updateGrabWithFixedFingerPoint:finger upwardTravel:travel fixedVelocity:velocity
                              travelRate:MFInteractiveShrinkPointIsFinite(velocity) ? -velocity.y : 0];
}

- (void)updateGrabWithFixedFingerPoint:(CGPoint)finger
                          upwardTravel:(CGFloat)travel
                         fixedVelocity:(CGPoint)velocity
                            travelRate:(CGFloat)travelRate {
    (void)travel;(void)travelRate;
    if (!self.grabActive || self.grabReleased || !isfinite(finger.x) || !isfinite(finger.y)) return;
    self.grabFinger = finger;
    self.grabVelocity = MFInteractiveShrinkPointIsFinite(velocity) ? velocity : CGPointZero;
}

- (void)releaseGrabWithFixedVelocity:(CGPoint)velocity {
    if (!self.grabActive || self.grabReleased) return;
    CFTimeInterval now = CACurrentMediaTime();
    // The card leaves from where it is drawn, with the flick's own speed.
    CGPoint center = CGPointZero, drawnVelocity = CGPointZero;CGFloat width = 0;double rotation = 0;
    [self drawnCardAtTime:now center:&center width:&width rotation:&rotation velocity:&drawnVelocity];
    self.glideCenter = center;
    self.glideWidth = width;
    self.glideRotation = rotation;
    self.glideVelocity = MFInteractiveShrinkPointIsFinite(velocity) ? velocity : drawnVelocity;
    self.glideStartedAt = now;
    self.grabReleased = YES;
}

- (void)endGrab {
    self.grabActive = NO;self.grabReleased = NO;self.grabSourceView = nil;
    self.trajectory = nil;self.trajectoryAnchor = 0;self.previousTrajectoryAnchor = 0;
    self.sourceVelocity = CGPointZero;self.sourceWidthRate = 0;
    self.pathValid = NO;self.pathDistance = 0;self.pathDirection = CGPointZero;
}

// Progress along the path for a finger position: the finger's travel since
// the commit, projected on the path, over the path length. Like the
// Lightweight -> Mini drag, the card moves 1:1 with the finger and rests at
// the target once the finger has travelled the path.
- (double)pathProgressForFinger:(CGPoint)finger {
    if (!self.pathValid || !MFInteractiveShrinkPointIsFinite(finger)) return 0;
    double directed = (finger.x - self.grabStartFinger.x) * self.pathDirection.x +
        (finger.y - self.grabStartFinger.y) * self.pathDirection.y;
    return fmin(fmax(directed / self.pathDistance, 0), 1);
}

- (MFInteractiveShrinkCardSample)pathSampleForProgress:(double)progress {
    MFInteractiveShrinkCardSample sample = {self.grabStartCenter, self.grabStartWidth, self.grabStartRotation};
    if (!self.pathValid) return sample;
    double p = fmin(fmax(progress, 0), 1);
    sample.center = CGPointMake(self.grabStartCenter.x + (self.pathTargetCenter.x - self.grabStartCenter.x) * p,
                                self.grabStartCenter.y + (self.pathTargetCenter.y - self.grabStartCenter.y) * p);
    sample.width = self.grabStartWidth + (self.pathTargetWidth - self.grabStartWidth) * p;
    // The shorter way round: a landscape card turns upright as it shrinks.
    double turn = atan2(sin(self.pathTargetRotation - self.grabStartRotation), cos(self.pathTargetRotation - self.grabStartRotation));
    sample.rotation = self.grabStartRotation + turn * p;
    return sample;
}

- (BOOL)drawnCardAtTime:(CFTimeInterval)time
                 center:(CGPoint *)centerOut
                  width:(CGFloat *)widthOut
               velocity:(CGPoint *)velocityOut {
    return [self drawnCardAtTime:time center:centerOut width:widthOut rotation:NULL velocity:velocityOut];
}

- (BOOL)drawnCardAtTime:(CFTimeInterval)time
                 center:(CGPoint *)centerOut
                  width:(CGFloat *)widthOut
               rotation:(double *)rotationOut
               velocity:(CGPoint *)velocityOut {
    NSArray<NSValue *> *trajectory = self.trajectory;
    CGPoint center = self.sourceCenter, velocity = CGPointZero;CGFloat width = self.sourceWidth;
    double rotation = self.sourceRotation;
    if (trajectory.count >= 2 && isfinite(time)) {
        double step = MFInteractiveShrinkPlanDuration / (trajectory.count - 1);
        double position = fmin(fmax(time - self.trajectoryAnchor, 0) / step, trajectory.count - 1);
        NSUInteger i = MIN((NSUInteger)floor(position), trajectory.count - 2);
        double f = position - i;
        MFInteractiveShrinkCardSample a, b;
        [trajectory[i] getValue:&a];[trajectory[i + 1] getValue:&b];
        center = CGPointMake(a.center.x + (b.center.x - a.center.x) * f, a.center.y + (b.center.y - a.center.y) * f);
        width = a.width + (b.width - a.width) * f;
        rotation = a.rotation + (b.rotation - a.rotation) * f;
        // The plan rests at its end.
        BOOL resting = time - self.trajectoryAnchor >= MFInteractiveShrinkPlanDuration;
        velocity = resting ? CGPointZero : CGPointMake((b.center.x - a.center.x) / step, (b.center.y - a.center.y) / step);
    } else if (self.grabActive && !self.grabReleased) {
        // Nothing drawn yet: the captured card, moving as the system card did.
        velocity = self.sourceVelocity;
    }
    if (centerOut) *centerOut = center;
    if (widthOut) *widthOut = width;
    if (rotationOut) *rotationOut = rotation;
    if (velocityOut) *velocityOut = velocity;
    return MFInteractiveShrinkPointIsFinite(center) && isfinite(width) && width > 1;
}

- (double)grabRotationAtTime:(CFTimeInterval)time {
    double rotation = 0;[self drawnCardAtTime:time center:NULL width:NULL rotation:&rotation velocity:NULL];return rotation;
}

- (CGPoint)grabCenterAtTime:(CFTimeInterval)time {
    CGPoint center = CGPointZero;[self drawnCardAtTime:time center:&center width:NULL velocity:NULL];return center;
}
- (CGFloat)grabWidthAtTime:(CFTimeInterval)time {
    CGFloat width = 0;[self drawnCardAtTime:time center:NULL width:&width velocity:NULL];return width;
}
- (CGPoint)grabVelocityAtTime:(CFTimeInterval)time {
    CGPoint velocity = CGPointZero;[self drawnCardAtTime:time center:NULL width:NULL velocity:&velocity];return velocity;
}

- (BOOL)trajectoryCoversTime:(CFTimeInterval)time {
    return self.trajectory.count >= 2 && time >= self.trajectoryAnchor &&
        time - self.trajectoryAnchor < MFInteractiveShrinkPlanDuration;
}

- (NSArray<NSValue *> *)planTrajectoryAtTime:(CFTimeInterval)time {
    if (!self.grabActive || !isfinite(time)) return nil;
    CGPoint p0 = CGPointZero, v0 = CGPointZero;CGFloat w0 = 0, widthRate = 0;double r0 = 0;
    if (![self drawnCardAtTime:time center:&p0 width:&w0 rotation:&r0 velocity:&v0]) return nil;
    if (self.trajectory == nil) widthRate = self.sourceWidthRate;
    else if ([self trajectoryCoversTime:time + 0.001]) {
        widthRate = ([self grabWidthAtTime:time + 0.001] - w0) / 0.001;
    }
    BOOL firstPlan = self.trajectory == nil;
    double staleness = firstPlan ? 1 :
        fmin(fmax((time - self.trajectoryAnchor) / MFInteractiveShrinkStaleAfter, 0), 1);
    double lagTau = MFInteractiveShrinkFreshLagTau + (MFInteractiveShrinkStaleLagTau - MFInteractiveShrinkFreshLagTau) * staleness;
    double directedVelocity = self.grabVelocity.x * self.pathDirection.x + self.grabVelocity.y * self.pathDirection.y;
    if (fabs(directedVelocity) < MFInteractiveShrinkHeldGlideDeadband) directedVelocity = 0;
    directedVelocity = fmin(fmax(directedVelocity, -MFInteractiveShrinkHeldGlideVelocityLimit), MFInteractiveShrinkHeldGlideVelocityLimit);
    double baseProgress = [self pathProgressForFinger:self.grabFinger];
    MFInteractiveShrinkCardSample model0 = [self pathSampleForProgress:baseProgress];
    // The model's own speed at the plan's start; the first plan carries only
    // what the system card had beyond it.
    double probe = 0.002;
    double aheadProbe = self.pathValid ? directedVelocity * MFInteractiveShrinkHeldGlideTau * (1 - exp(-probe / MFInteractiveShrinkHeldGlideTau)) / self.pathDistance : 0;
    MFInteractiveShrinkCardSample modelProbe = [self pathSampleForProgress:baseProgress + aheadProbe];
    CGPoint momentum = CGPointZero;CGFloat widthMomentum = 0;
    if (firstPlan) {
        momentum = CGPointMake(v0.x - (modelProbe.center.x - model0.center.x) / probe,
                               v0.y - (modelProbe.center.y - model0.center.y) / probe);
        widthMomentum = widthRate - (modelProbe.width - model0.width) / probe;
    }
    CGPoint error = CGPointMake(p0.x - model0.center.x, p0.y - model0.center.y);
    CGFloat widthError = w0 - model0.width;
    double rotationError = atan2(sin(r0 - model0.rotation), cos(r0 - model0.rotation));
    NSUInteger const steps = MFInteractiveShrinkPlanSteps;
    NSMutableArray<NSValue *> *samples = [NSMutableArray arrayWithCapacity:steps + 1];
    for (NSUInteger i = 0; i <= steps; i++) {
        double t = MFInteractiveShrinkPlanDuration * i / steps;
        MFInteractiveShrinkCardSample sample;
        if (self.grabReleased) {
            // The glide, timed from the release, so a re-plan draws the same curve.
            double e = fmax(time - self.glideStartedAt, 0) + t;
            double travel = MFInteractiveShrinkGlideTau * (1 - exp(-e / MFInteractiveShrinkGlideTau));
            sample.center = CGPointMake(self.glideCenter.x + self.glideVelocity.x * travel,
                                        self.glideCenter.y + self.glideVelocity.y * travel);
            sample.width = self.glideWidth;
            sample.rotation = self.glideRotation;
        } else {
            // The finger's momentum carries the progress on for a while.
            double glide = MFInteractiveShrinkHeldGlideTau * (1 - exp(-t / MFInteractiveShrinkHeldGlideTau));
            double progress = baseProgress + (self.pathValid ? directedVelocity * glide / self.pathDistance : 0);
            MFInteractiveShrinkCardSample model = [self pathSampleForProgress:progress];
            // Approach the model from the drawn pose; the momentum fades.
            double lag = exp(-t / lagTau);
            double carry = t * exp(-t / MFInteractiveShrinkMomentumTau);
            sample.center = CGPointMake(model.center.x + error.x * lag + momentum.x * carry,
                                        model.center.y + error.y * lag + momentum.y * carry);
            sample.width = fmax(model.width + widthError * lag + widthMomentum * carry, 1);
            sample.rotation = model.rotation + rotationError * lag;
        }
        if (!MFInteractiveShrinkPointIsFinite(sample.center) || !isfinite(sample.width) || !isfinite(sample.rotation)) return nil;
        [samples addObject:[NSValue valueWithBytes:&sample objCType:@encode(MFInteractiveShrinkCardSample)]];
    }
    self.previousTrajectoryAnchor = self.trajectoryAnchor;
    self.trajectory = samples;
    self.trajectoryAnchor = time;
    return samples;
}

- (NSArray<NSValue *> *)currentTrajectory {
    return self.trajectory;
}

- (void)performLiveHandover {
    void (^handler)(void) = self.liveHandoverHandler;
    self.liveHandoverHandler = nil;
    if (handler) handler();
}

- (void)publishProgress:(CGFloat)progress ended:(BOOL)ended cancelled:(BOOL)cancelled {
    if (self.ended || self.cancelled) return;
    self.progress = isfinite(progress) ? fmax(0,fmin(1,progress)) : self.progress;
    self.ended=ended; self.cancelled=cancelled;
    if (self.updateHandler) self.updateHandler();
}
@end
