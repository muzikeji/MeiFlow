#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-native-open.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
cat > "$MF_TMP/test.m" <<'EOF'
#import <Foundation/Foundation.h>
#import "Runtime/MFNativeApplicationRouter.h"
#include <assert.h>
@interface App:NSObject @property NSString *bundleIdentifier; @end
@implementation App @end
@interface MFTestHandle:NSObject @property id scene; @end
@implementation MFTestHandle @end
@interface Entity:NSObject @property App *application; @property MFTestHandle *sceneHandle; @property NSSet *actions; @end
@implementation Entity @end
@interface Context:NSObject
@property Entity *activatingEntity;
@property BOOL background,animationDisabled;
@property NSUInteger results;
@property NSArray *extraEntities;
- (NSArray *)applicationSceneEntities;
- (BOOL)isBackground;
- (void)sendActivationResultError:(NSError *)error;
@end
@implementation Context
- (NSArray *)applicationSceneEntities {return self.extraEntities ?: (self.activatingEntity?@[self.activatingEntity]:@[]);}
- (BOOL)isBackground {return self.background;}
- (void)sendActivationResultError:(NSError *)error {assert(error);self.results++;}
@end
@interface Request:NSObject @property Context *applicationContext; @end
@implementation Request @end
@interface Origin:NSObject @property NSString *bundleIdentifier; @property int pid; @end
@implementation Origin @end
@interface ActivationSettings:NSObject <NSCopying> @property NSMutableDictionary *values;
- (void)setFlag:(NSInteger)flag forActivationSetting:(unsigned int)key;
@end
@implementation ActivationSettings
- (instancetype)init {if((self=[super init]))_values=[NSMutableDictionary new];return self;}
- (id)copyWithZone:(NSZone *)zone {(void)zone;ActivationSettings *s=[ActivationSettings new];s.values=[self.values mutableCopy];return s;}
- (void)setFlag:(NSInteger)flag forActivationSetting:(unsigned int)key {self.values[@(key)]=@(flag);}
@end
@interface Host:NSObject <MFNativeApplicationHosting>
@property NSMutableDictionary *states;
@property NSMutableArray *completions,*closed;
@property NSUInteger opens;
@property BOOL accepts;
@end
@implementation Host
- (BOOL)acceptsNativeApplicationSource:(NSString *)source target:(NSString *)target {return self.accepts && source.length && target.length;}
- (NSDictionary *)nativeRoutingStateForBundleIdentifier:(NSString *)bundle {return self.states[bundle];}
- (NSArray *)nativeRoutingSourceCandidates {return self.states.allValues;}
- (BOOL)openExternalApplicationBundleIdentifier:(NSString *)bundle outcomeHandler:(void (^)(NSDictionary *))handler {
 (void)bundle;self.opens++;[self.completions addObject:[handler copy]];return YES;
}
- (void)cancelExternalApplicationRequestIdentifier:(NSString *)identifier {(void)identifier;}
- (void)closeNativeRoutingState:(NSDictionary *)state {[self.closed addObject:state];}
@end
static Request *request(NSString *bundle) {
 Request *r=[Request new];r.applicationContext=[Context new];Entity *e=[Entity new];e.application=[App new];e.application.bundleIdentifier=bundle;e.sceneHandle=[MFTestHandle new];e.sceneHandle.scene=[NSObject new];e.actions=[NSSet setWithObject:[NSObject new]];r.applicationContext.activatingEntity=e;return r;
}
static NSDictionary *state(Request *r,NSString *role) {
 id entities=[r.applicationContext applicationSceneEntities];
 Entity *e=[entities isKindOfClass:NSSet.class]?[entities anyObject]:[entities firstObject];
 return @{@"bundle":e.application.bundleIdentifier,@"role":role,@"context":@"context-B",@"scene":e.sceneHandle.scene,@"handle":e.sceneHandle,
   @"sceneToken":[NSString stringWithFormat:@"%p",e.sceneHandle.scene],@"handleToken":[NSString stringWithFormat:@"%p",e.sceneHandle],@"processToken":@"pid-1",@"pid":@1001};
}
static void flush(void) {for(int n=0;n<4;n++)[NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.005]];}
static NSDictionary *meta(NSString *source,NSString *target) {return @{@"source":source,@"target":target,@"scheme":@"test",@"actionCount":@1};}
static void complete(Host *h,NSUInteger index,BOOL success) {
 void (^block)(NSDictionary *)=h.completions[index];block(@{@"requestIdentifier":@"window-1",@"terminal":@YES,@"success":@(success),@"windowCommitted":@(success)});flush();
}
int main(void){@autoreleasepool{
 Host *h=[Host new];h.accepts=YES;h.states=[NSMutableDictionary new];h.completions=[NSMutableArray new];h.closed=[NSMutableArray new];
 MFNativeApplicationRouter *router=[[MFNativeApplicationRouter alloc]initWithHost:h];
 Request *r=request(@"app.b");
 // Real 325 trace: the execution list is populated while activatingEntity is nil.
 r.applicationContext.extraEntities=@[r.applicationContext.activatingEntity];
 r.applicationContext.activatingEntity=nil;
 __block NSUInteger calls=0;
 BOOL (^execute)(id)=^BOOL(id value){assert(value==r);assert(r.applicationContext.background&&r.applicationContext.animationDisabled);calls++;return YES;};
 assert([router interceptTransitionRequest:r metadata:meta(@"app.a",@"app.b") execute:execute]);
 assert([router interceptTransitionRequest:r metadata:meta(@"app.a",@"app.b") execute:execute]);flush();
 assert(h.opens==1&&calls==0);
 h.states[@"app.b"]=state(r,@"lightweight");complete(h,0,YES);assert(calls==1&&r.applicationContext.results==0);
 complete(h,0,YES);assert(calls==1);
 assert(![router interceptTransitionRequest:request(@"app.a") metadata:meta(@"app.a",@"app.a") execute:^BOOL(id v){(void)v;abort();}]);
 Request *background=request(@"app.c");background.applicationContext.background=YES;
 assert(![router interceptTransitionRequest:background metadata:meta(@"app.a",@"app.c") execute:execute]);
 Request *fail=request(@"app.c");assert([router interceptTransitionRequest:fail metadata:meta(@"app.a",@"app.c") execute:^BOOL(id v){(void)v;abort();}]);flush();complete(h,1,NO);assert(fail.applicationContext.results==1);complete(h,1,YES);assert(fail.applicationContext.results==1);
 Request *stale=request(@"app.d");assert([router interceptTransitionRequest:stale metadata:meta(@"app.a",@"app.d") execute:^BOOL(id v){(void)v;abort();}]);flush();h.states[@"app.d"]=state(request(@"app.d"),@"lightweight");complete(h,2,YES);assert(stale.applicationContext.results==1&&!stale.applicationContext.background);
 // Extension-to-host is a genuine cross-process jump even when its bundle prefix is the host app.
 Request *share=request(@"app.e");__block NSUInteger shares=0;
 assert([router interceptTransitionRequest:share metadata:meta(@"app.e.share",@"app.e") execute:^BOOL(id value){assert(value==share);shares++;return YES;}]);flush();h.states[@"app.e"]=state(share,@"lightweight");complete(h,3,YES);assert(shares==1);
 // Collection representation and optional hints must not change the actual executed target.
 Request *setTarget=request(@"set.target");
 Entity *setEntity=setTarget.applicationContext.activatingEntity;
 setTarget.applicationContext.extraEntities=(id)[NSSet setWithObject:setEntity];
 setTarget.applicationContext.activatingEntity=nil;
 assert(MFNativeApplicationTargetEntity(setTarget.applicationContext)==setEntity);
 Request *hint=request(@"hint.old");setTarget.applicationContext.activatingEntity=hint.applicationContext.activatingEntity;
 assert(MFNativeApplicationTargetEntity(setTarget.applicationContext)==setEntity);
 Request *empty=request(@"empty.target");empty.applicationContext.extraEntities=@[];
 assert(!MFNativeApplicationTargetEntity(empty.applicationContext));
 // The request's explicit bundle must still agree with the execution list.
 assert(![router interceptTransitionRequest:setTarget metadata:meta(@"app.a",@"different.target") execute:execute]);
 Request *multi=request(@"app.multi");multi.applicationContext.extraEntities=@[multi.applicationContext.activatingEntity,request(@"unrelated").applicationContext.activatingEntity];
 assert(![router interceptTransitionRequest:multi metadata:meta(@"app.a",@"app.multi") execute:execute]);
 // A native return to the original fullscreen source must not create a new A window.
 Host *rh=[Host new];rh.accepts=YES;rh.states=[NSMutableDictionary new];rh.completions=[NSMutableArray new];rh.closed=[NSMutableArray new];
 MFNativeApplicationRouter *rr=[[MFNativeApplicationRouter alloc]initWithHost:rh];
 Request *source=request(@"return.a"),*popup=request(@"return.b");rh.states[@"return.a"]=state(source,@"fullscreen");
 assert([rr interceptTransitionRequest:popup metadata:meta(@"return.a",@"return.b") execute:^BOOL(id v){assert(v==popup);return YES;}]);flush();
 rh.states[@"return.b"]=state(popup,@"lightweight");complete(rh,0,YES);
 Origin *miniOrigin=[Origin new];miniOrigin.bundleIdentifier=@"return.b";miniOrigin.pid=1001;
 ActivationSettings *miniSettings=[ActivationSettings new];
 NSMutableDictionary *miniState=[state(popup,@"mini")mutableCopy];miniState[@"userActionVisible"]=@YES;rh.states[@"return.b"]=miniState;
 assert([rr activationSettingsForUserAction:miniSettings origin:miniOrigin target:@"return.a"]!=miniSettings);
 assert([rr activationSettingsForUserAction:miniSettings origin:miniOrigin target:@"unrelated.app"]==miniSettings);
 rh.states[@"return.b"]=state(popup,@"lightweight");
 NSMutableDictionary *longTask=[[[rr valueForKey:@"relations"]objectForKey:@"return.b"]mutableCopy];
 longTask[@"createdAt"]=[NSDate dateWithTimeIntervalSinceNow:-3600];
 [[rr valueForKey:@"relations"]setObject:longTask forKey:@"return.b"];
 Request *back=request(@"return.a");back.applicationContext.activatingEntity.sceneHandle=source.applicationContext.activatingEntity.sceneHandle;
 __block NSUInteger returns=0;
 NSDictionary *nativeBackMetadata=@{@"source":@"return.b",@"target":@"return.a",@"scheme":@"",@"actionCount":@0};
 assert([rr interceptTransitionRequest:back metadata:nativeBackMetadata execute:^BOOL(id v){assert(v==back&&back.applicationContext.background&&back.applicationContext.animationDisabled);returns++;return YES;}]);
 assert(returns==1&&rh.opens==1&&rh.closed.count==0);
 [rr observeNativeResultForContext:back.applicationContext error:nil];assert(rh.closed.count==1);
 [rr observeNativeResultForContext:back.applicationContext error:nil];assert(rh.closed.count==1);
 // Existing lightweight source is restored through the same ordinary role exchange.
 Host *lh=[Host new];lh.accepts=YES;lh.states=[NSMutableDictionary new];lh.completions=[NSMutableArray new];lh.closed=[NSMutableArray new];
 MFNativeApplicationRouter *lr=[[MFNativeApplicationRouter alloc]initWithHost:lh];
 Request *la=request(@"light.a"),*lb=request(@"light.b");lh.states[@"light.a"]=state(la,@"lightweight");
 assert([lr interceptTransitionRequest:lb metadata:meta(@"light.a",@"light.b") execute:^BOOL(id v){assert(v==lb);return YES;}]);flush();
 lh.states[@"light.a"]=state(la,@"mini");lh.states[@"light.b"]=state(lb,@"lightweight");complete(lh,0,YES);
 Request *lback=request(@"light.a");lback.applicationContext.activatingEntity.sceneHandle=la.applicationContext.activatingEntity.sceneHandle;
 assert([lr interceptTransitionRequest:lback metadata:meta(@"light.b",@"light.a") execute:^BOOL(id v){assert(v==lback&&lback.applicationContext.background);return YES;}]);flush();
 assert(lh.opens==2);lh.states[@"light.a"]=state(la,@"lightweight");lh.states[@"light.b"]=state(lb,@"mini");complete(lh,1,YES);
 assert(lh.closed.count==0);[lr observeNativeResultForContext:lback.applicationContext error:nil];assert(lh.closed.count==1);
 // The share extension is not the Files host. Resolve the host from the explicit
 // return target and the exact presentations captured before opening the popup.
 Host *fh=[Host new];fh.accepts=YES;fh.states=[NSMutableDictionary new];fh.completions=[NSMutableArray new];fh.closed=[NSMutableArray new];
 MFNativeApplicationRouter *fr=[[MFNativeApplicationRouter alloc]initWithHost:fh];
 Request *files=request(@"files.app"),*wx=request(@"chat.app");fh.states[@"files.app"]=state(files,@"fullscreen");
 assert([fr interceptTransitionRequest:wx metadata:meta(@"chat.app.share",@"chat.app") execute:^BOOL(id v){assert(v==wx);return YES;}]);flush();
 fh.states[@"chat.app"]=state(wx,@"lightweight");complete(fh,0,YES);assert(fh.closed.count==0);
 Request *fileBack=request(@"files.app");fileBack.applicationContext.activatingEntity.sceneHandle=files.applicationContext.activatingEntity.sceneHandle;
 assert([fr interceptTransitionRequest:fileBack metadata:meta(@"chat.app",@"files.app") execute:^BOOL(id v){assert(v==fileBack&&fileBack.applicationContext.background&&fileBack.applicationContext.animationDisabled);return YES;}]);
 assert(fh.opens==1&&fh.closed.count==0);[fr observeNativeResultForContext:fileBack.applicationContext error:nil];assert(fh.closed.count==1);
 // The native user-action gate must recognize only an exact currently visible floating caller.
 Origin *origin=[Origin new];origin.bundleIdentifier=@"app.b";origin.pid=1001;
 ActivationSettings *settings=[ActivationSettings new];settings.values[@9]=@42;
 NSMutableDictionary *visible=[state(r,@"lightweight")mutableCopy];visible[@"pid"]=@1001;visible[@"userActionVisible"]=@YES;h.states[@"app.b"]=visible;
 ActivationSettings *scoped=[router activationSettingsForUserAction:settings origin:origin target:@"app.a"];
 assert(scoped!=settings&&[scoped.values[@0x30]isEqual:@1]&&[scoped.values[@9]isEqual:@42]);
 assert(settings.values[@0x30]==nil&&scoped.values[@0x2f]==nil);
 origin.pid=1002;assert([router activationSettingsForUserAction:settings origin:origin target:@"app.a"]==settings);
 origin.pid=1001;visible[@"userActionVisible"]=@NO;assert([router activationSettingsForUserAction:settings origin:origin target:@"app.a"]==settings);
 visible[@"userActionVisible"]=@YES;visible[@"role"]=@"edge";assert([router activationSettingsForUserAction:settings origin:origin target:@"app.a"]==settings);
 visible[@"role"]=@"fullscreen";assert([router activationSettingsForUserAction:settings origin:origin target:@"app.a"]==settings);
 visible[@"role"]=@"lightweight";h.accepts=NO;assert([router activationSettingsForUserAction:settings origin:origin target:@"app.a"]==settings);h.accepts=YES;
 assert([router activationSettingsForUserAction:settings origin:origin target:@"app.b"]==settings);
 // A More-panel function: SpringBoard opens the App itself, expected just before.
 Host *fnHost=[Host new];fnHost.accepts=NO;fnHost.states=[NSMutableDictionary new];fnHost.completions=[NSMutableArray new];fnHost.closed=[NSMutableArray new];
 MFNativeApplicationRouter *fnRouter=[[MFNativeApplicationRouter alloc]initWithHost:fnHost];
 NSDictionary *(^sbMeta)(NSString *,NSString *)=^NSDictionary *(NSString *src,NSString *target){return @{@"source":src,@"target":target,@"scheme":@"weixin",@"actionCount":@1};};
 assert(![fnRouter interceptTransitionRequest:request(@"func.a") metadata:sbMeta(@"",@"func.a") execute:^BOOL(id v){(void)v;abort();}]);
 assert(![fnRouter interceptTransitionRequest:request(@"func.a") metadata:sbMeta(@"com.apple.springboard",@"func.a") execute:^BOOL(id v){(void)v;abort();}]);
 [fnRouter expectFunctionOpenForTarget:@"func.a" lifetime:3.0];
 Request *scan=request(@"func.a");__block NSUInteger scans=0;
 assert([fnRouter interceptTransitionRequest:scan metadata:sbMeta(@"",@"func.a") execute:^BOOL(id v){assert(v==scan&&scan.applicationContext.background&&scan.applicationContext.animationDisabled);scans++;return YES;}]);
 flush();assert(fnHost.opens==1&&scans==0);
 fnHost.states[@"func.a"]=state(scan,@"lightweight");complete(fnHost,0,YES);
 assert(scans==1&&scan.applicationContext.results==0&&[[fnRouter valueForKey:@"relations"]count]==0);
 // One request consumes the expectation; the next goes to the system untouched.
 assert(![fnRouter interceptTransitionRequest:request(@"func.a") metadata:sbMeta(@"",@"func.a") execute:^BOOL(id v){(void)v;abort();}]);
 // An expectation for another App, or an expired one, changes nothing.
 [fnRouter expectFunctionOpenForTarget:@"func.b" lifetime:3.0];
 assert(![fnRouter interceptTransitionRequest:request(@"func.c") metadata:sbMeta(@"",@"func.c") execute:^BOOL(id v){(void)v;abort();}]);
 [fnRouter expectFunctionOpenForTarget:@"func.d" lifetime:0.01];
 [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
 assert(![fnRouter interceptTransitionRequest:request(@"func.d") metadata:sbMeta(@"com.apple.springboard",@"func.d") execute:^BOOL(id v){(void)v;abort();}]);
 // Delivery callback: YES once the App got the open in its window, NO on failure or lapse.
 __block NSInteger delivered=-1;
 [fnRouter expectFunctionOpenForTarget:@"func.g" lifetime:3.0 delivered:^(BOOL ok){assert(delivered==-1);delivered=ok;}];
 Request *pay=request(@"func.g");
 assert([fnRouter interceptTransitionRequest:pay metadata:sbMeta(@"",@"func.g") execute:^BOOL(id v){(void)v;return YES;}]);
 flush();assert(delivered==-1);
 fnHost.states[@"func.g"]=state(pay,@"lightweight");complete(fnHost,(NSUInteger)fnHost.completions.count-1,YES);
 assert(delivered==1);
 __block NSInteger failed=-1;
 [fnRouter expectFunctionOpenForTarget:@"func.h" lifetime:3.0 delivered:^(BOOL ok){assert(failed==-1);failed=ok;}];
 Request *broken=request(@"func.h");
 assert([fnRouter interceptTransitionRequest:broken metadata:sbMeta(@"",@"func.h") execute:^BOOL(id v){(void)v;abort();}]);
 flush();complete(fnHost,(NSUInteger)fnHost.completions.count-1,NO);
 assert(failed==0);
 __block NSInteger lapsed=-1;
 [fnRouter expectFunctionOpenForTarget:@"func.i" lifetime:0.02 delivered:^(BOOL ok){assert(lapsed==-1);lapsed=ok;}];
 [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.2]];
 assert(lapsed==0);
 // A newer function for the same App replaces the older expectation: the older
 // hears NO at once, the open that arrives belongs to the newer one.
 __block NSInteger older=-1,newer=-1;
 [fnRouter expectFunctionOpenForTarget:@"func.j" lifetime:3.0 delivered:^(BOOL ok){assert(older==-1);older=ok;}];
 [fnRouter expectFunctionOpenForTarget:@"func.j" lifetime:3.0 delivered:^(BOOL ok){assert(newer==-1);newer=ok;}];
 assert(older==0&&newer==-1);
 Request *second=request(@"func.j");
 assert([fnRouter interceptTransitionRequest:second metadata:sbMeta(@"",@"func.j") execute:^BOOL(id v){(void)v;return YES;}]);
 flush();fnHost.states[@"func.j"]=state(second,@"lightweight");complete(fnHost,(NSUInteger)fnHost.completions.count-1,YES);
 assert(older==0&&newer==1);
 [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
 assert(older==0&&newer==1);
 // A floating App's own request is not taken over by an expectation without host acceptance.
 [fnRouter expectFunctionOpenForTarget:@"func.e" lifetime:3.0];
 assert(![fnRouter interceptTransitionRequest:request(@"func.e") metadata:sbMeta(@"app.other",@"func.e") execute:^BOOL(id v){(void)v;abort();}]);
 puts("PASS native request waits for exact window, dispatches once, preserves request/actions, rejects stale scene, reports failure once, routes extensions; SpringBoard function opens use a one-shot expectation");
}}
EOF
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation -I "$MF_ROOT" \
 "$MF_ROOT/Runtime/MFNativeApplicationRouter.m" "$MF_TMP/test.m" -o "$MF_TMP/test"
"$MF_TMP/test"
