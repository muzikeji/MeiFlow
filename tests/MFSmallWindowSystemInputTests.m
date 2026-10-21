#import <UIKit/UIKit.h>
#import "MFSmallWindowEnvironment.h"
#import "MFKeyboardCarrierController.h"
#import "MFSystemLightweightGestureRecognizer.h"
#import "MFSystemMorePanelDismissGestureRecognizer.h"
#include <assert.h>
@interface MFSystemMiniGestureRecognizer (TargetAdmissionTest)
- (BOOL)target:(MFSystemMiniGestureTarget *)target admitsPoint:(CGPoint)point;
@end
static BOOL overlay,keyboardPriority;
static NSUInteger liveAssertions,registrations;
@implementation UIView @end
@implementation UIWindowScene @end
@implementation UIWindow
- (instancetype)init{self=[super init];if(self)self.toPhysical=CGAffineTransformIdentity;return self;}
- (CGPoint)convertPoint:(CGPoint)p fromCoordinateSpace:(id)s {return self.physicalSpace ? CGPointApplyAffineTransform(p,[(UIWindow*)s toPhysical]) : p;}
@end
@implementation UIScreen
+ (instancetype)mainScreen{static UIScreen*s;if(!s){s=[self new];UIWindow*w=[UIWindow new];w.bounds=CGRectMake(0,0,393,852);w.physicalSpace=YES;s.coordinateSpace=w;}return s;}
@end
@implementation UIApplication
+ (instancetype)sharedApplication {static id v;if(!v)v=[self new];return v;}
- (BOOL)isLocked{return self.testLocked;}
@end
@implementation UITouch
- (CGPoint)locationInView:(UIView*)v {(void)v;return self.point;}
@end
@implementation UIEvent @end
@implementation UIGestureRecognizer
- (instancetype)initWithTarget:(id)t action:(SEL)a {(void)t;(void)a;return [super init];}
- (instancetype)initWithCoder:(NSCoder*)c {(void)c;return [super init];}
- (BOOL)canPreventGestureRecognizer:(UIGestureRecognizer*)g {(void)g;return NO;}
- (BOOL)canBePreventedByGestureRecognizer:(UIGestureRecognizer*)g {(void)g;return YES;}
- (void)reset{self.state=UIGestureRecognizerStatePossible;self.numberOfTouches=0;}
- (void)touchesBegan:(NSSet*)t withEvent:(UIEvent*)e {(void)t;(void)e;}
- (void)touchesMoved:(NSSet*)t withEvent:(UIEvent*)e {(void)t;(void)e;}
- (void)touchesEnded:(NSSet*)t withEvent:(UIEvent*)e {(void)t;(void)e;}
- (void)touchesCancelled:(NSSet*)t withEvent:(UIEvent*)e {(void)t;(void)e;}
@end
@implementation NSValue(UIKitRects)
+ (instancetype)valueWithCGRect:(CGRect)r{return [self valueWithBytes:&r objCType:@encode(CGRect)];}
- (CGRect)CGRectValue{CGRect r;[self getValue:&r size:sizeof(r)];return r;}
@end
@implementation MFKeyboardCarrierController
+ (instancetype)sharedController{static id v;if(!v)v=[self new];return v;}
- (BOOL)ownsPriorityInteractionAtScreenPoint:(CGPoint)p{(void)p;return keyboardPriority;}
- (BOOL)ownsKeyboardInteractionAtPoint:(CGPoint)p inCoordinateSpace:(id<UICoordinateSpace>)s{(void)p;(void)s;return keyboardPriority;}
@end
@interface Assertion:NSObject
@property BOOL invalidated;
- (void)invalidate;
@end
@implementation Assertion
- (instancetype)init{self=[super init];if(self)liveAssertions++;return self;}
- (void)invalidate{assert(!self.invalidated);self.invalidated=YES;liveAssertions--;}
@end
@interface SBSystemGestureManager:NSObject
+ (instancetype)mainDisplayManager;
- (id)acquireSystemGestureDisableAssertionForReason:(id)r exceptSystemGestureTypes:(id)t;
@end
@implementation SBSystemGestureManager
+ (instancetype)mainDisplayManager{static id v;if(!v)v=[self new];return v;}
- (id)acquireSystemGestureDisableAssertionForReason:(id)r exceptSystemGestureTypes:(id)t{assert(r&&[t isKindOfClass:NSSet.class]);return [Assertion new];}
@end
BOOL MFRegisterSystemGlobalGestureRecognizer(UIGestureRecognizer*g,NSDictionary**d){assert(g);registrations++;if(d)*d=@{};return YES;}
BOOL MFSystemOverlayOccludesStablePresentations(NSDictionary**d){if(d)*d=@{};return overlay;}
UIWindowScene *MFMainSpringBoardWindowScene(void){static UIWindowScene*s;if(!s){s=[UIWindowScene new];UIWindow*w=[UIWindow new];w.bounds=CGRectMake(0,0,393,852);s.coordinateSpace=w;}return s;}
@interface UIKeyboardTestView:UIView @end
@implementation UIKeyboardTestView @end
static UITouch *touch(CGFloat x,CGFloat y,double time){UITouch*t=[UITouch new];t.point=CGPointMake(x,y);t.timestamp=time;t.window=[UIWindow new];t.window.bounds=CGRectMake(0,0,393,852);t.view=[UIView new];return t;}
static void begin(MFSystemMiniGestureRecognizer*g,UITouch*t){assert([g gestureRecognizer:g shouldReceiveTouch:t]);g.numberOfTouches=1;assert([g gestureRecognizerShouldBegin:g]);[g touchesBegan:[NSSet setWithObject:t] withEvent:nil];assert(g.state==UIGestureRecognizerStateBegan&&g.assertionActive);assert([g canPreventGestureRecognizer:[UIGestureRecognizer new]]);}
static void end(MFSystemMiniGestureRecognizer*g,UITouch*t){[g touchesEnded:[NSSet setWithObject:t] withEvent:nil];assert(!g.assertionActive);g.numberOfTouches=0;[g reset];}
int main(void){@autoreleasepool{
 MFSystemLightweightGestureRecognizer*g=[MFSystemLightweightGestureRecognizer sharedRecognizer];MFSystemMiniGestureRecognizer*m=[MFSystemMiniGestureRecognizer sharedRecognizer];assert(g!=m);
 assert([g ensureSystemRegistrationWithDetails:nil]);assert([m ensureSystemRegistrationWithDetails:nil]);assert(registrations==2&&liveAssertions==0);
 // Edge restore starts completely outside the display. The input owner must
 // be reservable before the first animation tick, without claiming its future
 // destination or accepting touches on the underlying workspace.
 for (NSUInteger landscape=0;landscape<2;landscape++) {
  for (NSUInteger left=0;left<2;left++) {
   CGRect display=landscape?CGRectMake(0,0,852,393):CGRectMake(0,0,393,852);
   __block CGRect frame=CGRectMake(left?-80:display.size.width,100,80,160);
   __block BOOL moving=YES;
   NSUInteger generation=30+landscape*2+left;
   MFSystemMiniGestureTargetProvider provider=^MFSystemMiniGestureTarget*{
    MFSystemMiniGestureTarget *v=[[MFSystemMiniGestureTarget alloc]initWithIdentity:@"edge-restore"
     generation:generation visualFrame:frame displayBounds:display anchoredLeft:left anchoredAtTop:NO];
    v.allowsOffscreenTransition=moving;return v;
   };
   assert([m publishTargetIdentity:@"edge-restore" generation:generation targetProvider:provider
    interactionHandler:^(__unused MFSystemMiniGestureRecognizer*r){}] && "restore must reserve its owner before the first visible animation frame");
   assert([m isArmedForTargetIdentity:@"edge-restore" generation:generation]);
   assert(![m target:provider() admitsPoint:CGPointMake(left?40:display.size.width-40,180)]);
   assert(liveAssertions==0 && "owner publication alone must never acquire a touch assertion");
   moving=NO;assert(![m isArmedForTargetIdentity:@"edge-restore" generation:generation] && "a stopped offscreen window is invalid");
   moving=YES;frame.origin.x=left?-40:display.size.width-40;
   assert([m target:provider() admitsPoint:CGPointMake(left?20:display.size.width-20,180)]);
   assert(![m target:provider() admitsPoint:CGPointMake(left?70:display.size.width-70,180)]);
   frame.origin.x=left?12:display.size.width-92;moving=NO;
   assert([m isArmedForTargetIdentity:@"edge-restore" generation:generation]);
   [m withdrawTargetIdentity:@"edge-restore" generation:generation];
   assert(![m isArmedForTargetIdentity:@"edge-restore" generation:generation]);
  }
 }
 __block MFSystemLightweightGestureTarget *target=[[MFSystemLightweightGestureTarget alloc] initWithIdentity:@"a" generation:1 visualFrame:CGRectMake(90,150,220,450) displayBounds:CGRectMake(0,0,393,852) anchoredLeft:NO anchoredAtTop:NO];target.contentFrame=CGRectMake(90,150,220,420);target.whiteBarFrame=CGRectMake(145,570,100,30);target.backgroundBounds=CGRectMake(8,20,377,798);target.excludedRects=@[[NSValue valueWithCGRect:CGRectMake(10,20,50,70)]];
 MFSystemLightweightGestureTarget *restoring=[[MFSystemLightweightGestureTarget alloc]initWithIdentity:@"edge-to-lightweight" generation:70 visualFrame:CGRectMake(-220,100,220,450) displayBounds:CGRectMake(0,0,393,852) anchoredLeft:YES anchoredAtTop:NO];
 restoring.contentFrame=CGRectMake(-220,100,220,420);restoring.whiteBarFrame=CGRectMake(-170,520,100,30);
 restoring.backgroundBounds=CGRectMake(8,20,377,798);restoring.allowsOffscreenTransition=YES;
 assert([g publishTargetIdentity:@"edge-to-lightweight" generation:70 targetProvider:^MFSystemMiniGestureTarget*{return restoring;} interactionHandler:^(__unused MFSystemMiniGestureRecognizer*r){}]);
 assert([g isArmedForTargetIdentity:@"edge-to-lightweight" generation:70]);
 assert(![g gestureRecognizer:g shouldReceiveTouch:touch(190,400,.2)] && "an invisible restoring window must not claim the workspace");
 assert(liveAssertions==0);
 restoring.allowsOffscreenTransition=NO;assert(![g isArmedForTargetIdentity:@"edge-to-lightweight" generation:70]);
 [g withdrawTargetIdentity:@"edge-to-lightweight" generation:70];
 NSMutableArray *actions=[NSMutableArray new];
 assert([g publishTargetIdentity:@"a" generation:1 targetProvider:^MFSystemMiniGestureTarget*{return target;} interactionHandler:^(MFSystemMiniGestureRecognizer*r){if(r.state==UIGestureRecognizerStateEnded&&r.terminalIntent!=MFSystemMiniGestureIntentNone)[actions addObject:@(r.terminalIntent)];}]);
 assert([g isArmedForTargetIdentity:@"a" generation:1]);
 target.pointExclusionHandler=^BOOL(CGPoint p){return p.x>315 && p.y<400;};
 assert(![g gestureRecognizer:g shouldReceiveTouch:touch(320,300,0.5)]);
 // Empty Dock slots remain workspace touches, not an invisible passthrough area.
 UITouch *emptyDock=touch(320,500,0.6);begin(g,emptyDock);emptyDock.timestamp=0.7;end(g,emptyDock);
 assert(([actions isEqual:@[@(MFSystemMiniGestureIntentYieldToWorkspace)]]));[actions removeAllObjects];
 assert(![g gestureRecognizer:g shouldReceiveTouch:touch(190,400,1)]);assert(![g gestureRecognizer:g shouldReceiveTouch:touch(15,40,1)]);
 UITouch*t=touch(35,300,1);begin(g,t);assert(actions.count==0);t.point=CGPointMake(40,330);t.timestamp=1.2;end(g,t);assert(([actions isEqual:@[@(MFSystemMiniGestureIntentYieldToWorkspace)]]));[actions removeAllObjects];
 // Both taps are owned from touch-down. First tap is inert, never a yield.
 t=touch(190,585,2);begin(g,t);t.timestamp=2.1;end(g,t);assert(actions.count==0);
 t=touch(192,584,2.25);begin(g,t);t.timestamp=2.35;end(g,t);assert(([actions isEqual:@[@(MFSystemMiniGestureIntentClose)]]));[actions removeAllObjects];
 // 1.0.4-001: with the switch on, a second tap outside the window within the
 // tap-pair window closes instead of yielding. The first tap still yields (the
 // shell defers acting on it); off, both taps yield as before.
 target.outsideDoubleTapCloses=YES;
 t=touch(60,700,7);begin(g,t);t.timestamp=7.1;end(g,t);assert(([actions isEqual:@[@(MFSystemMiniGestureIntentYieldToWorkspace)]]) && "first outside tap still yields");
 t=touch(63,702,7.3);begin(g,t);t.timestamp=7.4;end(g,t);assert(([actions isEqual:@[@(MFSystemMiniGestureIntentYieldToWorkspace),@(MFSystemMiniGestureIntentClose)]]) && "second outside tap in the pair window closes");[actions removeAllObjects];
 t=touch(60,700,8);begin(g,t);t.timestamp=8.1;end(g,t);
 t=touch(63,702,8.6);begin(g,t);t.timestamp=8.7;end(g,t);assert(([actions isEqual:@[@(MFSystemMiniGestureIntentYieldToWorkspace),@(MFSystemMiniGestureIntentYieldToWorkspace)]]) && "a late second tap is two single taps");[actions removeAllObjects];
 t=touch(60,700,9.5);begin(g,t);t.timestamp=9.6;end(g,t);
 t=touch(120,760,9.8);begin(g,t);t.timestamp=9.9;end(g,t);assert(([actions isEqual:@[@(MFSystemMiniGestureIntentYieldToWorkspace),@(MFSystemMiniGestureIntentYieldToWorkspace)]]) && "a far second tap is two single taps");[actions removeAllObjects];
 t=touch(190,585,10);begin(g,t);t.timestamp=10.1;end(g,t);assert(actions.count==0);
 t=touch(60,700,10.3);begin(g,t);t.timestamp=10.4;end(g,t);assert(([actions isEqual:@[@(MFSystemMiniGestureIntentYieldToWorkspace)]]) && "a white-bar tap never pairs with an outside tap");[actions removeAllObjects];
 t=touch(60,700,11);begin(g,t);t.point=CGPointMake(60,740);t.timestamp=11.2;end(g,t);
 t=touch(60,742,11.4);begin(g,t);t.timestamp=11.5;end(g,t);assert(([actions isEqual:@[@(MFSystemMiniGestureIntentYieldToWorkspace),@(MFSystemMiniGestureIntentYieldToWorkspace)]]) && "a drag is not a tap");[actions removeAllObjects];
 target.outsideDoubleTapCloses=NO;
 t=touch(60,700,12);begin(g,t);t.timestamp=12.1;end(g,t);
 t=touch(63,702,12.3);begin(g,t);t.timestamp=12.4;end(g,t);assert(([actions isEqual:@[@(MFSystemMiniGestureIntentYieldToWorkspace),@(MFSystemMiniGestureIntentYieldToWorkspace)]]) && "switch off: outside taps only yield");[actions removeAllObjects];
 t=touch(190,585,3);begin(g,t);
 assert(![g gestureRecognizer:g shouldReceiveTouch:touch(35,300,3.1)]);
 assert(g.latchedRegion==MFSmallWindowInputRegionWhiteBar && "a rejected second finger must not erase the first gesture");
 t.point=CGPointMake(190,525);t.timestamp=3.2;[g touchesMoved:[NSSet setWithObject:t] withEvent:nil];t.point=CGPointMake(190,584);t.timestamp=3.3;end(g,t);assert(actions.count==0 && "returning to the grab point must cancel an earlier Mini candidate");[actions removeAllObjects];
 t=touch(190,585,4);begin(g,t);t.point=CGPointMake(190,650);t.timestamp=4.2;end(g,t);assert(([actions isEqual:@[@(MFSystemMiniGestureIntentFullscreen)]]));[actions removeAllObjects];
 t=touch(190,585,5);t.view=[UIKeyboardTestView new];assert(![g gestureRecognizer:g shouldReceiveTouch:t]);
 overlay=YES;assert(![g gestureRecognizer:g shouldReceiveTouch:touch(35,300,5)]);overlay=NO;
 UIApplication.sharedApplication.testLocked=YES;assert(![g gestureRecognizer:g shouldReceiveTouch:touch(35,300,5)]);UIApplication.sharedApplication.testLocked=NO;
 keyboardPriority=YES;assert(![g gestureRecognizer:g shouldReceiveTouch:touch(35,300,5)]);keyboardPriority=NO;assert(liveAssertions==0);
 // The physical outward axis may be rotated relative to SpringBoard's
 // coordinate space. Latch it on touch-down for both landscape directions.
 for(NSUInteger axis=0;axis<3;axis++){
  CGPoint normal=axis==0?CGPointMake(1,0):axis==1?CGPointMake(0,-1):CGPointMake(0,1);
  target.whiteBarOutwardNormal=normal;
  for(int outward=0;outward<2;outward++){
   double time=10+axis*4+outward;
   t=touch(190,585,time);begin(g,t);
   // Updating the published geometry cannot reverse an already owned swipe.
   target.whiteBarOutwardNormal=CGPointMake(-normal.x,-normal.y);
   CGFloat delta=outward?65:-65;t.point=CGPointMake(190+normal.x*delta,585+normal.y*delta);t.timestamp=time+.3;end(g,t);
   assert(actions.count==1&&[actions[0] integerValue]==(outward?MFSystemMiniGestureIntentFullscreen:MFSystemMiniGestureIntentMinimizeLightweight));[actions removeAllObjects];
   target.whiteBarOutwardNormal=normal;
  }
 }
 target.whiteBarOutwardNormal=CGPointZero;
 // Withdrawal cancels the in-flight gesture and cannot emit a stale action.
 t=touch(190,585,6);begin(g,t);[g withdrawTargetIdentity:@"a" generation:1];assert(liveAssertions==0);end(g,t);assert(actions.count==0);assert(![g gestureRecognizer:g shouldReceiveTouch:touch(35,300,6.5)]);
 // Mini's separate registered owner keeps its behavior; Edge exclusion wins.
 MFSystemMiniGestureTarget *mt=[[MFSystemMiniGestureTarget alloc] initWithIdentity:@"mini" generation:1 visualFrame:CGRectMake(10,20,50,70) displayBounds:CGRectMake(0,0,393,852) anchoredLeft:YES anchoredAtTop:YES];mt.excludedRects=@[[NSValue valueWithCGRect:CGRectMake(10,20,15,70)]];
 assert([m publishTargetIdentity:@"mini" generation:1 targetProvider:^MFSystemMiniGestureTarget*{return mt;} interactionHandler:^(MFSystemMiniGestureRecognizer*r){if(r.state==UIGestureRecognizerStateEnded)[actions addObject:@(r.terminalIntent)];}]);assert(![m gestureRecognizer:m shouldReceiveTouch:touch(15,40,7)]);t=touch(40,40,7);begin(m,t);t.timestamp=7.1;end(m,t);assert(([actions isEqual:@[@(MFSystemMiniGestureIntentRestoreLightweight)]]));assert(liveAssertions==0);
 [actions removeAllObjects];
 // The root Scene stays portrait while the physical display is landscape.
 // A physical upward swipe at the top must close, not hide at a side.
 UIScreen.mainScreen.coordinateSpace.bounds=CGRectMake(0,0,852,393);
 for(NSUInteger side=0;side<2;side++){
  __block MFSystemMiniGestureTarget*land=[[MFSystemMiniGestureTarget alloc] initWithIdentity:@"land" generation:10+side visualFrame:CGRectMake(765,12,76,145) displayBounds:CGRectMake(0,0,852,393) anchoredLeft:NO anchoredAtTop:YES];
  assert([m publishTargetIdentity:@"land" generation:10+side targetProvider:^MFSystemMiniGestureTarget*{return land;} interactionHandler:^(MFSystemMiniGestureRecognizer*r){if(r.state==UIGestureRecognizerStateEnded)[actions addObject:@(r.terminalIntent)];}]);
  t=touch(side?80:313,side?52:800,30+side);
  t.window.toPhysical=side?CGAffineTransformMake(0,1,-1,0,852,0):CGAffineTransformMake(0,-1,1,0,0,393);
  begin(m,t);t.point=side?CGPointMake(20,52):CGPointMake(373,800);t.timestamp+=.2;end(m,t);
  assert(actions.count==1&&[actions[0] integerValue]==MFSystemMiniGestureIntentClose);[actions removeAllObjects];
 }
 // Modal outside dismissal owns the first touch, including a keyboard underneath.
 MFSystemMorePanelDismissGestureRecognizer *modal=[MFSystemMorePanelDismissGestureRecognizer sharedRecognizer];
 assert([modal ensureSystemRegistrationWithDetails:nil]);
 __block BOOL visible=YES;__block NSUInteger dismissed=0;
 MFSystemMiniGestureTarget *panel=[[MFSystemMiniGestureTarget alloc] initWithIdentity:@"panel" generation:7 visualFrame:CGRectMake(0,0,852,393) displayBounds:CGRectMake(0,0,852,393) anchoredLeft:NO anchoredAtTop:NO];
 panel.excludedRects=@[[NSValue valueWithCGRect:CGRectMake(122,5,177,383)]];
 assert([modal publishTargetIdentity:@"panel" generation:7 targetProvider:^MFSystemMiniGestureTarget*{return visible?panel:nil;} interactionHandler:^(MFSystemMiniGestureRecognizer*r){if(visible&&r.state==UIGestureRecognizerStateEnded)dismissed++;}]);
 assert(![modal gestureRecognizer:modal shouldReceiveTouch:touch(160,100,40)]);
 keyboardPriority=YES;t=touch(600,200,40);t.view=[UIKeyboardTestView new];begin(modal,t);
 assert(dismissed==0&&liveAssertions==1);t.timestamp+=.1;end(modal,t);assert(dismissed==1&&liveAssertions==0);
 t=touch(600,200,41);begin(modal,t);visible=NO;[modal withdrawTargetIdentity:@"panel" generation:7];end(modal,t);
 assert(dismissed==1&&liveAssertions==0);keyboardPriority=NO;
 puts("MFSmallWindowSystemInputTests passed: actual recognizers, region exclusion, first-tap consumption, double-tap, outside double-tap close behind its switch, pan, withdrawal, Mini coexistence");
}}
