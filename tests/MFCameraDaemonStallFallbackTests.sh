#!/bin/sh
# Camera scope under a SpringBoard main-thread stall. mediaserverd asks
# SpringBoard's main run loop for the scope on every background-camera check
# with a 0.1 s + 0.1 s budget. When that reply is missing (a stall, not a
# revocation), the last live reply must still grant as long as the scope hint
# SpringBoard publishes carries the same generation and the publishing process
# still exists; a changed hint, an unreadable hint or a dead publisher fall back
# to the original system answer as before.
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-camera-stall.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
cat > "$MF_TMP/substrate.h" <<'EOF'
#import <objc/runtime.h>
void MSHookMessageEx(Class cls,SEL selector,IMP replacement,IMP *original);
EOF
python3 - "$MF_ROOT" "$MF_TMP/test.m" <<'PY'
from pathlib import Path
import sys
r,out=map(Path,sys.argv[1:]);s=(r/'Runtime/MFCameraAccessState.m').read_text();body=s[s.index('BOOL MFCameraAccessStateAllows'):s.index('@implementation MFCameraAccessState')]
out.write_text(r'''#import <Foundation/Foundation.h>
#import "Runtime/MFCameraAccessState.h"
#include <assert.h>
#include <math.h>
static NSDictionary *liveReply;static BOOL hintReadable=YES,publisherExists=YES,originalValue;static uint64_t hintValue;static NSUInteger originalCalls,hooks,stateReads;
@implementation MFCameraAccessState
+ (void)registerSpringBoardProvider{}
+ (NSDictionary*)readState{stateReads++;return liveReply;}
+ (BOOL)scopeMayGrant{return !hintReadable||hintValue!=0;}
+ (BOOL)scopeHintState:(uint64_t*)state{if(state)*state=hintValue;return hintReadable;}
+ (BOOL)ownerIsAlive:(NSDictionary*)s{return s!=nil;}
+ (BOOL)ownerProcessExists:(NSDictionary*)s{(void)s;return publisherExists;}
+ (void)publishEntries:(NSArray*)e enabled:(BOOL)b{(void)e;(void)b;}
@end
'''+body+r'''
#import "Runtime/MFCameraDaemon.m"
BOOL MFMeiFlowCurrentOperatingSystemIsSupported(void){return NO;}
void MSHookMessageEx(Class cls,SEL selector,IMP replacement,IMP *original){*original=method_setImplementation(class_getInstanceMethod(cls,selector),replacement);hooks++;}
@interface FigCaptureClientSessionMonitorClient:NSObject
@property NSString *applicationID,*extensionRootHostApplicationID,*applicationIDToInheritAppStateFrom;
@property NSArray *avconferenceClientApplicationIDs;
- (BOOL)hasBackgroundCameraAccess;
@end
@implementation FigCaptureClientSessionMonitorClient
- (BOOL)hasBackgroundCameraAccess{originalCalls++;return originalValue;}
@end
@interface FigCaptureClientApplicationStateMonitorClient:NSObject
@property NSString *applicationID;
- (BOOL)hasBackgroundCameraAccess;
@end
@implementation FigCaptureClientApplicationStateMonitorClient
- (BOOL)hasBackgroundCameraAccess{originalCalls++;return originalValue;}
@end
static NSDictionary *Scope(uint64_t generation,NSString *bundle){
 return @{@"version":@1,@"enabled":@YES,@"ownerPID":@42,@"generation":@(generation),@"entries":@[@{@"bundle":bundle,@"role":@"lightweight"}]};
}
int main(void){@autoreleasepool{
 MFCameraInstall();assert(hooks==2);
 FigCaptureClientSessionMonitorClient *c=[FigCaptureClientSessionMonitorClient new];c.applicationID=@"owned";
 // 1. A live reply grants as before.
 hintValue=7;liveReply=Scope(7,@"owned");
 assert([c hasBackgroundCameraAccess]&&originalCalls==0&&stateReads==1);
 // 2. SpringBoard's main thread stalls: no reply, hint unchanged, publisher alive -> the last live grant holds.
 liveReply=nil;
 assert([c hasBackgroundCameraAccess]&&"a missing reply with an unchanged hint keeps the last live grant");
 assert(originalCalls==0&&"the original system answer was not consulted for a stall");
 // 3. The hint moved on (SpringBoard published a new scope) and the reply is missing -> the cache is stale.
 hintValue=8;
 assert(![c hasBackgroundCameraAccess]&&originalCalls==1&&"a changed hint invalidates the cached grant");
 // 4. Same generation but the publishing process is gone -> no grant.
 hintValue=7;publisherExists=NO;
 assert(![c hasBackgroundCameraAccess]&&originalCalls==2&&"a dead publisher invalidates the cached grant");
 publisherExists=YES;
 // 5. The hint cannot be read -> the cache cannot be validated -> no grant.
 hintReadable=NO;
 assert(![c hasBackgroundCameraAccess]&&originalCalls==3&&"an unreadable hint never validates a cached grant");
 hintReadable=YES;
 // 6. A fresh live reply refreshes the cache; a later stall uses the new generation.
 hintValue=9;liveReply=Scope(9,@"owned");assert([c hasBackgroundCameraAccess]);
 liveReply=nil;assert([c hasBackgroundCameraAccess]&&originalCalls==3&&"the cache follows the latest live reply");
 // 7. A live reply that does not grant is authoritative even though the cache granted.
 hintValue=11;liveReply=Scope(11,@"someone-else");
 assert(![c hasBackgroundCameraAccess]&&originalCalls==4&&"a live non-grant is never overridden by the cache");
 liveReply=nil;
 assert(![c hasBackgroundCameraAccess]&&originalCalls==5&&"the cache now holds the non-granting reply");
 // 8. An unrelated App never benefits from the cached grant.
 hintValue=12;liveReply=Scope(12,@"owned");assert([c hasBackgroundCameraAccess]);
 liveReply=nil;c.applicationID=@"other";
 assert(![c hasBackgroundCameraAccess]&&originalCalls==6&&"the cached grant is still exact-bundle");
 // 9. The empty-scope shortcut still skips the request entirely.
 c.applicationID=@"owned";hintValue=0;NSUInteger reads=stateReads;
 assert(![c hasBackgroundCameraAccess]&&stateReads==reads&&originalCalls==7);
 puts("PASS camera stall fallback: last live grant survives a missing reply only with the same hint generation and a live publisher; changed hint, unreadable hint, dead publisher, live non-grant and other bundles fall back to the original");
}}
''')
PY
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation -I "$MF_ROOT" -I "$MF_TMP" "$MF_TMP/test.m" "$MF_ROOT/Runtime/Diagnostics/MFDiagnosticIdentityReporter.m" "$MF_ROOT/Runtime/MFPrivateABI.m" -o "$MF_TMP/test"
"$MF_TMP/test"
