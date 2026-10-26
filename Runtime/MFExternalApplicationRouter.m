#import "MFExternalApplicationRouter.h"
#import "MFPrivateABI.h"
#import "MFWorkspaceOpenHub.h"
#import "MFContentLayout.h"
#import "MFVerboseLogging.h"
#import <objc/runtime.h>
#import <substrate.h>

static NSString * const MFExternalDiagnosticScope=@"com.xcode.meiflow.external-diagnostic-scope";
static void (*MFUserActionOriginal)(id,SEL,id,id,id,id,id);
static void (*MFURLCoreOriginal)(id,SEL,id,id,BOOL,id,id,id);
static void (*MFBackgroundOriginal)(id,SEL,BOOL);
static void (*MFAnimationOriginal)(id,SEL,BOOL);
static BOOL (*MFExecutionOriginal)(id,SEL,id);
static void (*MFNativeResultOriginal)(id,SEL,id);
static MFNativeApplicationRouter *MFNativeRouter;
static NSString *MFExternalBundle(id obj) {
    if([obj isKindOfClass:NSString.class]) {
        NSCharacterSet *invalid=[[NSCharacterSet characterSetWithCharactersInString:@"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789.-"] invertedSet];
        NSString *value=obj;
        if(value.length>0&&value.length<=255&&[value containsString:@"."]&&[value rangeOfCharacterFromSet:invalid].location==NSNotFound)return value;
        return @"";
    }
    id value=MFContentLayoutObject(obj,@"bundleIdentifier");
    return [value isKindOfClass:NSString.class]?value:@"";
}
static void MFExternalLog(NSString *event,NSDictionary *data) {
    NSData *json=[NSJSONSerialization dataWithJSONObject:data options:NSJSONWritingSortedKeys error:nil];
    if(json)MFVerboseLog(@"[MeiFlow] external-app-diagnostic event=%@ data=%@",event,[[NSString alloc]initWithData:json encoding:NSUTF8StringEncoding]);
}
static NSDictionary *MFExternalScope(NSDictionary *fields) {
    NSDictionary *parent=NSThread.currentThread.threadDictionary[MFExternalDiagnosticScope];
    NSMutableDictionary *scope=[fields mutableCopy];
    scope[@"parentToken"]=parent[@"token"] ?: @"";
    scope[@"rootToken"]=parent[@"rootToken"] ?: parent[@"token"] ?: fields[@"token"];
    return scope;
}
// The diagnostic scope around a Workspace open: `invoke` runs the native route (the
// hub's continuation for the three open routes, the captured original for the user-action one).
static void MFExternalOpenScoped(id self,SEL sel,id request,id options,id settings,id origin,id result,void (^invoke)(void),BOOL settingsScoped) {
    (void)self;(void)settings;(void)result;
    id raw=[options isKindOfClass:NSDictionary.class]?options:MFContentLayoutObject(options,@"dictionary");
    NSDictionary *dictionary=[raw isKindOfClass:NSDictionary.class]?raw:@{};
    id payload=dictionary[@"__PayloadOptions"];if(![payload isKindOfClass:NSDictionary.class])payload=@{};
    id source=payload[@"UIApplicationLaunchOptionsSourceApplicationKey"];
    NSString *sourceID=[source isKindOfClass:NSString.class]?source:MFExternalBundle(origin);
    NSString *target=MFExternalBundle(request);
    if(!target.length)target=MFExternalBundle(MFContentLayoutObject(request,@"application"));
    id actionValue=dictionary[@"__Actions"];
    NSArray *actions=[actionValue isKindOfClass:NSArray.class]?actionValue:([actionValue isKindOfClass:NSSet.class]?[actionValue allObjects]:([actionValue isKindOfClass:NSDictionary.class]?[actionValue allValues]:@[]));
    NSMutableArray *actionClasses=[NSMutableArray new];for(id action in actions)if(actionClasses.count<8)[actionClasses addObject:NSStringFromClass([action class])];
    id URL=dictionary[@"__PayloadURL"] ?: MFContentLayoutObject(options,@"url");
    if([URL isKindOfClass:NSString.class])URL=[NSURL URLWithString:URL];
    NSString *scheme=[URL isKindOfClass:NSURL.class]?[(NSURL*)URL scheme]:@"";
    NSDictionary *scope=MFExternalScope(@{@"route":sel?NSStringFromSelector(sel):@"test",@"token":NSUUID.UUID.UUIDString,@"target":target ?: @"",@"source":sourceID ?: @"",@"scheme":scheme ?: @"",
        @"requestClass":request?NSStringFromClass([request class]):@"",@"optionsClass":options?NSStringFromClass([options class]):@"",
        @"originClass":origin?NSStringFromClass([origin class]):@"",@"actions":actionClasses,@"actionCount":@(actions.count),
        @"mainThread":@(NSThread.isMainThread),@"resultPreserved":@YES,@"argumentsMutated":@(settingsScoped),@"activationSettingsCopied":@(settingsScoped)});
    MFExternalLog(@"request",scope);
    NSMutableDictionary *thread=NSThread.currentThread.threadDictionary;id previous=thread[MFExternalDiagnosticScope];thread[MFExternalDiagnosticScope]=scope;
    @try {invoke();}
    @finally {if(previous)thread[MFExternalDiagnosticScope]=previous;else[thread removeObjectForKey:MFExternalDiagnosticScope];}
}
// The three open routes come through the Workspace open hub (audit R5): the router
// is one subscriber, the SmallWindow route observer another; the user-action route
// stays the router's own hook.
static BOOL MFExternalRouteValid[3];
@interface MFExternalApplicationRouterSubscriber : NSObject <MFWorkspaceOpenSubscriber>
@end
@implementation MFExternalApplicationRouterSubscriber
- (void)workspaceOpenRoute:(NSString *)route selector:(SEL)selector receiver:(id)receiver request:(id)request options:(id)options activationSettings:(id)settings origin:(id)origin result:(id)result next:(MFWorkspaceOpenContinuation)next {
    NSUInteger index=[route isEqualToString:@"generic"]?0:([route isEqualToString:@"trusted"]?1:([route isEqualToString:@"untrusted"]?2:3));
    if(index>2||!MFExternalRouteValid[index]){next();return;}
    MFExternalOpenScoped(receiver,selector,request,options,settings,origin,result,next,NO);
}
@end
static void MFExternalUserAction(id self,SEL sel,id request,id options,id settings,id origin,id result) {
    id scoped=MFNativeRouter?[MFNativeRouter activationSettingsForUserAction:settings origin:origin target:MFExternalBundle(request)]:settings;
    MFExternalOpenScoped(self,sel,request,options,scoped,origin,result,^{MFUserActionOriginal(self,sel,request,options,scoped,origin,result);},scoped!=settings);
}
static void MFExternalURLCore(id self,SEL sel,id URL,id display,BOOL animated,id settings,id origin,id result) {
    id parsed=[URL isKindOfClass:NSString.class]?[NSURL URLWithString:URL]:URL;
    NSString *scheme=[parsed isKindOfClass:NSURL.class]?[parsed scheme]:@"";
    NSDictionary *parent=NSThread.currentThread.threadDictionary[MFExternalDiagnosticScope];
    NSDictionary *scope=MFExternalScope(@{@"token":NSUUID.UUID.UUIDString,@"target":parent[@"target"] ?: @"",@"source":MFExternalBundle(origin),@"scheme":scheme ?: @"",@"animated":@(animated),@"route":NSStringFromSelector(sel),@"argumentsMutated":@NO});
    MFExternalLog(@"url-core",scope);
    NSMutableDictionary *thread=NSThread.currentThread.threadDictionary;id previous=thread[MFExternalDiagnosticScope];thread[MFExternalDiagnosticScope]=scope;
    @try {MFURLCoreOriginal(self,sel,URL,display,animated,settings,origin,result);}
    @finally {if(previous)thread[MFExternalDiagnosticScope]=previous;else[thread removeObjectForKey:MFExternalDiagnosticScope];}
}
static void MFExternalContextLog(id object,NSString *field,BOOL value) {
    NSDictionary *scope=NSThread.currentThread.threadDictionary[MFExternalDiagnosticScope];if(!scope)return;
    id entity=MFContentLayoutObject(object,@"activatingEntity") ?: MFContentLayoutObject(object,@"entity");
    // 21B91 SBApplicationSceneEntity owns the application getter through its
    // sceneHandle. The transition Context itself has no application getter.
    id app=MFContentLayoutObject(entity,@"application");
    NSString *bundle=MFExternalBundle(app);
    MFExternalLog(@"transition-context",@{@"token":scope[@"token"],@"rootToken":scope[@"rootToken"] ?: scope[@"token"],@"target":scope[@"target"],@"context": [NSString stringWithFormat:@"%p",(__bridge void *)object],
        @"contextClass":NSStringFromClass([object class]),@"entityClass":entity?NSStringFromClass([entity class]):@"",
        @"contextBundle":bundle ?: @"",@"field":field,@"value":@(value),@"argumentsMutated":@NO});
}
static void MFExternalBackground(id self,SEL sel,BOOL value){MFExternalContextLog(self,@"background",value);MFBackgroundOriginal(self,sel,value);}
static void MFExternalAnimation(id self,SEL sel,BOOL value){MFExternalContextLog(self,@"animationDisabled",value);MFAnimationOriginal(self,sel,value);}
static BOOL MFExternalExecute(id self,SEL sel,id request) {
    NSDictionary *scope=NSThread.currentThread.threadDictionary[MFExternalDiagnosticScope];
    if(!scope) {
        id context=MFContentLayoutObject(request,@"applicationContext");
        id entity=MFNativeApplicationTargetEntity(context);
        id actions=MFContentLayoutObject(entity,@"actions");
        NSUInteger count=([actions isKindOfClass:NSArray.class]||[actions isKindOfClass:NSSet.class])?[actions count]:0;
        scope=@{@"source":MFExternalBundle(MFContentLayoutObject(request,@"originatingProcess")),
                @"target":MFExternalBundle(MFContentLayoutObject(entity,@"application")),@"actionCount":@(count),@"scheme":@""};
    }
    if([scope[@"source"]length]&&![scope[@"source"]isEqual:@"com.apple.springboard"]&&
       ([scope[@"scheme"]length]||[scope[@"actionCount"]unsignedIntegerValue])) {
        id context=MFContentLayoutObject(request,@"applicationContext");
        id entities=MFContentLayoutObject(context,@"applicationSceneEntities");
        NSUInteger count=([entities isKindOfClass:NSArray.class]||[entities isKindOfClass:NSSet.class])?[entities count]:0;
        MFExternalLog(@"native-execution",@{@"source":scope[@"source"],@"target":scope[@"target"] ?: @"",
            @"context":[NSString stringWithFormat:@"%p",context],@"entityCount":@(count),
            @"nativeTarget":MFExternalBundle(MFContentLayoutObject(MFNativeApplicationTargetEntity(context),@"application")),
            @"entityClass":MFNativeApplicationTargetEntity(context)?NSStringFromClass([MFNativeApplicationTargetEntity(context) class]):@"",
            @"activatingEntityPresent":@(MFContentLayoutObject(context,@"activatingEntity")!=nil)});
    }
    if([MFNativeRouter interceptTransitionRequest:request metadata:scope execute:^BOOL(id originalRequest){
        return MFExecutionOriginal(self,sel,originalRequest);
    }])return YES;
    return MFExecutionOriginal(self,sel,request);
}
static void MFExternalNativeResult(id self,SEL sel,id error) {
    MFNativeResultOriginal(self,sel,error);
    [MFNativeRouter observeNativeResultForContext:self error:error];
}
@implementation MFExternalApplicationRouter
+ (void)setNativeRouter:(MFNativeApplicationRouter *)router {
    MFNativeRouter=router;
    NSLog(@"[MeiFlow] external-app-diagnostic phase=native-router-bound bound=%d",
          router != nil);
}
+ (BOOL)expectFunctionOpenForTarget:(NSString *)target {
    if(!MFNativeRouter)return NO;
    [MFNativeRouter expectFunctionOpenForTarget:target lifetime:3.0];
    return YES;
}
+ (BOOL)expectFunctionOpenForTarget:(NSString *)target delivered:(void (^)(BOOL))delivered {
    if(!MFNativeRouter){if(delivered)delivered(NO);return NO;}
    [MFNativeRouter expectFunctionOpenForTarget:target lifetime:3.0 delivered:delivered];
    return YES;
}
+ (void)installHooksIfNeeded {
    static BOOL installed[9];
    NSLog(@"[MeiFlow] external-app-diagnostic phase=install-hooks routerBound=%d retryable=1",
          MFNativeRouter != nil);
    Class cls=NSClassFromString(@"SBMainWorkspace");
    NSArray *names=@[@"_handleOpenApplicationRequest:options:activationSettings:origin:withResult:",@"_handleTrustedOpenRequestForApplication:options:activationSettings:origin:withResult:",@"_handleUntrustedOpenRequestForApplication:options:activationSettings:origin:withResult:"];
    static MFExternalApplicationRouterSubscriber *subscriber;
    for(NSUInteger i=0;i<names.count;i++) {
        if(installed[i])continue;
        SEL selector=NSSelectorFromString(names[i]);Method m=class_getInstanceMethod(cls,selector);
        BOOL valid=m&&strcmp(method_getTypeEncoding(m),"v56@0:8@16@24@32@40@?48")==0;
        if(valid){MFExternalRouteValid[i]=YES;if(!subscriber)subscriber=[MFExternalApplicationRouterSubscriber new];[[MFWorkspaceOpenHub sharedHub] addSubscriber:subscriber];installed[i]=YES;}
        NSLog(@"[MeiFlow] external-app-diagnostic hook=%@ valid=%d types=%s",names[i],valid,m?method_getTypeEncoding(m):"");
    }
    cls=NSClassFromString(@"SpringBoard");SEL selector=NSSelectorFromString(@"_openURLCore:display:animating:activationSettings:origin:withResult:");Method m=class_getInstanceMethod(cls,selector);
    NSMethodSignature *sig=m?[NSMethodSignature signatureWithObjCTypes:method_getTypeEncoding(m)]:nil;
    BOOL valid=sig&&sig.numberOfArguments==8&&strcmp(sig.methodReturnType,"v")==0;
    if(valid)for(NSUInteger i=2;i<8;i++){char type=[sig getArgumentTypeAtIndex:i][0];if(i==4)valid=type=='B'||type=='c';else valid=type=='@';if(!valid)break;}
    if(!installed[3]) {
        if(valid){MFPrivateABIInstallHook(@"external-application-router", cls,selector,(IMP)MFExternalURLCore,(IMP*)&MFURLCoreOriginal);installed[3]=YES;}
        NSLog(@"[MeiFlow] external-app-diagnostic hook=url-core valid=%d types=%s",valid,m?method_getTypeEncoding(m):"");
    }
    cls=NSClassFromString(@"SBWorkspaceApplicationSceneTransitionContext");
    for(NSUInteger i=0;i<2;i++) {
        if(installed[4+i])continue;
        selector=NSSelectorFromString(i?@"setAnimationDisabled:":@"setBackground:");m=class_getInstanceMethod(cls,selector);
        sig=m?[NSMethodSignature signatureWithObjCTypes:method_getTypeEncoding(m)]:nil;
        valid=sig&&sig.numberOfArguments==3&&strcmp(sig.methodReturnType,"v")==0&&strchr("Bc",[sig getArgumentTypeAtIndex:2][0])!=NULL;
        if(valid){MFPrivateABIInstallHook(@"external-application-router", cls,selector,i?(IMP)MFExternalAnimation:(IMP)MFExternalBackground,i?(IMP*)&MFAnimationOriginal:(IMP*)&MFBackgroundOriginal);installed[4+i]=YES;}
        NSLog(@"[MeiFlow] external-app-diagnostic hook=%@ valid=%d",NSStringFromSelector(selector),valid);
    }
    if(!installed[6]) {
        cls=NSClassFromString(@"SBMainWorkspace");selector=NSSelectorFromString(@"_executeApplicationTransitionRequest:");
        m=class_getInstanceMethod(cls,selector);sig=m?[NSMethodSignature signatureWithObjCTypes:method_getTypeEncoding(m)]:nil;
        valid=sig&&sig.numberOfArguments==3&&(sig.methodReturnType[0]=='B'||sig.methodReturnType[0]=='c')&&[sig getArgumentTypeAtIndex:2][0]=='@';
        if(valid){MFPrivateABIInstallHook(@"external-application-router", cls,selector,(IMP)MFExternalExecute,(IMP*)&MFExecutionOriginal);installed[6]=YES;}
        NSLog(@"[MeiFlow] external-app-diagnostic hook=native-execution valid=%d types=%s",valid,m?method_getTypeEncoding(m):"");
    }
    if(!installed[7]) {
        cls=NSClassFromString(@"SBWorkspaceApplicationSceneTransitionContext");selector=NSSelectorFromString(@"sendActivationResultError:");
        m=class_getInstanceMethod(cls,selector);sig=m?[NSMethodSignature signatureWithObjCTypes:method_getTypeEncoding(m)]:nil;
        valid=sig&&sig.numberOfArguments==3&&strcmp(sig.methodReturnType,"v")==0&&[sig getArgumentTypeAtIndex:2][0]=='@';
        if(valid){MFPrivateABIInstallHook(@"external-application-router", cls,selector,(IMP)MFExternalNativeResult,(IMP*)&MFNativeResultOriginal);installed[7]=YES;}
        NSLog(@"[MeiFlow] external-app-diagnostic hook=native-result valid=%d types=%s",valid,m?method_getTypeEncoding(m):"");
    }
    if(!installed[8]) {
        cls=NSClassFromString(@"SBMainWorkspace");selector=NSSelectorFromString(@"_handleUserActionRequest:options:activationSettings:origin:withResult:");
        m=class_getInstanceMethod(cls,selector);
        valid=m&&strcmp(method_getTypeEncoding(m),"v56@0:8@16@24@32@40@?48")==0;
        if(valid){MFPrivateABIInstallHook(@"external-application-router", cls,selector,(IMP)MFExternalUserAction,(IMP*)&MFUserActionOriginal);installed[8]=YES;}
        NSLog(@"[MeiFlow] external-app-diagnostic hook=user-action-source valid=%d types=%s",valid,m?method_getTypeEncoding(m):"");
    }
}
@end
