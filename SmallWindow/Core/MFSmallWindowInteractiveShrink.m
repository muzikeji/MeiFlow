#import "MFSmallWindowInteractiveShrink.h"
#include <math.h>
#import <QuartzCore/QuartzCore.h>
// Each plan covers this long; a renderer that is never re-planned (SpringBoard's
// main thread busy) keeps moving until the plan rests.
CFTimeInterval const MFInteractiveShrinkPlanDuration = 0.40;
NSUInteger const MFInteractiveShrinkPlanSteps = 48;
// A plan leaves the drawn motion and joins the finger model over this long:
// briefly when the previous plan is fresh (the finger is known), longer after
// a stall, where the finger may be far from where the card is drawn.
static CFTimeInterval const MFInteractiveShrinkFreshConvergeDuration = 0.06;
static CFTimeInterval const MFInteractiveShrinkStaleConvergeDuration = 0.15;
static CFTimeInterval const MFInteractiveShrinkStaleAfter = 0.20;
// A held finger is predicted to keep moving for this time constant, but never
// further than the limit: a finger that stops is not overrun by a screen.
static CFTimeInterval const MFInteractiveShrinkHeldGlideTau = 0.10;
static CGFloat const MFInteractiveShrinkHeldGlideLimit = 120.0;
// Release glide time constant; a flick travels velocity * tau before resting.
static CFTimeInterval const MFInteractiveShrinkGlideTau = 0.10;
// Smallest visible card width, as a fraction of the display, while held:
// clearly larger than Mini, so the landing shrink happens on release.
static CGFloat const MFInteractiveShrinkMinimumGrabScale = 0.30;

static BOOL MFInteractiveShrinkPointIsFinite(CGPoint p) { return isfinite(p.x) && isfinite(p.y); }

@interface MFSmallWindowInteractiveShrink ()
@property (nonatomic, assign, readwrite) BOOL underlayReady;
@property (nonatomic, copy, readwrite) NSString *captureFailureReason;
@property (nonatomic, assign, readwrite) BOOL grabActive;
@property (nonatomic, assign, readwrite) BOOL grabReleased;
@property (nonatomic, weak, readwrite) UIView *grabSourceView;
@property (nonatomic, assign) CGPoint grabStartFinger, grabStartCenter, grabFinger, grabVelocity;
@property (nonatomic, assign) CGFloat grabFullWidth, grabStartScale, grabScaleRate, grabStartTravel, grabTravel, grabTravelRate;
@property (nonatomic, assign) CGPoint sourceVelocity;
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
    [self endGrab];
    if (!self.sourceCaptured || sourceView == nil || !isfinite(finger.x) || !isfinite(finger.y) ||
        !isfinite(travel) || !isfinite(fullWidth) || fullWidth <= 1) return NO;
    CGFloat scale = fmin(fmax(self.sourceWidth / fullWidth, 0.01), 1);
    self.grabSourceView = sourceView;
    self.grabFullWidth = fullWidth;
    self.grabStartFinger = finger;self.grabFinger = finger;self.grabVelocity = CGPointZero;
    self.grabStartCenter = self.sourceCenter;
    self.grabStartScale = scale;
    // Continue the system card's own shrink rate so the hand-over keeps its
    // velocity. A card captured before it shrank keeps its size.
    self.grabScaleRate = travel > 1 ? fmin(fmax((1 - scale) / travel, 0), 0.004) : 0;
    self.grabStartTravel = travel;self.grabTravel = travel;self.grabTravelRate = 0;
    self.grabReleased = NO;
    self.grabActive = YES;
    return YES;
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
    if (!self.grabActive || self.grabReleased || !isfinite(finger.x) || !isfinite(finger.y) ||
        !isfinite(travel)) return;
    self.grabFinger = finger;self.grabTravel = travel;
    self.grabVelocity = MFInteractiveShrinkPointIsFinite(velocity) ? velocity : CGPointZero;
    self.grabTravelRate = isfinite(travelRate) ? travelRate : 0;
}

- (void)releaseGrabWithFixedVelocity:(CGPoint)velocity {
    if (!self.grabActive || self.grabReleased) return;
    CFTimeInterval now = CACurrentMediaTime();
    // The card leaves from where it is drawn, with the flick's own speed.
    CGPoint center = CGPointZero, drawnVelocity = CGPointZero;CGFloat width = 0;
    [self drawnCardAtTime:now center:&center width:&width velocity:&drawnVelocity];
    self.glideCenter = center;
    self.glideWidth = width;
    self.glideVelocity = MFInteractiveShrinkPointIsFinite(velocity) ? velocity : drawnVelocity;
    self.glideStartedAt = now;
    self.grabReleased = YES;
}

- (void)endGrab {
    self.grabActive = NO;self.grabReleased = NO;self.grabSourceView = nil;
    self.trajectory = nil;self.trajectoryAnchor = 0;self.previousTrajectoryAnchor = 0;
    self.sourceVelocity = CGPointZero;self.sourceWidthRate = 0;
}

// Anchored at the commit: the first held frame is exactly the captured card.
// Further travel shrinks it at the system card's rate at first, easing into
// the held minimum without a kink; travel back grows it again.
- (CGFloat)heldScaleForTravel:(CGFloat)travel {
    CGFloat floor = MIN(MFInteractiveShrinkMinimumGrabScale, self.grabStartScale);
    CGFloat span = self.grabStartScale - floor;
    CGFloat distance = travel - self.grabStartTravel;
    if (span <= 0.0005 || self.grabScaleRate <= 0) return fmin(self.grabStartScale, 1);
    return fmin(floor + span * exp(-self.grabScaleRate / span * distance), 1);
}

// The finger keeps the same point of the card under it as the card shrinks.
- (CGPoint)modelCenterForFinger:(CGPoint)finger travel:(CGFloat)travel {
    CGFloat ratio = [self heldScaleForTravel:travel] / self.grabStartScale;
    return CGPointMake(finger.x + (self.grabStartCenter.x - self.grabStartFinger.x) * ratio,
                       finger.y + (self.grabStartCenter.y - self.grabStartFinger.y) * ratio);
}

- (BOOL)drawnCardAtTime:(CFTimeInterval)time
                 center:(CGPoint *)centerOut
                  width:(CGFloat *)widthOut
               velocity:(CGPoint *)velocityOut {
    NSArray<NSValue *> *trajectory = self.trajectory;
    CGPoint center = self.sourceCenter, velocity = CGPointZero;CGFloat width = self.sourceWidth;
    if (trajectory.count >= 2 && isfinite(time)) {
        double step = MFInteractiveShrinkPlanDuration / (trajectory.count - 1);
        double position = fmin(fmax(time - self.trajectoryAnchor, 0) / step, trajectory.count - 1);
        NSUInteger i = MIN((NSUInteger)floor(position), trajectory.count - 2);
        double f = position - i;
        MFInteractiveShrinkCardSample a, b;
        [trajectory[i] getValue:&a];[trajectory[i + 1] getValue:&b];
        center = CGPointMake(a.center.x + (b.center.x - a.center.x) * f, a.center.y + (b.center.y - a.center.y) * f);
        width = a.width + (b.width - a.width) * f;
        // The plan rests at its end.
        BOOL resting = time - self.trajectoryAnchor >= MFInteractiveShrinkPlanDuration;
        velocity = resting ? CGPointZero : CGPointMake((b.center.x - a.center.x) / step, (b.center.y - a.center.y) / step);
    } else if (self.grabActive && !self.grabReleased) {
        // Nothing drawn yet: the captured card, moving as the system card did.
        velocity = self.sourceVelocity;
    }
    if (centerOut) *centerOut = center;
    if (widthOut) *widthOut = width;
    if (velocityOut) *velocityOut = velocity;
    return MFInteractiveShrinkPointIsFinite(center) && isfinite(width) && width > 1;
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
    CGPoint p0 = CGPointZero, v0 = CGPointZero;CGFloat w0 = 0, widthRate = 0;
    if (![self drawnCardAtTime:time center:&p0 width:&w0 velocity:&v0]) return nil;
    if (self.trajectory == nil) widthRate = self.sourceWidthRate;
    else if ([self trajectoryCoversTime:time + 0.001]) {
        widthRate = ([self grabWidthAtTime:time + 0.001] - w0) / 0.001;
    }
    CGFloat minimumWidth = self.grabFullWidth * MIN(MFInteractiveShrinkMinimumGrabScale, self.grabStartScale);
    double staleness = self.trajectory == nil ? 1 :
        fmin(fmax((time - self.trajectoryAnchor) / MFInteractiveShrinkStaleAfter, 0), 1);
    double converge = MFInteractiveShrinkFreshConvergeDuration +
        (MFInteractiveShrinkStaleConvergeDuration - MFInteractiveShrinkFreshConvergeDuration) * staleness;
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
        } else {
            double glide = MFInteractiveShrinkHeldGlideTau * (1 - exp(-t / MFInteractiveShrinkHeldGlideTau));
            CGPoint displacement = CGPointMake(self.grabVelocity.x * glide, self.grabVelocity.y * glide);
            double magnitude = hypot(displacement.x, displacement.y);
            if (magnitude > MFInteractiveShrinkHeldGlideLimit) {
                displacement.x *= MFInteractiveShrinkHeldGlideLimit / magnitude;
                displacement.y *= MFInteractiveShrinkHeldGlideLimit / magnitude;
            }
            CGPoint finger = CGPointMake(self.grabFinger.x + displacement.x, self.grabFinger.y + displacement.y);
            CGFloat travel = self.grabTravel + self.grabTravelRate * glide;
            CGPoint model = [self modelCenterForFinger:finger travel:travel];
            CGFloat modelWidth = self.grabFullWidth * [self heldScaleForTravel:travel];
            // Continue the drawn motion, then join the finger model.
            CGPoint continued = CGPointMake(p0.x + v0.x * t, p0.y + v0.y * t);
            CGFloat continuedWidth = fmin(fmax(w0 + widthRate * t, minimumWidth), self.grabFullWidth);
            double u = fmin(t / converge, 1);
            double blend = u * u * (3 - 2 * u);
            sample.center = CGPointMake(continued.x + (model.x - continued.x) * blend,
                                        continued.y + (model.y - continued.y) * blend);
            sample.width = continuedWidth + (modelWidth - continuedWidth) * blend;
        }
        if (!MFInteractiveShrinkPointIsFinite(sample.center) || !isfinite(sample.width)) return nil;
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
