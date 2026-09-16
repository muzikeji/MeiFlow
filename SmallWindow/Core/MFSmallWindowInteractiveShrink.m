#import "MFSmallWindowInteractiveShrink.h"
#include <math.h>
#import <QuartzCore/QuartzCore.h>
@interface MFSmallWindowInteractiveShrink ()
@property (nonatomic, assign, readwrite) BOOL underlayReady;
@end
@implementation MFSmallWindowInteractiveShrink
- (void)markUnderlayReady {
    if(self.underlayReady)return;
    self.underlayReady=YES;
    if(self.updateHandler)self.updateHandler();
}
- (BOOL)captureSourceView:(UIView *)view {
    if (![view isKindOfClass:UIView.class] || view.window == nil || CGRectIsEmpty(view.bounds)) return NO;
    id<UICoordinateSpace> fixed = view.window.screen.fixedCoordinateSpace;
    CALayer *sourceLayer=view.layer.presentationLayer ?: view.layer;
    CALayer *windowLayer=view.window.layer.presentationLayer ?: view.window.layer;
    CGPoint (^convert)(CGPoint)=^CGPoint(CGPoint p) {
        CGPoint windowPoint=[sourceLayer convertPoint:p toLayer:windowLayer];
        return [view.window convertPoint:windowPoint toCoordinateSpace:fixed];
    };
    CGPoint c=convert(CGPointMake(CGRectGetMidX(view.bounds),CGRectGetMidY(view.bounds)));
    CGPoint a=convert(CGPointZero);
    CGPoint b=convert(CGPointMake(view.bounds.size.width,0));
    CGFloat width = hypot(b.x-a.x,b.y-a.y);
    if (!isfinite(width) || width <= 1) return NO;
    self.sourceProgress=self.progress; self.sourceCenter=c; self.sourceWidth=width;
    self.sourceRotation=atan2(b.y-a.y,b.x-a.x); self.sourceCaptured=YES;
    return YES;
}
- (void)publishProgress:(CGFloat)progress ended:(BOOL)ended cancelled:(BOOL)cancelled {
    if (self.ended || self.cancelled) return;
    self.progress = isfinite(progress) ? fmax(0,fmin(1,progress)) : self.progress;
    self.ended=ended; self.cancelled=cancelled;
    if (self.updateHandler) self.updateHandler();
}
@end
