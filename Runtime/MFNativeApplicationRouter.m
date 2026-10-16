#import "MFNativeApplicationRouter.h"
#import "MFContentLayout.h"
#import <objc/message.h>

static BOOL MFNativeMethod(id object, NSString *name, BOOL booleanArgument) {
    Method method=class_getInstanceMethod([object class],NSSelectorFromString(name));
    if (!method) return NO;
    NSMethodSignature *sig=[NSMethodSignature signatureWithObjCTypes:method_getTypeEncoding(method)];
    if (sig.numberOfArguments!=3 || strcmp(sig.methodReturnType,"v")!=0) return NO;
    char type=[sig getArgumentTypeAtIndex:2][0];
    return booleanArgument ? type=='B'||type=='c' : type=='@';
}
static NSInteger MFNativeBool(id object, NSString *name) {
    Method method=class_getInstanceMethod([object class],NSSelectorFromString(name));
    if (!method) return -1;
    NSMethodSignature *sig=[NSMethodSignature signatureWithObjCTypes:method_getTypeEncoding(method)];
    if(sig.numberOfArguments!=2 || (sig.methodReturnType[0]!='B'&&sig.methodReturnType[0]!='c'))return -1;
    return ((BOOL(*)(id,SEL))objc_msgSend)(object,NSSelectorFromString(name));
}
static NSInteger MFNativeOriginPID(id origin) {
    Method method=class_getInstanceMethod([origin class],NSSelectorFromString(@"pid"));
    if(!method)return 0;
    NSMethodSignature *sig=[NSMethodSignature signatureWithObjCTypes:method_getTypeEncoding(method)];
    if(sig.numberOfArguments!=2)return 0;
    NSInvocation *call=[NSInvocation invocationWithMethodSignature:sig];call.target=origin;call.selector=NSSelectorFromString(@"pid");
    @try {
        switch(sig.methodReturnType[0]) {
            case 'i': {int value=0;[call invoke];[call getReturnValue:&value];return value>0?value:0;}
            case 'I': {unsigned value=0;[call invoke];[call getReturnValue:&value];return value<=INT_MAX?value:0;}
            case 'q': {long long value=0;[call invoke];[call getReturnValue:&value];return value>0&&value<=INT_MAX?(NSInteger)value:0;}
            case 'Q': {unsigned long long value=0;[call invoke];[call getReturnValue:&value];return value<=INT_MAX?(NSInteger)value:0;}
        }
    } @catch(__unused NSException *e) {}
    return 0;
}
static BOOL MFNativeIntegerArgument(NSInvocation *call,NSUInteger index,NSInteger value) {
    switch([call.methodSignature getArgumentTypeAtIndex:index][0]) {
        case 'q': {long long v=value;[call setArgument:&v atIndex:index];return YES;}
        case 'Q': {unsigned long long v=value;[call setArgument:&v atIndex:index];return YES;}
        case 'i': {int v=(int)value;[call setArgument:&v atIndex:index];return YES;}
        case 'I': {unsigned v=(unsigned)value;[call setArgument:&v atIndex:index];return YES;}
        case 'B': {BOOL v=value!=0;[call setArgument:&v atIndex:index];return YES;}
        case 'c': {signed char v=(signed char)value;[call setArgument:&v atIndex:index];return YES;}
    }
    return NO;
}
static NSDictionary *MFNativeIdentity(NSDictionary *state) {
    if (!state) return nil;
    NSMutableDictionary *identity=[NSMutableDictionary new];
    for (NSString *key in @[@"bundle",@"context",@"sceneToken",@"handleToken",@"processToken",@"pid"])
        if(state[key])identity[key]=state[key];
    return identity;
}
static BOOL MFNativeStateMatches(NSDictionary *identity,NSDictionary *current) {
    return identity.count>=4 && [identity isEqual:MFNativeIdentity(current)];
}
id MFNativeApplicationTargetEntity(id context) {
    id entities=MFContentLayoutObject(context,@"applicationSceneEntities");
    if([entities isKindOfClass:NSSet.class])entities=[entities allObjects];
    // iOS 17.1.1 _executeApplicationTransitionRequest: consumes this list.
    // URLCore may leave activatingEntity nil even for a complete request.
    return [entities isKindOfClass:NSArray.class]&&[entities count]==1?[entities firstObject]:nil;
}
static BOOL MFNativeSceneMatches(id context,NSDictionary *state) {
    id handle=MFContentLayoutObject(MFNativeApplicationTargetEntity(context),@"sceneHandle");
    id scene=MFContentLayoutObject(handle,@"sceneIfExists") ?: MFContentLayoutObject(handle,@"scene");
    return state[@"scene"]&&scene==state[@"scene"]&&handle==state[@"handle"];
}
static NSString *MFNativeTarget(id context) {
    id app=MFContentLayoutObject(MFNativeApplicationTargetEntity(context),@"application");
    id bundle=MFContentLayoutObject(app,@"bundleIdentifier");
    return [bundle isKindOfClass:NSString.class] ? bundle : @"";
}

@interface MFNativeApplicationTransaction : NSObject
@property NSString *identifier,*source,*target,*windowRequestIdentifier;
@property id request,context,entity;
@property NSDictionary *sourceState,*returnRelation;
@property NSArray<NSDictionary *> *sourceCandidates;
@property NSString *returnCaller;
@property BOOL finished,hadTargetWindow,functionOpen;
@property(copy) BOOL (^execute)(id);
@property(copy) void (^delivered)(BOOL);
@end
@implementation MFNativeApplicationTransaction @end

@interface MFNativeApplicationRouter ()
@property id<MFNativeApplicationHosting> host;
@property NSMutableDictionary<NSString *,MFNativeApplicationTransaction *> *pending;
@property NSMutableDictionary<NSString *,NSDictionary *> *relations;
@property NSHashTable *seenRequests;
@property NSMapTable *nativeResults;
@property NSMutableDictionary<NSString *,NSDate *> *functionExpectations;
@property NSMutableDictionary<NSString *,void (^)(BOOL)> *functionDeliveries;
@end

@implementation MFNativeApplicationRouter
- (instancetype)initWithHost:(id<MFNativeApplicationHosting>)host {
    if((self=[super init])) {
        _host=host;_pending=[NSMutableDictionary new];_relations=[NSMutableDictionary new];
        _seenRequests=[NSHashTable hashTableWithOptions:NSPointerFunctionsWeakMemory|NSPointerFunctionsObjectPointerPersonality];
        _nativeResults=[NSMapTable mapTableWithKeyOptions:NSPointerFunctionsWeakMemory|NSPointerFunctionsObjectPointerPersonality valueOptions:NSPointerFunctionsStrongMemory];
        _functionExpectations=[NSMutableDictionary new];_functionDeliveries=[NSMutableDictionary new];
    }
    return self;
}
- (id)activationSettingsForUserAction:(id)settings origin:(id)origin target:(NSString *)target {
    if(!NSThread.isMainThread||!settings)return settings;
    id source=MFContentLayoutObject(origin,@"bundleIdentifier");
    if(![source isKindOfClass:NSString.class]||![source length]||[source isEqual:target]||
       ![self.host acceptsNativeApplicationSource:source target:target])return settings;
    NSDictionary *state=[self.host nativeRoutingStateForBundleIdentifier:source];
    NSInteger pid=MFNativeOriginPID(origin);
    if([state[@"role"]isEqual:@"lightweight"]||[state[@"role"]isEqual:@"mini"])
        NSLog(@"[MeiFlow] native-app-route stage=source-visibility-check source=%@ target=%@ pid=%ld expectedPID=%@ role=%@ visible=%d settingsClass=%@",
            source,target,(long)pid,state[@"pid"],state[@"role"],[state[@"userActionVisible"]boolValue],NSStringFromClass([settings class]));
    if(pid<=0||[state[@"pid"]integerValue]!=pid||![state[@"userActionVisible"]boolValue])return settings;
    BOOL qualified=[state[@"role"]isEqual:@"lightweight"];
    if(!qualified&&[state[@"role"]isEqual:@"mini"]) {
        NSDictionary *relation=self.relations[source];
        NSDictionary *destination=[self.host nativeRoutingStateForBundleIdentifier:target];
        if(MFNativeStateMatches(relation[@"targetIdentity"],state))
            for(NSDictionary *candidate in relation[@"sources"])
                if(MFNativeStateMatches(candidate[@"identity"],destination))qualified=YES;
    }
    if(!qualified||![settings conformsToProtocol:@protocol(NSCopying)])return settings;
    @try {
        // SBActivationSettings.copyWithZone allocates a new instance and applies
        // the original values. The original object may outlive this call.
        id scoped=[settings copy];if(!scoped||scoped==settings)return settings;
        SEL selector=NSSelectorFromString(@"setFlag:forActivationSetting:");
        Method method=class_getInstanceMethod([scoped class],selector);if(!method)return settings;
        NSMethodSignature *sig=[NSMethodSignature signatureWithObjCTypes:method_getTypeEncoding(method)];
        if(sig.numberOfArguments!=4||strcmp(sig.methodReturnType,"v")!=0||
           !strchr("iIqQ",[sig getArgumentTypeAtIndex:3][0]))return settings;
        NSInvocation *call=[NSInvocation invocationWithMethodSignature:sig];call.target=scoped;call.selector=selector;
        // 21B91's _handleUserActionRequest reads 0x30 before rejecting a
        // source as neither visible nor entitled. Only our proven source qualifies.
        if(!MFNativeIntegerArgument(call,2,1)||!MFNativeIntegerArgument(call,3,0x30))return settings;
        [call invoke];
        NSLog(@"[MeiFlow] native-app-route stage=source-visibility-qualified source=%@ target=%@ pid=%ld role=%@ scopedCopy=1 activationFlag=48",
            source,target,(long)pid,state[@"role"]);
        return scoped;
    } @catch(__unused NSException *e) {return settings;}
}
- (void)expectFunctionOpenForTarget:(NSString *)target lifetime:(NSTimeInterval)lifetime {
    [self expectFunctionOpenForTarget:target lifetime:lifetime delivered:nil];
}
- (void)expectFunctionOpenForTarget:(NSString *)target lifetime:(NSTimeInterval)lifetime
                          delivered:(void (^)(BOOL))delivered {
    if(!NSThread.isMainThread||![target isKindOfClass:NSString.class]||!target.length||lifetime<=0) {
        if(delivered)delivered(NO);
        return;
    }
    NSTimeInterval bounded=MIN(lifetime,10.0);
    void (^previous)(BOOL)=self.functionDeliveries[target];
    if(previous){[self.functionDeliveries removeObjectForKey:target];previous(NO);}
    NSDate *expiry=[NSDate dateWithTimeIntervalSinceNow:bounded];
    self.functionExpectations[target]=expiry;
    if(delivered)self.functionDeliveries[target]=[delivered copy];
    NSLog(@"[MeiFlow] native-app-route stage=function-expected target=%@ lifetimeMs=%.0f",target,bounded*1000.0);
    __weak typeof(self) weakSelf=self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)((bounded+0.05)*NSEC_PER_SEC)),dispatch_get_main_queue(),^{
        MFNativeApplicationRouter *self=weakSelf;
        if(!self||self.functionExpectations[target]!=expiry)return;
        [self.functionExpectations removeObjectForKey:target];
        void (^unused)(BOOL)=self.functionDeliveries[target];
        [self.functionDeliveries removeObjectForKey:target];
        if(unused)unused(NO);
    });
}
- (void)finishFunction:(MFNativeApplicationTransaction *)t accepted:(BOOL)accepted {
    void (^delivered)(BOOL)=t.delivered;t.delivered=nil;
    if(delivered)delivered(accepted);
}
- (void)log:(NSString *)stage transaction:(MFNativeApplicationTransaction *)t reason:(NSString *)reason {
    NSLog(@"[MeiFlow] native-app-route stage=%@ transaction=%@ source=%@ target=%@ reason=%@",
          stage,t.identifier,t.source,t.target,reason ?: @"");
}
- (void)fail:(MFNativeApplicationTransaction *)t reason:(NSString *)reason {
    if(t.finished)return;
    t.finished=YES;[self.pending removeObjectForKey:t.identifier];
    NSDictionary *state=[self.host nativeRoutingStateForBundleIdentifier:t.target];
    if(t.windowRequestIdentifier.length)[self.host cancelExternalApplicationRequestIdentifier:t.windowRequestIdentifier];
    if(!t.hadTargetWindow&&t.windowRequestIdentifier.length&&[state[@"requestIdentifier"]isEqual:t.windowRequestIdentifier])
        [self.host closeNativeRoutingState:state];
    // 21B91 implements its own sent-result guard and clears the original block.
    NSError *error=[NSError errorWithDomain:@"com.xcode.meiflow.native-open" code:1
        userInfo:@{NSLocalizedDescriptionKey:reason ?: @"Window request cancelled"}];
    ((void(*)(id,SEL,id))objc_msgSend)(t.context,NSSelectorFromString(@"sendActivationResultError:"),error);
    [self log:@"failed" transaction:t reason:reason];t.execute=nil;
    [self finishFunction:t accepted:NO];
}
- (void)windowResult:(NSDictionary *)result transaction:(MFNativeApplicationTransaction *)t {
    if(!t||t.finished||self.pending[t.identifier]!=t)return;
    if([result[@"requestIdentifier"]isKindOfClass:NSString.class])t.windowRequestIdentifier=result[@"requestIdentifier"];
    if(![result[@"terminal"]boolValue])return;
    if(![result[@"success"]boolValue]||![result[@"windowCommitted"]boolValue]) {
        [self fail:t reason:result[@"reason"] ?: @"window-not-committed"];return;
    }
    NSDictionary *state=[self.host nativeRoutingStateForBundleIdentifier:t.target];
    BOOL exact=[state[@"role"]isEqual:@"lightweight"]&&MFNativeSceneMatches(t.context,state)&&
        MFContentLayoutObject(t.request,@"applicationContext")==t.context&&
        MFNativeApplicationTargetEntity(t.context)==t.entity&&[MFNativeTarget(t.context)isEqual:t.target];
    if(!exact) {
        id handle=MFContentLayoutObject(MFNativeApplicationTargetEntity(t.context),@"sceneHandle");
        id scene=MFContentLayoutObject(handle,@"sceneIfExists") ?: MFContentLayoutObject(handle,@"scene");
        NSLog(@"[MeiFlow] native-app-route stage=target-proof-mismatch transaction=%@ role=%@ entityClass=%@ nativeScene=%p hostedScene=%p nativeHandle=%p hostedHandle=%p contextSame=%d entitySame=%d",
            t.identifier,state[@"role"] ?: @"",NSStringFromClass([t.entity class]),scene,state[@"scene"],handle,state[@"handle"],
            MFContentLayoutObject(t.request,@"applicationContext")==t.context,MFNativeApplicationTargetEntity(t.context)==t.entity);
        [self fail:t reason:@"target-scene-mismatch"];return;
    }
    [self log:@"window-committed" transaction:t reason:@"exact-scene-handle"];
    ((void(*)(id,SEL,BOOL))objc_msgSend)(t.context,NSSelectorFromString(@"setBackground:"),YES);
    ((void(*)(id,SEL,BOOL))objc_msgSend)(t.context,NSSelectorFromString(@"setAnimationDisabled:"),YES);
    // Publish ownership before calling native code, which may reenter hooks.
    t.finished=YES;[self.pending removeObjectForKey:t.identifier];
    [self registerNativeResult:t];
    BOOL accepted=NO;
    @try { accepted=t.execute(t.request); }
    @catch(__unused NSException *exception) {
        NSError *error=[NSError errorWithDomain:@"com.xcode.meiflow.native-open" code:2 userInfo:nil];
        ((void(*)(id,SEL,id))objc_msgSend)(t.context,NSSelectorFromString(@"sendActivationResultError:"),error);
    }
    [self log:@"native-action-issued" transaction:t reason:accepted?@"system-accepted":@"system-rejected"];
    [self finishFunction:t accepted:accepted];
    if(!accepted) {
        NSError *error=[NSError errorWithDomain:@"com.xcode.meiflow.native-open" code:3 userInfo:nil];
        ((void(*)(id,SEL,id))objc_msgSend)(t.context,NSSelectorFromString(@"sendActivationResultError:"),error);
    }
    if(accepted&&t.returnRelation) {
        [self.relations removeObjectForKey:t.returnCaller];
    } else if(accepted&&t.sourceCandidates.count) {
        for(NSString *bundle in self.relations.allKeys) {
            NSDictionary *old=self.relations[bundle];
            if(!MFNativeStateMatches(old[@"targetIdentity"],[self.host nativeRoutingStateForBundleIdentifier:bundle]))
                [self.relations removeObjectForKey:bundle];
        }
        NSMutableArray *sources=[NSMutableArray new];
        for(NSDictionary *candidate in t.sourceCandidates)
            if(![candidate[@"bundle"]isEqual:t.target])
                [sources addObject:@{@"identity":MFNativeIdentity(candidate),@"role":candidate[@"role"]}];
        self.relations[t.target]=@{@"sources":sources,@"origin":t.source,
            @"targetIdentity":MFNativeIdentity(state),@"ownsTarget":@YES,@"createdAt":NSDate.date};
    }
    t.execute=nil;
}
- (void)registerNativeResult:(MFNativeApplicationTransaction *)t {
    NSMutableDictionary *record=[@{@"transaction":t.identifier,@"source":t.source,@"target":t.target}mutableCopy];
    if([t.returnRelation[@"ownsTarget"]boolValue]) {
        NSDictionary *caller=[self.host nativeRoutingStateForBundleIdentifier:t.returnCaller];
        if(MFNativeStateMatches(t.returnRelation[@"targetIdentity"],caller)) {
            NSMutableDictionary *identity=[MFNativeIdentity(caller)mutableCopy];
            if(caller[@"operation"])identity[@"operation"]=caller[@"operation"];
            record[@"closeCaller"]=identity;
        }
    }
    [self.nativeResults setObject:record forKey:t.context];
}
- (void)observeNativeResultForContext:(id)context error:(id)error {
    NSDictionary *record=[self.nativeResults objectForKey:context];if(!record)return;
    [self.nativeResults removeObjectForKey:context];
    NSLog(@"[MeiFlow] native-app-route stage=native-result transaction=%@ source=%@ target=%@ success=%d",
        record[@"transaction"],record[@"source"],record[@"target"],error==nil);
    if(!error&&record[@"closeCaller"])[self.host closeNativeRoutingState:record[@"closeCaller"]];
}
- (BOOL)interceptTransitionRequest:(id)request metadata:(NSDictionary *)metadata execute:(BOOL (^)(id))execute {
    if(!NSThread.isMainThread||!request||!execute)return NO;
    if ([self.host respondsToSelector:@selector(prepareOwnedFullscreenTransitionRequest:metadata:)]) {
        @try {
            [self.host prepareOwnedFullscreenTransitionRequest:request metadata:metadata];
        } @catch (NSException *exception) {
            // Preparation must not suppress delivery of the original request.
            NSLog(@"[MeiFlow] fullscreen-native-animation-policy-v352 preparationException=%@ originalRequestPreserved=1", exception.name);
        }
    }
    if([self.seenRequests containsObject:request])return YES;
    id context=MFContentLayoutObject(request,@"applicationContext");
    NSString *target=MFNativeTarget(context);
    NSString *source=[metadata[@"source"]isKindOfClass:NSString.class]?metadata[@"source"]:@"";
    BOOL payload=[metadata[@"scheme"]length]>0 || [metadata[@"actionCount"]unsignedIntegerValue]>0;
    // A More-panel function opened by SpringBoard itself, expected moments ago.
    NSDate *expectation=target.length?self.functionExpectations[target]:nil;
    if(expectation&&[expectation timeIntervalSinceNow]<=0){[self.functionExpectations removeObjectForKey:target];expectation=nil;}
    BOOL functionOpen=expectation!=nil&&payload&&(!source.length||[source isEqual:@"com.apple.springboard"]);
    if(!target.length||
       (!functionOpen&&(!source.length||[source isEqual:target]||[source isEqual:@"com.apple.springboard"]))||
       MFNativeBool(context,@"isBackground")!=NO||!MFNativeApplicationTargetEntity(context)||
       ([metadata[@"target"]length]&&![metadata[@"target"]isEqual:target])||
       (!functionOpen&&![self.host acceptsNativeApplicationSource:source target:target])||
       !MFNativeMethod(context,@"setBackground:",YES)||!MFNativeMethod(context,@"setAnimationDisabled:",YES)||
       !MFNativeMethod(context,@"sendActivationResultError:",NO))return NO;
    void (^functionDelivered)(BOOL)=nil;
    if(functionOpen) {
        [self.functionExpectations removeObjectForKey:target];
        functionDelivered=self.functionDeliveries[target];[self.functionDeliveries removeObjectForKey:target];
    }
    MFNativeApplicationTransaction *t=[MFNativeApplicationTransaction new];
    t.identifier=NSUUID.UUID.UUIDString;t.request=request;t.context=context;t.entity=MFNativeApplicationTargetEntity(context);
    t.source=functionOpen?@"com.apple.springboard":source;t.target=target;t.execute=execute;t.functionOpen=functionOpen;
    t.delivered=functionDelivered;
    t.sourceState=functionOpen?nil:[self.host nativeRoutingStateForBundleIdentifier:source];
    t.sourceCandidates=functionOpen?@[]:(t.sourceState?@[t.sourceState]:[self.host nativeRoutingSourceCandidates]);
    NSDictionary *targetState=[self.host nativeRoutingStateForBundleIdentifier:target];
    t.hadTargetWindow=targetState&&![targetState[@"role"]isEqual:@"fullscreen"];
    NSMutableArray *returnMatches=[NSMutableArray new];
    for(NSString *caller in self.relations) {
        NSDictionary *relation=self.relations[caller];
        if(![caller isEqual:source]&&![relation[@"origin"]isEqual:source])continue;
        if(!MFNativeStateMatches(relation[@"targetIdentity"],[self.host nativeRoutingStateForBundleIdentifier:caller]))continue;
        for(NSDictionary *candidate in relation[@"sources"])
            if(MFNativeStateMatches(candidate[@"identity"],targetState))
                [returnMatches addObject:@{@"relation":relation,@"caller":caller,@"role":candidate[@"role"]}];
    }
    if(returnMatches.count==1) {
        NSDictionary *match=returnMatches.firstObject;
        t.returnRelation=match[@"relation"];t.returnCaller=match[@"caller"];
        if([match[@"role"]isEqual:@"fullscreen"]&&[targetState[@"role"]isEqual:@"fullscreen"]&&MFNativeSceneMatches(context,targetState)) {
            [self.seenRequests addObject:request];
            [self registerNativeResult:t];
            // A has stayed in Workspace fullscreen throughout. Deliver the
            // callback as a background action, without another visual launch.
            ((void(*)(id,SEL,BOOL))objc_msgSend)(context,NSSelectorFromString(@"setBackground:"),YES);
            ((void(*)(id,SEL,BOOL))objc_msgSend)(context,NSSelectorFromString(@"setAnimationDisabled:"),YES);
            BOOL accepted=execute(request);
            if(!accepted) {
                NSError *error=[NSError errorWithDomain:@"com.xcode.meiflow.native-open" code:3 userInfo:nil];
                ((void(*)(id,SEL,id))objc_msgSend)(context,NSSelectorFromString(@"sendActivationResultError:"),error);
            }
            [self.relations removeObjectForKey:t.returnCaller];
            [self log:@"callback-to-source" transaction:t reason:accepted?@"fullscreen-left-unchanged":@"system-rejected"];
            return YES;
        }
    }
    // A normal foreground activation/return need not carry a URL. An exact
    // visible source or a captured return relation supplies the user context.
    if(!payload&&!t.sourceState&&!t.returnRelation)return NO;
    [self.seenRequests addObject:request];self.pending[t.identifier]=t;
    [self log:@"received" transaction:t reason:functionOpen?@"springboard-function":@"native-transition-request"];
    __weak typeof(self) weakSelf=self;__weak MFNativeApplicationTransaction *weakTransaction=t;
    dispatch_async(dispatch_get_main_queue(),^{
        MFNativeApplicationRouter *self=weakSelf;MFNativeApplicationTransaction *t=weakTransaction;
        if(!self||!t||t.finished)return;
        BOOL admitted=[self.host openExternalApplicationBundleIdentifier:t.target outcomeHandler:^(NSDictionary *result){
            dispatch_async(dispatch_get_main_queue(),^{[weakSelf windowResult:result transaction:weakTransaction];});
        }];
        if(!admitted)[self fail:t reason:@"window-admission-rejected"];
    });
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,15*NSEC_PER_SEC),dispatch_get_main_queue(),^{
        MFNativeApplicationTransaction *t=weakTransaction;
        if(t&&!t.finished)[weakSelf fail:t reason:@"native-open-deadline"];
    });
    return YES;
}
@end
