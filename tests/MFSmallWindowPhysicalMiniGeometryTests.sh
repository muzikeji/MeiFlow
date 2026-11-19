#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-physical-mini.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
python3 - "$MF_ROOT" "$MF_TMP/test.m" <<'PY'
from pathlib import Path
import sys
r=Path(sys.argv[1]);s=(r/'SmallWindow/Presentation/MFSmallWindowShellPresenter.m').read_text()
a=s.index('- (CGFloat)minimumCompactPhysicalCenterY {');b=s.index('\n- (void)handleSystemMiniGesture:',a)
ma=s.index('- (BOOL)minimizeHostViewForRequest:');mb=s.index('\n- (void)setNextMiniAnchorOnLeft:',ma)
minimize=s[ma:mb]
da=s.index('- (void)setNextMiniEntryRestoresExistingCenter');db=s.index('\n- (void)clearPendingMiniAnchorOverride',da)
disposition=s[da:db]
pa=s.index('static NSString *MFShellLandscapeGeometryComponent(');pb=s.index('static CGRect MFShellIndicatorFrame',pa);profile=s[pa:pb]
ra=s.index('- (void)reloadGlobalLightweightGeometry {');rb=s.index('\n- (BOOL)attachHostView:',ra);reload=s[ra:rb]
hs=s.index('- (void)handleSystemMiniGesture:');cs=s.index('if (gesture.state == UIGestureRecognizerStateCancelled ||',hs);cs=s.index('CGPoint anchor =',cs);ce=s.index('        return;',cs)
cancel='- (void)cancelMiniForTest { CGPoint translation=CGPointZero; NSString *identity=@"test"; NSUInteger generation=1;\n'+s[cs:ce]+'}\n'
m=(r/'SmallWindow/Geometry/MFSmallWindowDisplayCoordinateMapper.m').read_text();m=m[m.index('CGPoint MFSmallWindowPhysicalPointForView('):]
head=r'''#import <Foundation/Foundation.h>
#ifndef MFVerboseLog
#define MFVerboseLog(...) NSLog(__VA_ARGS__)
#endif
#import <CoreGraphics/CoreGraphics.h>
#import "MFSmallWindowPresentationGeometry.h"
#include <assert.h>
#include <math.h>
static double MFClamp(double x,double a,double b){return fmin(fmax(x,a),b);}
static const double MFSmallWindowCompactScale=.34;
static __attribute__((unused)) double MFShellAnimationDuration(double d){return d;}
static NSString *NSStringFromCGPoint(CGPoint p){return [NSString stringWithFormat:@"%g,%g",p.x,p.y];}
static const double MFSmallWindowMinimumScale=.7,MFSmallWindowMaximumScale=1.35;
static NSMutableDictionary *preferences;
static CGFloat MFSmallWindowGlobalGeometryPreferenceCGFloat(NSString *key,NSString *legacy,CGFloat fallback){(void)legacy;NSNumber*n=preferences[key];return n?n.doubleValue:fallback;}
static BOOL MFSetSmallWindowGlobalGeometryPreferenceValues(NSDictionary<NSString*,NSNumber*> *values){[preferences addEntriesFromDictionary:values];return YES;}
@interface Space:NSObject
@property CGRect bounds;
@end
@implementation Space @end
@interface UIScreen:NSObject
@property(strong) Space *coordinateSpace;
+ (UIScreen *)mainScreen;
@end
@implementation UIScreen
+ (UIScreen *)mainScreen{return nil;}
@end
@interface Layout:NSObject
@property CGRect layoutFrame;
@end
@implementation Layout @end
@class Controller;
@interface UIView:NSObject
@property(strong) UIView *window;
@property(strong) UIScreen *screen;
@property(strong) Layout *safeAreaLayoutGuide;
@property(strong) Controller *rootViewController;
@property CGRect bounds;
@property CGPoint center;
@property CGAffineTransform transform;
@property CGFloat alpha;
@property BOOL hidden;
+ (void)animateWithDuration:(double)d animations:(void (^)(void))animations;
@property CGAffineTransform physical;
- (CGPoint)convertPoint:(CGPoint)p toCoordinateSpace:(id)s;
- (CGPoint)convertPoint:(CGPoint)p fromCoordinateSpace:(id)s;
- (CGRect)convertRect:(CGRect)r toCoordinateSpace:(id)s;
@end
@implementation UIView
+ (void)animateWithDuration:(double)d animations:(void (^)(void))animations{(void)d;animations();}
- (CGPoint)convertPoint:(CGPoint)p toCoordinateSpace:(id)s{(void)s;return CGPointApplyAffineTransform(p,self.physical);}
- (CGPoint)convertPoint:(CGPoint)p fromCoordinateSpace:(id)s{(void)s;return CGPointApplyAffineTransform(p,CGAffineTransformInvert(self.physical));}
- (CGRect)convertRect:(CGRect)r toCoordinateSpace:(id)s{(void)s;return CGRectApplyAffineTransform(r,self.physical);}
@end
@interface MFSmallWindowRequest:NSObject @end
@implementation MFSmallWindowRequest @end
static NSError *MFShellError(NSInteger code,NSString *message){return [NSError errorWithDomain:@"test" code:code userInfo:@{NSLocalizedDescriptionKey:message}];}
@interface Controller:NSObject
@property(strong) UIView *view;
@end
@implementation Controller @end
'''
klass=r'''
@interface Presenter:NSObject
@property(strong) UIView *overlayWindow;
@property(strong) UIView *shellView;
@property(strong) UIView *hostView;
@property MFSmallWindowPresentationGeometry presentationGeometry;
@property CGPoint compactCenter,compactDragStartCenter;
@property BOOL compactOnLeft,pendingCompactSideValid,pendingCompactOnLeft,persistedCompactSideValid;
@property BOOL pendingMiniEntryRestoresExistingCenter;
@property BOOL compact,edgeHidden,miniSystemInputFailClosed,hostRevealed;
@property NSUInteger presentationTransitionGeneration;
@property CGFloat lastLightweightDirectedVelocity;
@property(copy) NSString *lastInteraction;
@property(copy) NSString *geometryBundleIdentifier;
@property BOOL portraitLandscapeCardActive,landscapeWorkspaceActive;
@property CGFloat currentScale;
@property CGPoint normalCenter;
@property CGSize targetContentSize;
@end
@implementation Presenter
- (BOOL)hasStableGeometryCoordinateSpace{return self.overlayWindow.rootViewController.view.window != nil;}
- (void)emitInteractionEvent:(NSString*)event details:(NSDictionary*)details{(void)event;(void)details;}
- (CGPoint)clampedCenter:(CGPoint)c scale:(CGFloat)scale{(void)scale;return c;}
- (MFSmallWindowPresentationGeometry)currentPresentationGeometryForDisplayBounds:(CGRect)bounds nativeContentSize:(CGSize)size{(void)bounds;(void)size;return self.presentationGeometry;}
- (CGAffineTransform)shellTransformForScale:(CGFloat)scale{return CGAffineTransformMakeScale(scale,scale);}
- (void)applyWindowLevelForCurrentPresentationRole{}
- (void)animateLiveToCenter:(CGPoint)center scale:(CGFloat)scale alpha:(CGFloat)alpha duration:(NSTimeInterval)duration initialVelocity:(CGFloat)velocity completion:(dispatch_block_t)completion{(void)duration;(void)velocity;self.shellView.center=center;self.shellView.transform=[self shellTransformForScale:scale];self.shellView.alpha=alpha;if(completion)completion();}
- (void)animateLiveToCenter:(CGPoint)center scale:(CGFloat)scale alpha:(CGFloat)alpha duration:(NSTimeInterval)duration completion:(dispatch_block_t)completion{[self animateLiveToCenter:center scale:scale alpha:alpha duration:duration initialVelocity:0 completion:completion];}
- (void)updateInteractionRegions{}
- (void)updateCompactInputControlFrame{}
- (void)persistGeometry{}
- (void)persistLightweightGeometry{}
'''
main=r'''
@end
@interface Presenter (MiniEntryTarget)
- (CGPoint)miniEntryCenterForLeft:(BOOL)left;
- (void)setNextMiniEntryRestoresExistingCenter;
@end
static void near(double a,double b){assert(fabs(a-b)<.001);}
int main(void){@autoreleasepool{
 for(int direction=0;direction<3;direction++){
  Presenter*p=[Presenter new];UIView*w=[UIView new];w.window=w;w.screen=[UIScreen new];w.screen.coordinateSpace=[Space new];
  w.rootViewController=[Controller new];UIView*root=[UIView new];root.window=w;w.rootViewController.view=root;
  CGRect display=direction?CGRectMake(0,0,852,393):CGRectMake(0,0,393,852);w.screen.coordinateSpace.bounds=display;
  root.physical=direction==0?CGAffineTransformIdentity:direction==1?CGAffineTransformMake(0,-1,1,0,0,393):CGAffineTransformMake(0,1,-1,0,852,0);
  p.overlayWindow=w;p.shellView=[UIView new];p.shellView.bounds=CGRectMake(0,0,200,383);
  p.presentationGeometry=(MFSmallWindowPresentationGeometry){.valid=true,.miniRoleScale=.38,.miniLeftCenter={0,100}};
  // Both components must survive a free drag. Settling changes only X.
  CGPoint free=[p clampedCompactPhysicalCenter:CGPointMake(200,220)];near(free.x,200);near(free.y,220);
  CGPoint higher=[p clampedCompactPhysicalCenter:CGPointMake(200,160)];near(higher.x,200);near(higher.y,160);
  for(int left=0;left<2;left++){
   CGPoint local=[p compactCenterForLeft:left preferredPhysicalY:220];
   CGPoint physical=MFSmallWindowPhysicalPointForView(root,local);
   near(physical.y,220);near(physical.x,left?48:display.size.width-48);
   CGPoint top=MFSmallWindowPhysicalPointForView(root,[p compactCenterForLeft:left preferredPhysicalY:-500]);
   near(top.y,[p minimumCompactPhysicalCenterY]);
   p.compactCenter=local;CGPoint again=MFSmallWindowPhysicalPointForView(root,[p compactCenterForLeft:left]);near(again.y,220);
   assert([p respondsToSelector:@selector(miniEntryCenterForLeft:)] &&
       "Presenter must distinguish a fresh Mini entry from an existing dragged Mini");
   p.landscapeWorkspaceActive=direction!=0;
   // Portrait: the stored height every App shares (100), not the one this
   // window's own Mini last had (220). Landscape: always the top.
   CGPoint entry=MFSmallWindowPhysicalPointForView(root,[p miniEntryCenterForLeft:left]);
   near(entry.y,direction?[p minimumCompactPhysicalCenterY]:100);
   // A finger can interrupt restoration while only part of the Mini is visible.
   // Cancelling that finger must return to a legal edge anchor, not freeze the
   // intermediate, partly offscreen animation position.
   p.compactOnLeft=left;p.compactDragStartCenter=CGPointMake(left?-10:display.size.width+10,220);
   [p cancelMiniForTest];CGPoint cancelled=MFSmallWindowPhysicalPointForView(root,p.shellView.center);
   near(cancelled.x,left?48:display.size.width-48);near(cancelled.y,220);
   if(direction){
    p.hostView=[UIView new];p.hostView.bounds=CGRectMake(0,0,393,852);
    p.targetContentSize=CGSizeMake(393,852);p.currentScale=.8;
    p.compactCenter=local;p.pendingCompactSideValid=YES;p.pendingCompactOnLeft=left;
    assert([p minimizeHostViewForRequest:nil error:nil]);
    CGPoint minimized=MFSmallWindowPhysicalPointForView(root,p.compactCenter);
    near(minimized.x,left?48:display.size.width-48);
    near(minimized.y,[p minimumCompactPhysicalCenterY]);
    p.compact=NO;p.compactCenter=local;
    assert([p respondsToSelector:
        @selector(setNextMiniEntryRestoresExistingCenter)] &&
        "rollback must explicitly distinguish restoration from fresh entry");
    [p setNextMiniEntryRestoresExistingCenter];
    p.pendingCompactSideValid=YES;p.pendingCompactOnLeft=left;
    assert([p minimizeHostViewForRequest:nil error:nil]);
    CGPoint restored=MFSmallWindowPhysicalPointForView(root,p.compactCenter);
    near(restored.y,220);
    // The restoration disposition is one-shot; the next real entry is top.
    p.compact=NO;p.compactCenter=local;
    p.pendingCompactSideValid=YES;p.pendingCompactOnLeft=left;
    assert([p minimizeHostViewForRequest:nil error:nil]);
    CGPoint freshAgain=MFSmallWindowPhysicalPointForView(root,p.compactCenter);
    near(freshAgain.y,[p minimumCompactPhysicalCenterY]);
    p.compact=NO;p.compactCenter=local;
   }
  }
  if(direction){
   preferences=[@{@"LandscapeWorkspaceCenterXRatio":@.487,@"LandscapeWorkspaceScale":@1} mutableCopy];
   p.geometryBundleIdentifier=@"test";p.landscapeWorkspaceActive=YES;
   // A prior wide window's old mixed position must not move a fresh portrait card.
   p.targetContentSize=CGSizeMake(393,852);p.normalCenter=MFSmallWindowViewPointForPhysicalPoint(root,CGPointMake(222,196.5));
   [p reloadGlobalLightweightGeometry];near(MFSmallWindowPhysicalPointForView(root,p.normalCenter).x,222);
   // Same display, different content shape: each saved position is independent.
   preferences[MFShellLandscapeGeometryComponent(@"CenterXRatio",CGSizeMake(852,393))]=@.8;
   preferences[MFShellLandscapeGeometryComponent(@"CenterYRatio",CGSizeMake(852,393))]=@.5;
   p.targetContentSize=CGSizeMake(852,393);[p reloadGlobalLightweightGeometry];near(MFSmallWindowPhysicalPointForView(root,p.normalCenter).x,681.6);
   preferences[MFShellLandscapeGeometryComponent(@"CenterXRatio",CGSizeMake(393,852))]=@.3;
   p.targetContentSize=CGSizeMake(393,852);[p reloadGlobalLightweightGeometry];near(MFSmallWindowPhysicalPointForView(root,p.normalCenter).x,255.6);
   p.targetContentSize=CGSizeMake(852,393);[p reloadGlobalLightweightGeometry];near(MFSmallWindowPhysicalPointForView(root,p.normalCenter).x,681.6);
  }
  CGPoint localVector=CGPointApplyAffineTransform(CGPointMake(0,0),CGAffineTransformInvert(root.physical));
  CGPoint end=CGPointApplyAffineTransform(CGPointMake(35,-70),CGAffineTransformInvert(root.physical));
  CGPoint vector=MFSmallWindowPhysicalVectorForView(root,CGPointMake(end.x-localVector.x,end.y-localVector.y));near(vector.x,35);near(vector.y,-70);
 }
 puts("MFSmallWindowPhysicalMiniGeometryTests passed: actual presenter anchors, free two-axis movement, both landscape bases, edge-independent top and physical vectors");
}}
'''
Path(sys.argv[2]).write_text(head+profile+m+klass+reload+s[a:b]+minimize+disposition+cancel+main)
PY
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation -framework CoreGraphics \
 -I "$MF_ROOT/SmallWindow/Geometry" "$MF_ROOT/SmallWindow/Geometry/MFSmallWindowPresentationGeometry.c" "$MF_TMP/test.m" -o "$MF_TMP/test"
"$MF_TMP/test"
