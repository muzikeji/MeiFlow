#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-barrage-policy.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
python3 - "$MF_ROOT" "$MF_TMP/test.m" <<'PY'
from pathlib import Path
import sys
r,out=map(Path,sys.argv[1:]);s=(r/'SmallWindow/Service/MFSmallWindowService+Lifecycle.inc').read_text();a=s.index('- (BOOL)allowsFullscreenBarrageForBundleIdentifier:');b=s.index('\n+ (instancetype)sharedService',a)
out.write_text(r'''#import <Foundation/Foundation.h>
#import "MFSmallWindowRouterStateStub.h"
#ifndef MFVerboseLog
#define MFVerboseLog(...) NSLog(__VA_ARGS__)
#endif
#include <assert.h>
enum {MFFrontmostApplicationResolutionStateApplication=2,MFMainDisplayOrientationResolutionStateLandscape=2};
static NSString *front;
static NSInteger orientation=2;
static BOOL switcher;
static NSInteger MFResolveFrontmostApplication(NSString **value,void *unused){(void)unused;*value=front;return front.length?2:1;}
static NSInteger MFResolveMainDisplayOrientation(void *unused){(void)unused;return orientation;}
static BOOL MFSystemAppSwitcherIsActive(BOOL *resolved,void *unused){(void)unused;*resolved=YES;return switcher;}
@interface Context:NSObject @property BOOL isTransitionInFlight; @end
@implementation Context @end
@interface MFSmallWindowSessionRecord:NSObject
@property BOOL workspaceFullRetained,isTransitionInFlight;
@end
@implementation MFSmallWindowSessionRecord @end
@interface Registry:NSObject @property MFSmallWindowSessionRecord *record; - (id)recordForBundleIdentifier:(NSString*)bundle; @end
@implementation Registry
- (id)recordForBundleIdentifier:(NSString*)bundle{(void)bundle;return self.record;}
@end
@interface MFSmallWindowService:NSObject
@property BOOL routerMode;
@property NSMutableDictionary *workersByBundle;
@property Registry *sessionRegistry;
@property Context *context;
@end
MF_ROUTER_STATE_STUB(MFSmallWindowService)
@implementation MFSmallWindowService
'''+s[a:b]+r'''
@end
int main(void){@autoreleasepool{
 MFSmallWindowService *root=[MFSmallWindowService new];root.routerMode=YES;root.workersByBundle=[NSMutableDictionary new];root.sessionRegistry=[Registry new];front=@"video";
 assert([root allowsFullscreenBarrageForBundleIdentifier:@"video"]);
 orientation=1;assert(![root allowsFullscreenBarrageForBundleIdentifier:@"video"]);orientation=0;assert(![root allowsFullscreenBarrageForBundleIdentifier:@"video"]);orientation=2;
 assert(![root allowsFullscreenBarrageForBundleIdentifier:@"other"]);
 switcher=YES;assert(![root allowsFullscreenBarrageForBundleIdentifier:@"video"]);switcher=NO;
 MFSmallWindowService *worker=[MFSmallWindowService new];worker.context=[Context new];root.workersByBundle[@"video"]=worker;
 // Opening, ordinary floating, Mini, Edge and missing records must all deny.
 assert(![root allowsFullscreenBarrageForBundleIdentifier:@"video"]);
 root.sessionRegistry.record=[MFSmallWindowSessionRecord new];assert(![root allowsFullscreenBarrageForBundleIdentifier:@"video"]);
 root.sessionRegistry.record.workspaceFullRetained=YES;assert([root allowsFullscreenBarrageForBundleIdentifier:@"video"]);
 root.sessionRegistry.record.isTransitionInFlight=YES;assert(![root allowsFullscreenBarrageForBundleIdentifier:@"video"]);root.sessionRegistry.record.isTransitionInFlight=NO;
 worker.context.isTransitionInFlight=YES;assert(![root allowsFullscreenBarrageForBundleIdentifier:@"video"]);
 front=nil;assert(![root allowsFullscreenBarrageForBundleIdentifier:@"video"]);
 puts("PASS Barrage fullscreen authority: current App + physical landscape + system owner, floating/transition/unknown denied");
}}
''')
PY
cc -I "$(dirname -- "$0")/fixtures" -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation "$MF_TMP/test.m" -o "$MF_TMP/test"
"$MF_TMP/test"
