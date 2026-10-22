#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-camera-hooks.XXXXXX)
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
static NSDictionary *testState;static BOOL ownerAlive=YES,originalValue,mayGrant=YES;static NSUInteger originalCalls,hooks,stateReads;
@implementation MFCameraAccessState
+ (void)registerSpringBoardProvider{}
+ (NSDictionary*)readState{stateReads++;return testState;}
+ (BOOL)scopeMayGrant{return mayGrant;}
+ (BOOL)scopeHintState:(uint64_t*)state{if(state)*state=mayGrant?1:0;return YES;}
+ (BOOL)ownerIsAlive:(NSDictionary*)s{(void)s;return ownerAlive;}
+ (BOOL)ownerProcessExists:(NSDictionary*)s{(void)s;return ownerAlive;}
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
int main(void){@autoreleasepool{
 MFCameraInstall();assert(hooks==2);
 FigCaptureClientSessionMonitorClient *c=[FigCaptureClientSessionMonitorClient new];c.applicationID=@"owned";
 testState=@{@"version":@1,@"enabled":@YES,@"generation":@1,@"entries":@[@{@"bundle":@"owned",@"role":@"lightweight"}]};
 assert([c hasBackgroundCameraAccess]&&originalCalls==0);
 c.applicationID=@"other";assert(![c hasBackgroundCameraAccess]&&originalCalls==1);
 originalValue=YES;assert([c hasBackgroundCameraAccess]&&originalCalls==2);originalValue=NO;
 c.extensionRootHostApplicationID=@"owned";assert([c hasBackgroundCameraAccess]);c.extensionRootHostApplicationID=nil;
 c.applicationIDToInheritAppStateFrom=@"owned";assert([c hasBackgroundCameraAccess]);c.applicationIDToInheritAppStateFrom=nil;
 c.avconferenceClientApplicationIDs=@[@"owned"];assert([c hasBackgroundCameraAccess]);ownerAlive=NO;assert(![c hasBackgroundCameraAccess]);ownerAlive=YES;
 FigCaptureClientApplicationStateMonitorClient *a=[FigCaptureClientApplicationStateMonitorClient new];a.applicationID=@"owned";assert([a hasBackgroundCameraAccess]);
 testState=@{@"version":@1,@"enabled":@NO,@"entries":@[]};assert(![a hasBackgroundCameraAccess]);
 testState=@{@"version":@1,@"enabled":@YES,@"entries":@[@{@"bundle":@"owned",@"role":@"lightweight"}]};
 NSUInteger reads=stateReads,calls=originalCalls;mayGrant=NO;
 assert(![a hasBackgroundCameraAccess]&&stateReads==reads&&originalCalls==calls+1&&"an empty published scope answers without the live request, through the original");
 mayGrant=YES;assert([a hasBackgroundCameraAccess]&&stateReads==reads+1&&"a scope that may grant still asks SpringBoard live");
 puts("PASS media hooks: native boolean ABI, own App/host aliases only, original result preserved for unrelated/revoked/dead scopes, empty-scope shortcut skips the request");
}}
''')
PY
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation -I "$MF_ROOT" -I "$MF_TMP" "$MF_TMP/test.m" "$MF_ROOT/Runtime/Diagnostics/MFDiagnosticIdentityReporter.m" "$MF_ROOT/Runtime/MFPrivateABI.m" -o "$MF_TMP/test"
"$MF_TMP/test"
