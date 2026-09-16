#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
typedef NS_ENUM(NSInteger,UIGestureRecognizerState){UIGestureRecognizerStatePossible=0,UIGestureRecognizerStateBegan,UIGestureRecognizerStateChanged,UIGestureRecognizerStateEnded,UIGestureRecognizerStateCancelled,UIGestureRecognizerStateFailed,UIGestureRecognizerStateRecognized=UIGestureRecognizerStateEnded};
@class UIGestureRecognizer,UIView,UIWindow,UIScreen;
@protocol UIGestureRecognizerDelegate<NSObject>
@optional
- (BOOL)gestureRecognizer:(UIGestureRecognizer*)g shouldReceiveTouch:(id)t;
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer*)g;
@end
@protocol UICoordinateSpace<NSObject>
@property CGRect bounds;
- (CGPoint)convertPoint:(CGPoint)p fromCoordinateSpace:(id)s;
@end
@interface UIView:NSObject
@property CGRect bounds;
@property BOOL hidden;
@property BOOL userInteractionEnabled;
@property CGFloat alpha;
@property(strong) UIView *superview;
@property(weak) UIWindow *window;
@end
@interface UIWindowScene:NSObject
@property(strong) id<UICoordinateSpace> coordinateSpace;
@end
@interface UIScreen:NSObject
@property(strong) id<UICoordinateSpace> coordinateSpace;
+ (instancetype)mainScreen;
@end
@interface UIWindow:UIView<UICoordinateSpace>
@property CGAffineTransform toPhysical;
@property BOOL physicalSpace;
@property(strong) UIScreen *screen;
@property(strong) UIWindowScene *windowScene;
@end
@interface UIApplication:NSObject
@property BOOL testLocked;
+ (instancetype)sharedApplication;
- (BOOL)isLocked;
@end
@interface UITouch:NSObject
@property(strong) UIWindow *window;
@property(strong) UIView *view;
@property NSTimeInterval timestamp;
@property CGPoint point;
- (CGPoint)locationInView:(UIView*)v;
@end
@interface UIEvent:NSObject @end
@interface UIGestureRecognizer:NSObject
@property UIGestureRecognizerState state;
@property BOOL enabled;
@property(weak) id<UIGestureRecognizerDelegate> delegate;
@property BOOL cancelsTouchesInView;
@property BOOL delaysTouchesBegan;
@property BOOL delaysTouchesEnded;
@property NSUInteger numberOfTouches;
- (instancetype)initWithTarget:(id)target action:(SEL)action;
- (instancetype)initWithCoder:(NSCoder*)coder;
- (BOOL)canPreventGestureRecognizer:(UIGestureRecognizer*)g;
- (BOOL)canBePreventedByGestureRecognizer:(UIGestureRecognizer*)g;
- (void)reset;
- (void)touchesBegan:(NSSet<UITouch*>*)t withEvent:(UIEvent*)e;
- (void)touchesMoved:(NSSet<UITouch*>*)t withEvent:(UIEvent*)e;
- (void)touchesEnded:(NSSet<UITouch*>*)t withEvent:(UIEvent*)e;
- (void)touchesCancelled:(NSSet<UITouch*>*)t withEvent:(UIEvent*)e;
@end
@interface NSValue(UIKitRects)
+ (instancetype)valueWithCGRect:(CGRect)r;
- (CGRect)CGRectValue;
@end
static inline NSString *NSStringFromCGRect(CGRect r){return [NSString stringWithFormat:@"%g,%g,%g,%g",r.origin.x,r.origin.y,r.size.width,r.size.height];}
static inline NSString *NSStringFromCGPoint(CGPoint p){return [NSString stringWithFormat:@"%g,%g",p.x,p.y];}
