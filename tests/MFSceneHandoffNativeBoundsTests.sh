#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-handoff-native-bounds.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
python3 - "$MF_ROOT" "$MF_TMP/test.m" <<'PY'
from pathlib import Path
import sys,re
r=Path(sys.argv[1]);s=(r/'SmallWindow/Scene/MFSceneOwnerHandoffController.m').read_text()
a=s.index('    BOOL eligible =',s.index('- (void)maybeCreateRetainedLayerTargetV153ForObservation:',s.index('@implementation')));b=s.index('    if (!eligible)',a);seed=s[a:b]
a=s.index('    CGFloat widthDelta = sourceBounds.size.width - freshBounds.size.width;');b=s.index('    NSString *activateTypes',a);bounds=s[a:b];result=re.search(r'BOOL (same\w+Bounds) =',bounds).group(1)
head='''#import <Foundation/Foundation.h>
#ifndef MFVerboseLog
#define MFVerboseLog(...) NSLog(__VA_ARGS__)
#endif
#import <CoreGraphics/CoreGraphics.h>
#include <assert.h>
#include <math.h>
#include <string.h>
@interface SourceAuthority:NSObject
@property(strong) NSDictionary *authorizedSourceRefreshObservation;
@end
@implementation SourceAuthority @end
static BOOL seedEligible(CGRect rootBounds, BOOL concrete, BOOL relevant, BOOL attached, NSString *transition) {
 SourceAuthority *self=[SourceAuthority new];NSDictionary *observation=@{};
 NSString *identifier=@"SBDeviceApplicationSceneViewController-scene";
 NSDictionary *newEvidence=@{@"relevantApplicationPresenter":@(relevant)};
 NSDictionary *viewEvidence=@{@"concreteRemoteLayerEvidence":@(concrete),@"rootWindowToken":attached?@"window":@""};
'''
mid=''' return eligible;
}
static BOOL sameBounds(CGRect sourceBounds, CGRect freshBounds) {
'''
main='''
}
int main(int argc,const char *argv[]){@autoreleasepool{
 BOOL seed=argc==1||strcmp(argv[1],"seed")==0;
 BOOL pair=argc==1||strcmp(argv[1],"pair")==0;
 CGRect portrait=CGRectMake(0,0,393,852),landscape=CGRectMake(0,0,852,393);
 if(seed){
  assert(seedEligible(landscape,YES,YES,YES,@"assign-presenter"));
  assert(seedEligible(portrait,YES,YES,YES,@"assign-presenter") && "portrait native Surface must be seeded before exact handoff");
  assert(!seedEligible(portrait,NO,YES,YES,@"assign-presenter"));
  assert(!seedEligible(portrait,YES,NO,YES,@"assign-presenter"));
  assert(!seedEligible(portrait,YES,YES,NO,@"assign-presenter"));
  assert(!seedEligible(portrait,YES,YES,YES,@"release-presenter"));
  assert(!seedEligible(CGRectMake(0,0,0,852),YES,YES,YES,@"assign-presenter"));
  assert(!seedEligible(CGRectMake(0,0,NAN,852),YES,YES,YES,@"assign-presenter"));
  assert(!seedEligible(CGRectMake(0,0,INFINITY,852),YES,YES,YES,@"assign-presenter"));
 }
 if(pair){
  assert(sameBounds(landscape,landscape));
  assert(sameBounds(portrait,portrait) && "equal portrait native source and target must pass handoff preparation");
  assert(!sameBounds(portrait,landscape));
  assert(!sameBounds(portrait,CGRectMake(0,0,394,852)));
  assert(!sameBounds(CGRectZero,CGRectZero));
  assert(!sameBounds(CGRectMake(0,0,-393,-852),CGRectMake(0,0,-393,-852)));
  assert(!sameBounds(CGRectMake(0,0,393,INFINITY),CGRectMake(0,0,393,INFINITY)));
 }
 puts("MFSceneHandoffNativeBoundsTests passed: production source admission and fresh-target gates, both native aspects, invalid geometry and missing native evidence rejected");
}}
'''
Path(sys.argv[2]).write_text(head+seed+mid+bounds+'return '+result+';'+main)
PY
cc -fobjc-arc -Wall -Wextra -Werror -framework Foundation -framework CoreGraphics "$MF_TMP/test.m" -o "$MF_TMP/test"
"$MF_TMP/test" "$@"
