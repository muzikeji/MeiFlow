#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-animated-hit.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
python3 - "$MF_ROOT" "$MF_TMP/test.m" <<'PY'
from pathlib import Path
import sys
r=Path(sys.argv[1]);s=(r/'SmallWindow/Presentation/MFSmallWindowShellPresenter.m').read_text();a=s.index('- (CGRect)inputRect:(CGRect)rect inView:(UIView *)view {');b=s.index('\n- (CGRect)inputRectForView:',a);body=s[a:b]
m=(r/'SmallWindow/Geometry/MFSmallWindowDisplayCoordinateMapper.m').read_text();ma=m.index('CGRect MFSmallWindowPhysicalRectForView(');mb=m.index('CGPoint MFSmallWindowPhysicalPointForView(',ma);mapper=m[ma:mb]
head=r'''#import <Foundation/Foundation.h>
#ifndef MFVerboseLog
#define MFVerboseLog(...) NSLog(__VA_ARGS__)
#endif
#import <QuartzCore/QuartzCore.h>
#include <assert.h>
#include <math.h>
@class UIView;
@interface Space:NSObject
@end
@implementation Space @end
@interface UIWindowScene:NSObject
@property(strong) Space *coordinateSpace;
@end
@implementation UIWindowScene @end
@interface UIScreen:NSObject
@property(strong) Space *coordinateSpace;
@end
@implementation UIScreen @end
@interface UIView:NSObject
@property(strong) CALayer *layer;
@property(strong) UIView *window;
@property(strong) UIScreen *screen;
@property CGAffineTransform toPhysical;
- (CGRect)convertRect:(CGRect)r toCoordinateSpace:(Space*)s;
@end
@implementation UIView
- (CGRect)convertRect:(CGRect)r toCoordinateSpace:(Space*)s{(void)s;return CGRectApplyAffineTransform(r,self.toPhysical);}
@end
typedef UIView UIWindow;
UIWindowScene *MFMainSpringBoardWindowScene(void){static id v;if(!v){v=[UIWindowScene new];[v setCoordinateSpace:[Space new]];}return v;}
@interface Presenter:NSObject
@property(strong) UIView *overlayWindow;
@end
'''
tail=r'''
@implementation Presenter
'''
main=r'''
@end
int main(void){@autoreleasepool{
 Presenter*p=[Presenter new];UIView*w=[UIView new];w.layer=[CALayer layer];w.layer.bounds=CGRectMake(0,0,393,852);p.overlayWindow=w;w.toPhysical=CGAffineTransformIdentity;w.screen=[UIScreen new];w.screen.coordinateSpace=[Space new];
 UIView*v=[UIView new];v.window=w;v.layer=[CALayer layer];v.layer.bounds=CGRectMake(0,0,220,450);v.layer.position=CGPointMake(200,400);[w.layer addSublayer:v.layer];
 CGRect bar=CGRectMake(60,420,100,30);
 CGRect rect=[p inputRect:bar inView:v];assert(fabs(rect.origin.x-150)<.01&&fabs(rect.origin.y-595)<.01&&fabs(rect.size.width-100)<.01&&fabs(rect.size.height-30)<.01);
 [v.layer setAffineTransform:CGAffineTransformMakeRotation(M_PI_2)];rect=[p inputRect:bar inView:v];assert(fabs(rect.origin.x+25)<.01&&fabs(rect.origin.y-350)<.01&&fabs(rect.size.width-30)<.01&&fabs(rect.size.height-100)<.01);
 // Independent screen basis: identical Scene/root dimensions, both physical landscape directions.
 for(int side=0;side<2;side++){
  w.toPhysical=side?CGAffineTransformMake(0,1,-1,0,852,0):CGAffineTransformMake(0,-1,1,0,0,393);
  CGRect expected=CGRectApplyAffineTransform(CGRectMake(-25,350,30,100),w.toPhysical);
  assert(CGRectEqualToRect([p inputRect:bar inView:v],expected));
 }
 v.window=[UIView new];assert(CGRectEqualToRect([p inputRect:bar inView:v],CGRectZero));
 puts("MFSmallWindowAnimatedHitGeometryTests passed: actual CALayer conversion and exact window ownership");
}}
'''
Path(sys.argv[2]).write_text(head+mapper+tail+body+main)
PY
cc -fobjc-arc -Wall -Wextra -Werror -framework Foundation -framework QuartzCore -framework CoreGraphics "$MF_TMP/test.m" -o "$MF_TMP/test"
"$MF_TMP/test"
