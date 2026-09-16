#import <UIKit/UIKit.h>
#import "MFSmallWindowInteractionGeometry.h"
@interface MFKeyboardCarrierWindow:UIWindow
@property CGRect interactiveKeyboardFrame;
@property MFSmallWindowInteractionRegions interactionRegions;
@end
@interface MFKeyboardCarrierController:NSObject
@property(strong) MFKeyboardCarrierWindow *carrierWindow;
@property(strong) UIView *mountedHostView,*carrierViewportView;
+ (instancetype)sharedController;
- (BOOL)ownsPriorityInteractionAtScreenPoint:(CGPoint)p;
- (BOOL)ownsKeyboardInteractionAtPoint:(CGPoint)p inCoordinateSpace:(id<UICoordinateSpace>)s;
@end
