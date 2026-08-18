#import "MFPassThroughWindow.h"

#import "MFKeyboardCarrierController.h"

static NSUInteger MFKeyboardPriorityPassThroughLogCount = 0;

@implementation MFPassThroughWindow

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIScreen *screen = self.screen ?: UIScreen.mainScreen;
    CGPoint screenPoint = [self convertPoint:point
                           toCoordinateSpace:screen.coordinateSpace];
    if ([[MFKeyboardCarrierController sharedController]
            ownsPriorityInteractionAtScreenPoint:screenPoint]) {
        if (MFKeyboardPriorityPassThroughLogCount < 16) {
            MFKeyboardPriorityPassThroughLogCount += 1;
            NSLog(@"[MeiFlow] keyboard-carrier stage=priority-pass-through sourceLevel=%.2f point=%@ sample=%lu",
                  self.windowLevel,
                  NSStringFromCGPoint(screenPoint),
                  (unsigned long)MFKeyboardPriorityPassThroughLogCount);
        }
        return nil;
    }
    UIView *hitView = [super hitTest:point withEvent:event];
    if (hitView == self || hitView == self.passThroughBackgroundView) {
        return nil;
    }
    return hitView;
}

@end
