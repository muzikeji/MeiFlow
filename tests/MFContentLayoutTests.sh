#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-content-layout.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
mkdir -p "$MF_TMP/UIKit"
cat > "$MF_TMP/UIKit/UIKit.h" <<'HEADER'
#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
typedef NSInteger UIInterfaceOrientation;
@interface UIColor:NSObject
+ (instancetype)clearColor;
@end
enum {UIViewAutoresizingNone=0};
@interface UIView:NSObject
@property CGRect bounds;
@property CGPoint center;
@property CGAffineTransform transform;
@property BOOL clipsToBounds,userInteractionEnabled;
@property NSUInteger autoresizingMask;
@property UIColor *backgroundColor;
@property(weak) UIView *superview;
@property NSMutableArray *subviews;
- (instancetype)initWithFrame:(CGRect)frame;
- (instancetype)initWithCoder:(NSCoder *)coder;
- (void)addSubview:(UIView *)view;
- (CGPoint)toAncestor:(UIView *)ancestor point:(CGPoint)p;
@end
HEADER
cat > "$MF_TMP/test.m" <<'SOURCE'
#import <UIKit/UIKit.h>
#import "Runtime/MFContentLayout.h"
#import "SmallWindow/Presentation/MFSceneSurfaceContainerView.m"
#include <assert.h>
@implementation UIColor
+ (instancetype)clearColor{return [self new];}
@end
@implementation UIView
- (instancetype)init{return [self initWithFrame:CGRectZero];}
- (instancetype)initWithFrame:(CGRect)f{self=[super init];if(self){_bounds=CGRectMake(0,0,f.size.width,f.size.height);_center=CGPointMake(CGRectGetMidX(f),CGRectGetMidY(f));_transform=CGAffineTransformIdentity;_subviews=[NSMutableArray new];}return self;}
- (instancetype)initWithCoder:(NSCoder *)c{(void)c;return [self init];}
- (void)addSubview:(UIView *)v{v.superview=self;[self.subviews addObject:v];}
- (CGPoint)toAncestor:(UIView *)a point:(CGPoint)p {
 for(UIView*v=self;v&&v!=a;v=v.superview){p.x-=CGRectGetMidX(v.bounds);p.y-=CGRectGetMidY(v.bounds);p=CGPointApplyAffineTransform(p,v.transform);p.x+=v.center.x;p.y+=v.center.y;}return p;
}
@end
static NSDictionary *layout(NSArray *matrix,NSArray *w){return @{@"version":@1,@"sourcePID":@42,@"sourceWindow":@"same-window",@"windowBounds":w,@"sceneBounds":@[@0,@0,@393,@852],@"windowToScene":matrix};}
int main(void){@autoreleasepool{
 UIView *native=[[UIView alloc]initWithFrame:CGRectMake(0,0,393,852)];MFSceneSurfaceContainerView*c=[[MFSceneSurfaceContainerView alloc]initWithPresentationView:native];
 NSArray *matrices=@[@[@0,@1,@-1,@0,@393,@0],@[@0,@-1,@1,@0,@0,@852]];
 for(NSArray*m in matrices){NSDictionary*l=MFContentLayoutNormalize(layout(m,@[@0,@0,@852,@393]));assert(l&&[c applyContentLayout:l]);
  assert(CGRectEqualToRect(native.bounds,CGRectMake(0,0,393,852))&&CGAffineTransformIsIdentity(native.transform));
  assert(CGSizeEqualToSize(c.bounds.size,CGSizeMake(852,393)));
  MFContentLayoutGeometry g=MFContentLayoutParse(l);CGAffineTransform inverse=CGAffineTransformInvert(g.windowToScene);
  CGPoint points[]={CGPointZero,CGPointMake(393,0),CGPointMake(0,852),CGPointMake(393,852),CGPointMake(196.5,426)};
  for(int i=0;i<5;i++){CGPoint actual=[native toAncestor:c point:points[i]],wanted=CGPointApplyAffineTransform(points[i],inverse);assert(hypot(actual.x-wanted.x,actual.y-wanted.y)<.001);CGPoint back=CGPointApplyAffineTransform(actual,g.windowToScene);assert(hypot(back.x-points[i].x,back.y-points[i].y)<.001);}
 }
 NSDictionary *portrait=MFContentLayoutNormalize(layout(@[@1,@0,@0,@1,@0,@0],@[@0,@0,@393,@852]));assert([c applyContentLayout:portrait]);
 assert(CGSizeEqualToSize(c.bounds.size,CGSizeMake(393,852)));CGPoint p=[native toAncestor:c point:CGPointMake(30,80)];assert(hypot(p.x-30,p.y-80)<.001);
 assert(MFContentLayoutNormalize(layout(@[@0,@0,@0,@0,@0,@0],@[@0,@0,@852,@393]))==nil);
 assert(MFContentLayoutNormalize(layout(@[@1,@0,@0,@1,@5,@0],@[@0,@0,@393,@852]))==nil);
 assert(MFContentLayoutNormalize(layout(@[@.5,@0,@0,@.5,@0,@0],@[@0,@0,@786,@1704]))==nil);
 native.bounds=CGRectMake(0,0,852,393);assert(![c applyContentLayout:portrait]);assert(CGSizeEqualToSize(c.bounds.size,CGSizeMake(393,852)));
 puts("PASS content layout: production container +/-90, native bounds preserved, display/input inverse, exit and invalid geometry rejection");
}}
SOURCE
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation -framework CoreGraphics \
 -I "$MF_TMP" -I "$MF_ROOT" "$MF_TMP/test.m" "$MF_ROOT/Runtime/MFLiveObjects.m" -o "$MF_TMP/test"
"$MF_TMP/test"
