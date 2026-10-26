#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-external-diag.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
MF_HEADER="$MF_ROOT/Runtime/MFExternalApplicationRouter.h"
MF_IMPL="$MF_ROOT/Runtime/MFExternalApplicationRouter.m"
MF_TWEAK="$MF_ROOT/Tweak.xm"
grep -Fq '+ (void)installHooksIfNeeded;' "$MF_HEADER"
if grep -Fq '+ (void)start;' "$MF_HEADER"; then
    echo 'diagnostics API must expose installHooksIfNeeded instead of ambiguous start' >&2
    exit 1
fi
grep -Fq '+ (void)installHooksIfNeeded' "$MF_IMPL"
if grep -Fq '+ (void)start' "$MF_IMPL"; then
    echo 'diagnostics implementation must not retain ambiguous start selector' >&2
    exit 1
fi
python3 - "$MF_TWEAK" <<'PY'
from pathlib import Path
import sys
text = Path(sys.argv[1]).read_text()
assert text.count('[MFExternalApplicationRouter installHooksIfNeeded]') == 2
router = text.index('[MFExternalApplicationRouter setNativeRouter:')
first = text.index('[MFExternalApplicationRouter installHooksIfNeeded]')
second = text.index('[MFExternalApplicationRouter installHooksIfNeeded]', first + 1)
assert first < router < second
PY
cat > "$MF_TMP/substrate.h" <<'EOF'
#import <objc/runtime.h>
void MSHookMessageEx(Class cls,SEL selector,IMP replacement,IMP *original);
EOF
cat > "$MF_TMP/test.m" <<'EOF'
#import <Foundation/Foundation.h>
#include <assert.h>
static NSMutableArray *logs;static NSUInteger calls;static BOOL throwOriginal;
static id expected[6];
static void TestLog(NSString *format,...){va_list args;va_start(args,format);[logs addObject:[[NSString alloc]initWithFormat:format arguments:args]];va_end(args);}
#define NSLog TestLog
// The per-open JSON is verbose-only since 433: observe it as with verbose
// diagnostics on.
#define MFVerboseLog TestLog
#import "Runtime/MFExternalApplicationRouter.m"
#undef NSLog
void MSHookMessageEx(Class cls,SEL selector,IMP replacement,IMP *original){(void)cls;(void)selector;(void)replacement;(void)original;}
@interface Application:NSObject @property NSString *bundleIdentifier; @end
@implementation Application @end
@interface Entity:NSObject @property Application *application; @end
@implementation Entity @end
@interface Transition:NSObject @property Entity *activatingEntity; @end
@implementation Transition @end
@interface SourceRouter:NSObject @property id scoped;
- (id)activationSettingsForUserAction:(id)settings origin:(id)origin target:(NSString *)target;
@end
@implementation SourceRouter
- (id)activationSettingsForUserAction:(id)settings origin:(id)origin target:(NSString *)target {(void)settings;(void)origin;assert([target isEqual:@"target"]);return self.scoped;}
@end


static void Original(id obj,SEL sel,id request,id options,id settings,id origin,id result){
 (void)sel;assert(obj==expected[0]&&request==expected[1]&&options==expected[2]&&settings==expected[3]&&origin==expected[4]&&result==expected[5]);calls++;
 assert(NSThread.currentThread.threadDictionary[MFExternalDiagnosticScope]);
 if(throwOriginal)[NSException raise:@"test-original" format:@"unchanged"];
}
// Audit R5: the three open routes reach the router through the Workspace open hub's subscriber; the test drives the subscriber the way the hub does.
static void TestOpen(void){
 SEL none=NULL; // a hook called without a selector logs route=test, as before
 [[MFExternalApplicationRouterSubscriber new] workspaceOpenRoute:@"generic" selector:none receiver:expected[0] request:expected[1] options:expected[2] activationSettings:expected[3] origin:expected[4] result:expected[5] next:^{Original(expected[0],NULL,expected[1],expected[2],expected[3],expected[4],expected[5]);}];
}
int main(void){@autoreleasepool{
 logs=[NSMutableArray new];MFExternalRouteValid[0]=YES;
 assert([MFExternalBundle(@"com.example.receiver")isEqual:@"com.example.receiver"]);
 assert([MFExternalBundle(@"https://example.com/secret")length]==0);
 Application *target=[Application new];target.bundleIdentifier=@"target";
 NSDictionary *options=@{@"__PayloadURL":[NSURL URLWithString:@"https://example.com/private-file?secret=private-token"],@"__PayloadOptions":@{@"UIApplicationLaunchOptionsSourceApplicationKey":@"source",@"secret":@"private-token"},@"__Actions":@[[NSObject new]]};
 expected[0]=[NSObject new];expected[1]=target;expected[2]=options;expected[3]=[NSObject new];expected[4]=[NSObject new];expected[5]=[NSObject new];
 NSDictionary *prior=@{@"previous":@YES};NSThread.currentThread.threadDictionary[MFExternalDiagnosticScope]=prior;
 TestOpen();assert(calls==1&&NSThread.currentThread.threadDictionary[MFExternalDiagnosticScope]==prior);
 Entity *entity=[Entity new];entity.application=target;
 Transition *context=[Transition new];context.activatingEntity=entity;
 NSThread.currentThread.threadDictionary[MFExternalDiagnosticScope]=@{@"token":@"parent",@"target":@"target"};
 MFExternalContextLog(context,@"animationDisabled",NO);
 assert([logs.lastObject containsString:@"\"contextBundle\":\"target\""] && "native entity.application must resolve the transition target");
 NSThread.currentThread.threadDictionary[MFExternalDiagnosticScope]=@{@"token":@"parent",@"rootToken":@"root",@"target":@"target"};
 NSDictionary *nested=MFExternalScope(@{@"token":@"child",@"target":@"target"});
 assert([nested[@"parentToken"]isEqual:@"parent"]&&[nested[@"rootToken"]isEqual:@"root"]);
 NSThread.currentThread.threadDictionary[MFExternalDiagnosticScope]=prior;
 throwOriginal=YES;BOOL raised=NO;@try{TestOpen();}@catch(NSException*e){raised=[e.name isEqual:@"test-original"];}assert(raised&&calls==2&&NSThread.currentThread.threadDictionary[MFExternalDiagnosticScope]==prior);
 throwOriginal=NO;SourceRouter *router=[SourceRouter new];router.scoped=[NSObject new];
 id originalSettings=expected[3];expected[3]=router.scoped;
 [MFExternalApplicationRouter setNativeRouter:(id)router];MFUserActionOriginal=Original;
 MFExternalUserAction(expected[0],NULL,target,options,originalSettings,expected[4],expected[5]);
 assert(calls==3&&NSThread.currentThread.threadDictionary[MFExternalDiagnosticScope]==prior);
 assert([[logs componentsJoinedByString:@"\n"]containsString:@"\"activationSettingsCopied\":true"]);
 [MFExternalApplicationRouter setNativeRouter:nil];
 NSString *text=[logs componentsJoinedByString:@"\n"];assert(![text containsString:@"private-"]&&![text containsString:@"example.com"]&&[text containsString:@"https"]);
 puts("PASS universal external request probe preserves every original object, callback, nesting and exception; payload/URL values omitted");
}}
EOF
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation -I "$MF_ROOT" -I "$MF_TMP" "$MF_TMP/test.m" "$MF_ROOT/Runtime/MFNativeApplicationRouter.m" "$MF_ROOT/Runtime/MFPrivateABI.m" "$MF_ROOT/Runtime/MFWorkspaceOpenHub.m" -o "$MF_TMP/test"
"$MF_TMP/test"
