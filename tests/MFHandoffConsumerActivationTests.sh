#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-consumer-activation.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
python3 - "$MF_ROOT" "$MF_TMP/test.m" <<'PY'
from pathlib import Path
import sys
r,out=map(Path,sys.argv[1:]);s=(r/'SmallWindow/Scene/MFSceneSurfaceHandoffSessionProvider.m').read_text()
a=s.index('    // Register the consumer first,');b=s.index('\n}\n\n@end',a)
out.write_text(r'''#import <Foundation/Foundation.h>
#include <assert.h>
static BOOL prepared,claimPending,newPreparation,sourceRejected;
static NSUInteger activations,refreshes,fastFailures;
@interface MFSceneOwnerHandoffController:NSObject
+ (instancetype)sharedController;
- (BOOL)refreshSourceForExactScene:(id)scene;
- (BOOL)activatePreparedHandoffForExactScene:(id)scene;
- (BOOL)sourceRejectedForExactScene:(id)scene;
@end
@implementation MFSceneOwnerHandoffController
+ (instancetype)sharedController { static id c;if(!c)c=[self new];return c; }
- (BOOL)refreshSourceForExactScene:(id)scene {assert(scene&&claimPending);refreshes++;if(newPreparation)dispatch_async(dispatch_get_main_queue(),^{prepared=YES;});return !sourceRejected;}
- (BOOL)activatePreparedHandoffForExactScene:(id)scene {assert(scene&&claimPending);if(sourceRejected)return NO;assert(prepared);activations++;return YES;}
- (BOOL)sourceRejectedForExactScene:(id)scene {assert(scene);return sourceRejected;}
@end
@interface MFSceneSurfaceHandoffRegistry:NSObject
+ (instancetype)sharedRegistry;
- (BOOL)failPendingClaimForScene:(id)scene reason:(NSString *)reason;
@end
@implementation MFSceneSurfaceHandoffRegistry
+ (instancetype)sharedRegistry { static id r;if(!r)r=[self new];return r; }
- (BOOL)failPendingClaimForScene:(id)scene reason:(NSString *)reason {assert(scene&&claimPending&&sourceRejected&&reason.length);fastFailures++;claimPending=NO;return YES;}
@end
@interface Provider:NSObject
@property BOOL preparing,activateBeforeWorkspaceRelease;
@property id expectedScene;
- (void)afterClaimRegistered;
@end
@implementation Provider
- (void)afterClaimRegistered {
'''+s[a:b]+r'''
}
@end
int main(int argc,const char**argv){@autoreleasepool{
 assert(argc==2);NSString *mode=@(argv[1]);newPreparation=[mode isEqual:@"new"];sourceRejected=[mode isEqual:@"rejected"];prepared=!newPreparation&&!sourceRejected;claimPending=YES;
 Provider*p=[Provider new];p.expectedScene=[NSObject new];p.preparing=YES;
 // Visual capture is intentionally absent for the reused ready source. The
 // pending exact Scene consumer, not optional animation geometry, owns opening.
 p.activateBeforeWorkspaceRelease=newPreparation||[mode isEqual:@"completed"];
 [p afterClaimRegistered];
 if([mode isEqual:@"completed"]) { p.preparing=NO;claimPending=NO; }
 dispatch_after(dispatch_time(DISPATCH_TIME_NOW,50000000),dispatch_get_main_queue(),^{
  assert(refreshes==1);
  if(sourceRejected){assert(activations==0&&fastFailures==1&&"a rejected exact source must end the claim without the 3 s timeout");}
  else{assert(fastFailures==0);assert(activations==([mode isEqual:@"completed"]?0:1)&&"an already-prepared Scene still needs activation after its consumer registers");}
  printf("PASS handoff consumer activation %s\n",argv[1]);exit(0);
 });
 [NSRunLoop.mainRunLoop run];
}}
''')
PY
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation "$MF_TMP/test.m" -o "$MF_TMP/test"
if [ "$#" -eq 0 ]; then set -- reused new completed rejected; fi
for MF_CASE in "$@"; do "$MF_TMP/test" "$MF_CASE"; done
