#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
typedef NSInteger UIInterfaceOrientation;
enum { UIInterfaceOrientationUnknown = 0, UIInterfaceOrientationPortrait = 1,
       UIInterfaceOrientationPortraitUpsideDown = 2,
       UIInterfaceOrientationLandscapeRight = 3,
       UIInterfaceOrientationLandscapeLeft = 4 };
static inline BOOL UIInterfaceOrientationIsPortrait(UIInterfaceOrientation value) {
    return value == UIInterfaceOrientationPortrait ||
        value == UIInterfaceOrientationPortraitUpsideDown;
}
static inline BOOL UIInterfaceOrientationIsLandscape(UIInterfaceOrientation value) {
    return value == UIInterfaceOrientationLandscapeLeft ||
        value == UIInterfaceOrientationLandscapeRight;
}
enum { UIApplicationStateActive = 0,
       UISceneActivationStateForegroundActive = 0 };
static const CGFloat UIWindowLevelNormal = 0;
@class UIWindow, UIWindowScene;
@protocol UICoordinateSpace
@property(readonly) CGRect bounds;
@end
@interface MFTestCoordinateSpace:NSObject<UICoordinateSpace>
@property CGRect bounds;
@end
@interface UIScreen:NSObject
@property(strong) id<UICoordinateSpace> fixedCoordinateSpace;
@property CGRect bounds;
@end
@interface UIScene : NSObject
@property NSInteger activationState;
@end
@interface UIWindowScene : UIScene
@property(copy) NSArray<UIWindow *> *windows;
@property UIInterfaceOrientation interfaceOrientation;
@property(strong) id auditScene;
@property(strong) id<UICoordinateSpace> coordinateSpace;
@property(strong) UIScreen *screen;
- (id)_scene;
@end
@interface UIWindow : NSObject
@property BOOL hidden;
@property CGFloat alpha;
@property(strong) id rootViewController;
@property BOOL keyWindow;
@property BOOL isKeyWindow;
@property CGFloat windowLevel;
@property CGRect bounds;
@property(weak) UIWindowScene *windowScene;
@property(strong) UIScreen *screen;
@property CGAffineTransform transform,auditToScene,auditToFixed;
@property BOOL auditNonAffine;
@end
@interface UIWindow (CoordinateSampling)
- (CGPoint)convertPoint:(CGPoint)point toCoordinateSpace:(id<UICoordinateSpace>)space;
- (CGPoint)convertPoint:(CGPoint)point fromCoordinateSpace:(id<UICoordinateSpace>)space;
- (CGRect)convertRect:(CGRect)rect toCoordinateSpace:(id<UICoordinateSpace>)space;
@end
@interface UIApplication : NSObject
+ (instancetype)sharedApplication;
@property NSInteger applicationState;
@property(copy) NSSet<UIScene *> *connectedScenes;
@end
#define UIApplicationDidBecomeActiveNotification @"audit.app.active"
#define UISceneDidActivateNotification @"audit.scene.active"
#define UIWindowDidBecomeKeyNotification @"audit.window.key"
#define UIDeviceOrientationDidChangeNotification @"audit.orientation"
#define UISceneWillDeactivateNotification @"audit.scene.inactive"
#define UISceneDidEnterBackgroundNotification @"audit.scene.background"
#define UIWindowDidResignKeyNotification @"audit.window.resign"
#define UIApplicationWillResignActiveNotification @"audit.app.inactive"
#define UIApplicationDidEnterBackgroundNotification @"audit.app.background"
