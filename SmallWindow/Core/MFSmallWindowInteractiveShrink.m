#import "MFSmallWindowInteractiveShrink.h"
#include <math.h>
#import <QuartzCore/QuartzCore.h>
// Release glide time constant; a flick travels velocity * tau before resting.
static CFTimeInterval const MFInteractiveShrinkGlideTau = 0.10;
// Smallest visible card width, as a fraction of the display, while held.
static CGFloat const MFInteractiveShrinkMinimumGrabScale = 0.22;

@interface MFSmallWindowInteractiveShrink ()
@property (nonatomic, assign, readwrite) BOOL underlayReady;
@property (nonatomic, copy, readwrite) NSString *captureFailureReason;
@property (nonatomic, assign, readwrite) BOOL grabActive;
@property (nonatomic, assign, readwrite) BOOL grabReleased;
@property (nonatomic, weak, readwrite) UIView *grabSourceView;
@property (nonatomic, assign) CGPoint grabStartFinger, grabStartCenter, grabFinger, grabVelocity;
@property (nonatomic, assign) CGFloat grabFullWidth, grabStartScale, grabScaleRate, grabStartTravel, grabTravel;
@property (nonatomic, assign) CGPoint glideCenter, glideVelocity;
@property (nonatomic, assign) CGFloat glideWidth;
@property (nonatomic, assign) CFTimeInterval glideStartedAt;
@end
@implementation MFSmallWindowInteractiveShrink
- (void)markUnderlayReady {
    if(self.underlayReady)return;
    self.underlayReady=YES;
    if(self.updateHandler)self.updateHandler();
}
- (BOOL)captureSourceView:(UIView *)view {
    // Reject stale Home-card poses without closing or relaunching the Scene.
    self.sourceCaptured=NO;self.sourceWidth=0;
    self.captureFailureReason=@"source-not-attached";
    if (![view isKindOfClass:UIView.class] || view.window == nil || CGRectIsEmpty(view.bounds)) return NO;
    self.captureFailureReason=@"source-not-visible";
    for (UIView *ancestor=view;ancestor!=nil;ancestor=ancestor.superview) {
        if (ancestor.hidden || ancestor.alpha<=0.01) return NO;
    }
    if (view.window.hidden || view.window.alpha<=0.01) return NO;
    id<UICoordinateSpace> fixed = view.window.screen.fixedCoordinateSpace;
    CGRect display=fixed.bounds;
    if (CGRectIsEmpty(display) || CGRectIsNull(display) || CGRectIsInfinite(display)) return NO;
    BOOL presentationPair=view.layer.presentationLayer!=nil && view.window.layer.presentationLayer!=nil;
    CALayer *sourceLayer=presentationPair?view.layer.presentationLayer:view.layer;
    CALayer *windowLayer=presentationPair?view.window.layer.presentationLayer:view.window.layer;
    CGPoint (^convert)(CGPoint)=^CGPoint(CGPoint p) {
        CGPoint windowPoint=[sourceLayer convertPoint:p toLayer:windowLayer];
        return [view.window convertPoint:windowPoint toCoordinateSpace:fixed];
    };
    CGPoint c=convert(CGPointMake(CGRectGetMidX(view.bounds),CGRectGetMidY(view.bounds)));
    CGPoint a=convert(CGPointMake(CGRectGetMinX(view.bounds),CGRectGetMinY(view.bounds)));
    CGPoint b=convert(CGPointMake(CGRectGetMaxX(view.bounds),CGRectGetMinY(view.bounds)));
    CGPoint d=convert(CGPointMake(CGRectGetMinX(view.bounds),CGRectGetMaxY(view.bounds)));
    CGPoint e=convert(CGPointMake(CGRectGetMaxX(view.bounds),CGRectGetMaxY(view.bounds)));
    self.captureFailureReason=@"source-nonfinite-geometry";
    for (NSUInteger i=0;i<5;i++) {
        CGPoint p=((CGPoint[]){a,b,c,d,e})[i];
        if (!isfinite(p.x)||!isfinite(p.y)) return NO;
    }
    CGFloat minX=MIN(MIN(a.x,b.x),MIN(d.x,e.x)),maxX=MAX(MAX(a.x,b.x),MAX(d.x,e.x));
    CGFloat minY=MIN(MIN(a.y,b.y),MIN(d.y,e.y)),maxY=MAX(MAX(a.y,b.y),MAX(d.y,e.y));
    self.captureFailureReason=@"source-outside-display";
    if (CGRectIsEmpty(CGRectIntersection(CGRectMake(minX,minY,maxX-minX,maxY-minY),display))) return NO;
    CGFloat width = hypot(b.x-a.x,b.y-a.y);
    if (!isfinite(width) || width <= 1) return NO;
    self.sourceProgress=self.progress; self.sourceCenter=c; self.sourceWidth=width;
    self.sourceRotation=atan2(b.y-a.y,b.x-a.x); self.sourceCaptured=YES;
    self.captureFailureReason=@"";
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
    self.grabStartTravel = travel;self.grabTravel = travel;
    self.grabReleased = NO;
    self.grabActive = YES;
    return YES;
}

- (void)updateGrabWithFixedFingerPoint:(CGPoint)finger
                          upwardTravel:(CGFloat)travel
                         fixedVelocity:(CGPoint)velocity {
    if (!self.grabActive || self.grabReleased || !isfinite(finger.x) || !isfinite(finger.y) ||
        !isfinite(travel)) return;
    self.grabFinger = finger;self.grabTravel = travel;
    self.grabVelocity = isfinite(velocity.x) && isfinite(velocity.y) ? velocity : CGPointZero;
}

- (void)releaseGrabWithFixedVelocity:(CGPoint)velocity {
    if (!self.grabActive || self.grabReleased) return;
    CFTimeInterval now = CACurrentMediaTime();
    self.glideCenter = [self grabCenterAtTime:now];
    self.glideWidth = [self grabWidthAtTime:now];
    self.glideVelocity = isfinite(velocity.x) && isfinite(velocity.y) ? velocity : self.grabVelocity;
    self.glideStartedAt = now;
    self.grabReleased = YES;
}

- (void)endGrab {
    self.grabActive = NO;self.grabReleased = NO;self.grabSourceView = nil;
}

- (CGFloat)heldScale {
    // Anchored at the commit: the first held frame is exactly the captured card.
    CGFloat scale = self.grabStartScale - self.grabScaleRate * (self.grabTravel - self.grabStartTravel);
    return fmin(fmax(scale, MIN(MFInteractiveShrinkMinimumGrabScale, self.grabStartScale)), 1);
}

- (CGPoint)grabCenterAtTime:(CFTimeInterval)time {
    if (!self.grabActive) return self.sourceCenter;
    if (self.grabReleased) {
        double dt = fmax(time - self.glideStartedAt, 0);
        double travel = MFInteractiveShrinkGlideTau * (1 - exp(-dt / MFInteractiveShrinkGlideTau));
        return CGPointMake(self.glideCenter.x + self.glideVelocity.x * travel,
                           self.glideCenter.y + self.glideVelocity.y * travel);
    }
    // The finger keeps the same point of the card under it as the card shrinks.
    CGFloat ratio = [self heldScale] / self.grabStartScale;
    return CGPointMake(self.grabFinger.x + (self.grabStartCenter.x - self.grabStartFinger.x) * ratio,
                       self.grabFinger.y + (self.grabStartCenter.y - self.grabStartFinger.y) * ratio);
}

- (CGFloat)grabWidthAtTime:(CFTimeInterval)time {
    (void)time;
    if (!self.grabActive) return self.sourceWidth;
    if (self.grabReleased) return self.glideWidth;
    return self.grabFullWidth * [self heldScale];
}

- (CGPoint)grabVelocityAtTime:(CFTimeInterval)time {
    if (!self.grabActive) return CGPointZero;
    if (!self.grabReleased) return self.grabVelocity;
    double decay = exp(-fmax(time - self.glideStartedAt, 0) / MFInteractiveShrinkGlideTau);
    return CGPointMake(self.glideVelocity.x * decay, self.glideVelocity.y * decay);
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
