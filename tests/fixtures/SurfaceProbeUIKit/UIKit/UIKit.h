#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <QuartzCore/QuartzCore.h>

NS_ASSUME_NONNULL_BEGIN

static inline NSString *NSStringFromCGRect(CGRect rect) {
    return [NSString stringWithFormat:@"{%g,%g,%g,%g}",
            rect.origin.x, rect.origin.y,
            rect.size.width, rect.size.height];
}

static inline NSString *NSStringFromCGPoint(CGPoint point) {
    return [NSString stringWithFormat:@"{%g,%g}", point.x, point.y];
}

@class UIWindow;

@interface UIView : NSObject
@property(nonatomic, getter=isHidden) BOOL hidden;
@property(nonatomic) CGFloat alpha;
@property(nonatomic) CGRect bounds;
@property(nonatomic, copy) NSArray<UIView *> *subviews;
@property(nonatomic, strong) CALayer *layer;
@property(nonatomic, weak, nullable) UIWindow *window;
- (CGRect)convertRect:(CGRect)rect toView:(UIView *)view;
@end

@interface UIWindow : UIView
@end

NS_ASSUME_NONNULL_END
