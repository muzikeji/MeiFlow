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
pa=s.index('static NSString *MFShellLandscapeGeometryComponent(');pb=s.index('static CGRect MFShellIndicatorFrame',pa);profile=s[pa:pb]
ra=s.index('- (void)reloadGlobalLightweightGeometry {');rb=s.index('\n- (BOOL)attachHostView:',ra);reload=s[ra:rb]
hs=s.index('- (void)handleSystemMiniGesture:');cs=s.index('if (gesture.state == UIGestureRecognizerStateCancelled ||',hs);cs=s.index('CGPoint anchor =',cs);ce=s.index('        return;',cs)
cancel='- (void)cancelMiniForTest { CGPoint translation=CGPointZero; NSString *identity=@"test"; NSUInteger generation=1;\n'+s[cs:ce]+'}\n'
m=(r/'SmallWindow/Geometry/MFSmallWindowDisplayCoordinateMapper.m').read_text();m=m[m.index('CGPoint MFSmallWindowPhysicalPointForView('):]
head=r'''#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import "MFSmallWindowPresentationGeometry.h"
#include <assert.h>
#include <math.h>
static double MFClamp(double x,double a,double b){return fmin(fmax(x,a),b);}
static const double MFSmallWindowCompactScale=.34;
static double MFShellAnimationDuration(double d){return d;}
static NSString *NSStringFromCGPoint(CGPoint p){return [NSString stringWithFormat:@"%g,%g",p.x,p.y];}
static const double MFSmallWindowMinimumScale=.7,MFSmallWindowMaximumScale=1.35;
static NSMutableDictionary *preferences;
static CGFloat MFSmallWindowGlobalGeometryPreferenceCGFloat(NSString *key,NSString *legacy,CGFloat fallback){(void)legacy;NSNumber*n=preferences[key];return n?n.doubleValue:fallback;}
@interface Space:NSObject
@property CGRect bounds;
@end
@implementation Space @end
@interface Screen:NSObject
@property(strong) Space *coordinateSpace;
@end
@implementation Screen @end
@interface Layout:NSObject
@property CGRect layoutFrame;
@end
@implementation Layout @end
@class Controller;
@interface UIView:NSObject
@property(strong) UIView *window;
@property(strong) Screen *screen;
@property(strong) Layout *safeAreaLayoutGuide;
@property(strong) Controller *rootViewController;
@property CGRect bounds;
@property CGPoint center;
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
@interface Controller:NSObject
@property(strong) UIView *view;
@end
@implementation Controller @end
'''
klass=r'''
@interface Presenter:NSObject
@property(strong) UIView *overlayWindow;
@property(strong) UIView *shellView;
@property MFSmallWindowPresentationGeometry presentationGeometry;
@property CGPoint compactCenter,compactDragStartCenter;
@property BOOL compactOnLeft;
@property(copy) NSString *lastInteraction;
@property(copy) NSString *geometryBundleIdentifier;
@property BOOL portraitLandscapeCardActive,landscapeWorkspaceActive;
@property CGFloat currentScale;
@property CGPoint normalCenter;
@property CGSize targetContentSize;
@end
@implementation Presenter
- (void)emitInteractionEvent:(NSString*)event details:(NSDictionary*)details{(void)event;(void)details;}
- (CGPoint)clampedCenter:(CGPoint)c scale:(CGFloat)scale{(void)scale;return c;}
'''
main=r'''
@end
static void near(double a,double b){assert(fabs(a-b)<.001);}
int main(void){@autoreleasepool{
 for(int direction=0;direction<3;direction++){
  Presenter*p=[Presenter new];UIView*w=[UIView new];w.window=w;w.screen=[Screen new];w.screen.coordinateSpace=[Space new];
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
   // A finger can interrupt restoration while only part of the Mini is visible.
   // Cancelling that finger must return to a legal edge anchor, not freeze the
   // intermediate, partly offscreen animation position.
   p.compactOnLeft=left;p.compactDragStartCenter=CGPointMake(left?-10:display.size.width+10,220);
   [p cancelMiniForTest];CGPoint cancelled=MFSmallWindowPhysicalPointForView(root,p.shellView.center);
   near(cancelled.x,left?48:display.size.width-48);near(cancelled.y,220);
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
Path(sys.argv[2]).write_text(head+profile+m+klass+reload+s[a:b]+cancel+main)
PY
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation -framework CoreGraphics \
 -I "$MF_ROOT/SmallWindow/Geometry" "$MF_TMP/test.m" -o "$MF_TMP/test"
"$MF_TMP/test"
