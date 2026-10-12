#import "MFSmallWindowInteractiveShrink.h"
#include <math.h>
#import <QuartzCore/QuartzCore.h>
@interface MFSmallWindowInteractiveShrink ()
@property (nonatomic, assign, readwrite) BOOL underlayReady;
@property (nonatomic, copy, readwrite) NSString *captureFailureReason;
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
- (void)publishProgress:(CGFloat)progress ended:(BOOL)ended cancelled:(BOOL)cancelled {
    if (self.ended || self.cancelled) return;
    self.progress = isfinite(progress) ? fmax(0,fmin(1,progress)) : self.progress;
    self.ended=ended; self.cancelled=cancelled;
    if (self.updateHandler) self.updateHandler();
}
@end
