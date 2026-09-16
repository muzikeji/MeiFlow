#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
typedef NSInteger UIInterfaceOrientation;
enum { UIInterfaceOrientationUnknown=0, UIInterfaceOrientationPortrait=1,
    UIInterfaceOrientationPortraitUpsideDown=2, UIInterfaceOrientationLandscapeRight=3,
    UIInterfaceOrientationLandscapeLeft=4 };
static inline BOOL UIInterfaceOrientationIsPortrait(UIInterfaceOrientation v){return v==1||v==2;}
static inline BOOL UIInterfaceOrientationIsLandscape(UIInterfaceOrientation v){return v==3||v==4;}
static inline NSString *NSStringFromCGRect(CGRect r){return [NSString stringWithFormat:@"{{%g,%g},{%g,%g}}",r.origin.x,r.origin.y,r.size.width,r.size.height];}
@class UIImage,UIGestureRecognizer,UIWindowScene,UIWindow;
@interface UIView : NSObject
@property CGRect bounds;
@property(weak) UIWindow *window;
- (void)removeFromSuperview;
@end
@interface UIScreen:NSObject
+ (instancetype)mainScreen;
@property(strong) UIView *fixedCoordinateSpace;
@end
