#import "MFPassThroughWindow.h"

@implementation MFPassThroughWindow

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView *hitView = [super hitTest:point withEvent:event];
    if (hitView == self || hitView == self.passThroughBackgroundView) {
        return nil;
    }
    return hitView;
}

@end
