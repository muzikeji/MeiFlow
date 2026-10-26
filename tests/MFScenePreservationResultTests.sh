#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-preservation.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
python3 - "$MF_ROOT" "$MF_TMP/test.m" <<'PY'
from pathlib import Path
import sys
r,out=map(Path,sys.argv[1:]);s=(r/'SmallWindow/Service/MFSmallWindowBundleSession+Close.inc').read_text()
a=s.index('        MFScenePreservationResult *preservation =');b=s.index('        BOOL globalIdentityExact',a);part1=s[a:b]
a=s.index('        BOOL systemBackgroundCommitted =');b=s.index('        NSDictionary<NSString *, id> *ownerEvidence',a);part2=s[a:b]
head='''#import <Foundation/Foundation.h>
#import "MFScenePreservationResult.h"
#include <assert.h>
enum {MFHostedSceneSessionPhaseBackgrounded=7,MFFrontmostApplicationResolutionStateApplication=2};
static NSString *frontmost;
static NSUInteger MFResolveFrontmostApplication(NSString **bundle,void *details){(void)details;*bundle=frontmost;return frontmost.length?2:1;}
static NSString *MFSmallWindowObjectToken(id object){return object==nil?@"":[NSString stringWithFormat:@"%p",object];}
@interface Session:NSObject
@property(strong) MFScenePreservationResult *preservationResult;
@property NSUInteger phase;
@end
@implementation Session @end
static NSUInteger consume(Session *retainedSession,id expectedScene,id expectedHandle,id process,NSDictionary *lifecycle) {
 NSString *expectedProcessToken=MFSmallWindowObjectToken(process),*bundleIdentifier=@"target";
'''
tail='''
 (void)systemBackground;return systemBackgroundCommitted?1:(workspaceRetained?2:0);
}
int main(void){@autoreleasepool{
 id scene=[NSObject new],handle=[NSObject new],process=[NSObject new];Session *session=[Session new];session.phase=7;
 NSDictionary *background=@{@"foregroundReadable":@YES,@"foreground":@NO,@"backgroundedReadable":@YES,@"backgrounded":@YES,@"workspaceFullReleased":@YES};
 NSDictionary *foreground=@{@"foregroundReadable":@YES,@"foreground":@YES,@"backgroundedReadable":@YES,@"backgrounded":@NO,@"workspaceFullReleased":@NO};
 session.preservationResult=[MFScenePreservationResult resultWithDisposition:MFScenePreservationDispositionBackgrounded scene:scene handle:handle clientProcess:process];
 assert([session.preservationResult matchesScene:scene sceneHandle:handle clientProcess:process]);
 assert(consume(session,scene,handle,process,background)==1);
 assert(consume(session,scene,handle,[NSObject new],background)==0);
 assert(consume(session,scene,[NSObject new],process,background)==0);
 assert(consume(session,scene,handle,process,foreground)==0);
 session.preservationResult=nil;assert(consume(session,scene,handle,process,background)==0);
 session.preservationResult=[MFScenePreservationResult resultWithDisposition:MFScenePreservationDispositionFailed scene:scene handle:handle clientProcess:process];assert(consume(session,scene,handle,process,background)==0);
 session.preservationResult=[MFScenePreservationResult resultWithDisposition:MFScenePreservationDispositionWorkspaceRetained scene:scene handle:handle clientProcess:process];session.phase=6;
 frontmost=@"other";assert(consume(session,scene,handle,process,foreground)==0);
 frontmost=@"target";assert(consume(session,scene,handle,process,foreground)==2);
 assert(consume(session,scene,handle,process,background)==0);
 assert(![MFScenePreservationResult resultWithDisposition:MFScenePreservationDispositionBackgrounded scene:nil handle:handle clientProcess:process].backgroundCommitted);
 puts("PASS actual Close consumer: verified background, identity mismatch, missing/failed result, current Workspace owner");
}return 0;}
'''
out.write_text(head+part1+part2+tail)
PY
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation -I "$MF_ROOT/SmallWindow/Scene" \
 "$MF_TMP/test.m" "$MF_ROOT/SmallWindow/Scene/MFScenePreservationResult.m" -o "$MF_TMP/test"
"$MF_TMP/test"
