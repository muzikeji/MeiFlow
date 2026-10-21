#import "MFExistingSceneSessionProvider.h"
#import "Runtime/MFLiveObjects.h"
#import "MFScenePresentationLease.h"
#import "MFSceneSurfaceContainerView.h"
#import "MFSmallWindowEnvironment.h"
#import "MFSmallWindowInterfaceOrientation.h"
#import "MFSmallWindowRequest.h"
#import <objc/message.h>
#import <math.h>
#import <string.h>

@protocol MFExistingNativeTransaction <NSObject>
- (instancetype)initWithSceneToUpdate:(NSString *)identifier newSettings:(id)settings transitionContext:(id)context;
@end

static NSError *MFExistingSceneError(NSString *reason) {
    return [NSError errorWithDomain:@"com.xcode.meiflow.existing-scene" code:1
        userInfo:@{NSLocalizedDescriptionKey:reason ?: @"Existing Scene unavailable"}];
}
static NSString *MFExistingSceneToken(id object) {
    return object == nil ? @"" : [NSString stringWithFormat:@"%p", (__bridge void *)object];
}
static const char *MFExistingSceneType(const char *type) {
    if (type == NULL) return "";
    while (*type && strchr("rnNoORV", *type)) type++;
    return type;
}
static NSMethodSignature *MFExistingSceneSignature(id object, NSString *name,
                                                  NSUInteger count, const char *result) {
    if (object == nil || ![object respondsToSelector:NSSelectorFromString(name)]) return nil;
    NSMethodSignature *signature = [object methodSignatureForSelector:NSSelectorFromString(name)];
    if (signature == nil || signature.numberOfArguments != count + 2) return nil;
    const char *actual = MFExistingSceneType(signature.methodReturnType);
    return (*result == '@' ? *actual == '@' : strcmp(actual, result) == 0) ? signature : nil;
}
static id MFExistingSceneObject(id object, NSString *name) {
    if (MFExistingSceneSignature(object, name, 0, "@") == nil) return nil;
    @try { return ((id (*)(id,SEL))objc_msgSend)(object,NSSelectorFromString(name)); }
    @catch (__unused NSException *exception) { return nil; }
}
static id MFExistingSceneOneObject(id object, NSString *name, id argument) {
    NSMethodSignature *signature = MFExistingSceneSignature(object,name,1,"@");
    if (signature == nil || *MFExistingSceneType([signature getArgumentTypeAtIndex:2]) != '@') return nil;
    @try { return ((id (*)(id,SEL,id))objc_msgSend)(object,NSSelectorFromString(name),argument); }
    @catch (__unused NSException *exception) { return nil; }
}
static BOOL MFExistingSceneRead(id object, NSString *name, const char *type, void *value) {
    NSMethodSignature *signature = MFExistingSceneSignature(object,name,0,type);
    if (signature == nil || value == NULL) return NO;
    @try {
        NSInvocation *invocation = [NSInvocation invocationWithMethodSignature:signature];
        invocation.target=object;invocation.selector=NSSelectorFromString(name);
        [invocation invoke];[invocation getReturnValue:value];return YES;
    } @catch (__unused NSException *exception) { return NO; }
}
static BOOL MFExistingSceneSetBool(id object, NSString *name, BOOL value) {
    NSMethodSignature *signature=MFExistingSceneSignature(object,name,1,"v");
    if (signature == nil || strcmp(MFExistingSceneType([signature getArgumentTypeAtIndex:2]),@encode(BOOL)) != 0) return NO;
    @try { ((void (*)(id,SEL,BOOL))objc_msgSend)(object,NSSelectorFromString(name),value);return YES; }
    @catch (__unused NSException *exception) { return NO; }
}
static BOOL MFExistingSceneSendVoid(id object, NSString *name) {
    if (MFExistingSceneSignature(object,name,0,"v") == nil) return NO;
    @try { ((void (*)(id,SEL))objc_msgSend)(object,NSSelectorFromString(name));return YES; }
    @catch (__unused NSException *exception) { return NO; }
}
// 1.0.2-003: 21B91's FBScene answers _isLegacy (and isLegacy); 20A380's
// answers only isLegacy. The iOS 17 flag decides when it exists; with neither
// the reader answers NO and names the contract "unavailable". Same order as
// MFSceneSessionSceneIsLegacy in the Scene provider's runtime probe.
static BOOL MFExistingSceneIsLegacy(id scene, NSString **contract) {
    BOOL legacy=NO;
    if (MFExistingSceneRead(scene,@"_isLegacy",@encode(BOOL),&legacy)) { if (contract) *contract=@"ios17-_isLegacy"; return legacy; }
    if (MFExistingSceneRead(scene,@"isLegacy",@encode(BOOL),&legacy)) { if (contract) *contract=@"ios16-isLegacy"; return legacy; }
    if (contract) *contract=@"unavailable";
    return NO;
}
static NSDictionary *MFExistingSceneGeometry(id settings) {
    CGRect frame=CGRectZero;long long orientation=0,mode=0;unsigned long long angleMode=0;double angle=0;
    // 1.0.2-003: the host reference angle pair exists from iOS 17 (21B91);
    // 20A380 settings have neither accessor. Both or none; half a pair is no contract.
    NSUInteger hostAnglePairAccessors=(MFExistingSceneRead(settings,@"hostReferenceAngleMode","Q",&angleMode)?1:0)+
        (MFExistingSceneRead(settings,@"angleFromHostReferenceUprightDirection","d",&angle)?1:0);
    BOOL hostAnglePair=hostAnglePairAccessors==2;
    BOOL valid=MFExistingSceneRead(settings,@"frame",@encode(CGRect),&frame) &&
        MFExistingSceneRead(settings,@"interfaceOrientation","q",&orientation) &&
        MFSmallWindowInterfaceOrientationIsValid(orientation) &&
        MFExistingSceneRead(settings,@"interfaceOrientationMode","q",&mode) &&
        (hostAnglePairAccessors==2 || hostAnglePairAccessors==0) &&
        (!hostAnglePair || isfinite(angle)) && isfinite(frame.origin.x) && isfinite(frame.origin.y) &&
        isfinite(frame.size.width) && isfinite(frame.size.height) && frame.size.width>0 && frame.size.height>0;
    // 457 (B32): the orientation map resolver is recorded for the before/after
    // comparison only (it is stripped there); a portrait-only App's settings
    // have none on 21B91 (Douyin, device 2026-10-20 15:57), and requiring it
    // sent every such App onto the cross-aspect bootstrap (visible fullscreen
    // launch before the shrink). The display configuration stays required.
    id resolver=MFExistingSceneObject(settings,@"interfaceOrientationMapResolver");
    id display=MFExistingSceneObject(settings,@"displayConfiguration");
    if (!valid || display==nil) return nil;
    return @{ @"frame":NSStringFromCGRect(frame), @"orientation":@(orientation),
        @"mode":@(mode), @"angleMode":@(angleMode), @"angle":@(angle),
        @"angleContract":hostAnglePair ? @"ios17-host-reference-angle" : @"ios16-interface-orientation-only",
        @"resolver":MFExistingSceneToken(resolver), @"display":MFExistingSceneToken(display) };
}

static id MFExistingScenePrepareSettings(id settings, BOOL foreground,
                                         NSDictionary **details) {
    NSDictionary *originalGeometry = MFExistingSceneGeometry(settings);
    id copy = nil;
    @try {
        if (MFExistingSceneSignature(settings, @"mutableCopy", 0, "@") != nil) {
            // A direct copy-family message also preserves ARC ownership rules.
            copy = [settings mutableCopy];
        }
    } @catch (__unused NSException *exception) {}
    BOOL distinctCopy = copy != nil && copy != settings;
    BOOL wroteForeground = originalGeometry != nil && distinctCopy &&
        MFExistingSceneSetBool(copy, @"setForeground:", foreground);
    // 1.0.2-003: 20A380's mutable settings carry setBackgrounded: (21B91 has
    // none; there isBackgrounded is exactly !isForeground). Written beside the
    // foreground flag so the copied lifecycle pair agrees on both builds.
    BOOL backgroundedSetterUsed = wroteForeground &&
        MFExistingSceneSetBool(copy, @"setBackgrounded:", !foreground);
    BOOL observedForeground = NO, observedBackgrounded = NO;
    BOOL foregroundReadable = distinctCopy && MFExistingSceneRead(
        copy, @"isForeground", @encode(BOOL), &observedForeground);
    BOOL backgroundedReadable = distinctCopy && MFExistingSceneRead(
        copy, @"isBackgrounded", @encode(BOOL), &observedBackgrounded);
    NSDictionary *copiedGeometry = distinctCopy ? MFExistingSceneGeometry(copy) : nil;
    BOOL geometryPreserved = originalGeometry != nil &&
        [originalGeometry isEqual:copiedGeometry];
    // On 21B91 isBackgrounded is exactly !isForeground and there is no
    // setBackgrounded:; on 20A380 the flag is stored and written above.
    BOOL lifecycleMatches = wroteForeground && foregroundReadable &&
        backgroundedReadable && observedForeground == foreground &&
        observedBackgrounded == !foreground;
    NSString *reason = originalGeometry == nil ? @"source-geometry-unavailable" :
        !distinctCopy ? @"distinct-mutable-copy-unavailable" :
        !wroteForeground ? @"foreground-setter-unavailable" :
        !lifecycleMatches ? @"copied-lifecycle-readback-mismatch" :
        !geometryPreserved ? @"copied-geometry-mismatch" : @"accepted";
    NSMutableArray *changedKeys = [NSMutableArray array];
    for (NSString *key in originalGeometry) {
        if (![originalGeometry[key] isEqual:copiedGeometry[key]]) {
            [changedKeys addObject:key];
        }
    }
    if (details != NULL) {
        *details = @{
            @"reason": reason,
            @"sourceClass": settings == nil ? @"" : NSStringFromClass([settings class]),
            @"copyClass": copy == nil ? @"" : NSStringFromClass([copy class]),
            @"distinctCopy": @(distinctCopy),
            @"desiredForeground": @(foreground),
            @"foregroundSetterSucceeded": @(wroteForeground),
            @"foregroundReadable": @(foregroundReadable),
            @"foreground": @(observedForeground),
            @"backgroundedReadable": @(backgroundedReadable),
            @"backgrounded": @(observedBackgrounded),
            @"backgroundedIsDerived": @(!backgroundedSetterUsed),
            @"backgroundedSetterUsed": @(backgroundedSetterUsed),
            @"geometryPreserved": @(geometryPreserved),
            @"geometryChangedKeys": [changedKeys sortedArrayUsingSelector:@selector(compare:)],
            @"sourceGeometry": originalGeometry ?: @{},
            @"copiedGeometry": copiedGeometry ?: @{}
        };
    }
    return lifecycleMatches && geometryPreserved ? copy : nil;
}

static BOOL MFExistingSceneIdentity(id scene,id handle,id process) {
    id identifier=MFExistingSceneObject(scene,@"identifier");
    id manager=MFExistingSceneObject(NSClassFromString(@"FBSceneManager"),@"sharedInstance");
    BOOL running=NO;
    return scene!=nil && handle!=nil && process!=nil &&
        [identifier isKindOfClass:NSString.class] && [identifier length]>0 &&
        [identifier isEqual:MFExistingSceneObject(handle,@"sceneIdentifier")] &&
        MFExistingSceneObject(handle,@"sceneIfExists")==scene &&
        MFExistingSceneObject(scene,@"clientProcess")==process &&
        MFExistingSceneOneObject(manager,@"sceneWithIdentifier:",identifier)==scene &&
        MFExistingSceneIsLegacy(scene,NULL) &&
        MFExistingSceneRead(process,@"isRunning",@encode(BOOL),&running) && running;
}
static BOOL MFExistingSceneIsForeground(id scene,BOOL desired) {
    id settings=MFExistingSceneObject(scene,@"settings");BOOL foreground=NO,backgrounded=NO;
    return MFExistingSceneRead(settings,@"isForeground",@encode(BOOL),&foreground) &&
        MFExistingSceneRead(settings,@"isBackgrounded",@encode(BOOL),&backgrounded) &&
        foreground==desired && backgrounded!=desired;
}
static BOOL MFExistingSceneTargetIsWorkspaceOwner(NSString *bundle) {
    NSString *front=nil;
    return MFResolveFrontmostApplication(&front,NULL)==MFFrontmostApplicationResolutionStateApplication && [front isEqual:bundle];
}

@interface MFExistingSceneTransition : NSObject
@property(nonatomic, strong) id scene;
@property(nonatomic, strong) id handle;
@property(nonatomic, strong) id process;
@property(nonatomic, strong) id transaction;
@property(nonatomic, copy) NSDictionary *geometry;
@property(nonatomic, copy) void (^completion)(NSError *);
@property(nonatomic, assign) BOOL foreground;
@property(nonatomic, assign) BOOL issued;
@property(nonatomic, assign) BOOL finished;
@property(nonatomic, assign) NSTimeInterval deadline;
- (void)start;
- (void)poll;
@end
@implementation MFExistingSceneTransition
- (void)finish:(NSError *)error {
    if (self.finished) return;self.finished=YES;
    void (^completion)(NSError *)=self.completion;self.completion=nil;
    if(completion)completion(error);
}
- (void)start {
    if (!NSThread.isMainThread || !MFExistingSceneIdentity(self.scene,self.handle,self.process)) {
        [self finish:MFExistingSceneError(@"Exact Scene identity is unavailable before resume.")];return;
    }
    id settings=MFExistingSceneObject(self.scene,@"settings");
    self.geometry=MFExistingSceneGeometry(settings);
    NSDictionary *copyDetails = nil;
    id copy = MFExistingScenePrepareSettings(settings, self.foreground, &copyDetails);
    NSLog(@"[MeiFlow] small-window direct-existing stage=settings-prepared-v289 scene=%@ result=%@ sourceClass=%@ copyClass=%@ foregroundWritten=%@ foregroundReadable=%@ foreground=%@ backgroundedReadable=%@ backgrounded=%@ geometryPreserved=%@ geometryChangedKeys=%@ transactionIssued=0",
          MFExistingSceneToken(self.scene), copyDetails[@"reason"],
          copyDetails[@"sourceClass"], copyDetails[@"copyClass"],
          copyDetails[@"foregroundSetterSucceeded"], copyDetails[@"foregroundReadable"],
          copyDetails[@"foreground"], copyDetails[@"backgroundedReadable"],
          copyDetails[@"backgrounded"], copyDetails[@"geometryPreserved"],
          copyDetails[@"geometryChangedKeys"]);
    if (copy == nil) {
        NSMutableDictionary *info = [copyDetails mutableCopy];
        info[NSLocalizedDescriptionKey] = [NSString stringWithFormat:
            @"Native Scene lifecycle copy rejected: %@", copyDetails[@"reason"]];
        [self finish:[NSError errorWithDomain:@"com.xcode.meiflow.existing-scene"
                                        code:2 userInfo:info]];
        return;
    }
    id transaction=[NSClassFromString(@"FBUpdateSceneTransaction") alloc];
    NSString *initializer=@"initWithSceneToUpdate:newSettings:transitionContext:";
    NSMethodSignature *signature=MFExistingSceneSignature(transaction,initializer,3,"@");
    BOOL valid=signature!=nil;
    for(NSUInteger i=2;valid&&i<5;i++)valid=*MFExistingSceneType([signature getArgumentTypeAtIndex:i])=='@';
    if(!valid || !MFExistingSceneIdentity(self.scene,self.handle,self.process)) {
        [self finish:MFExistingSceneError(@"Existing Scene transaction ABI or pre-issuance identity is unavailable.")];return;
    }
    @try {
        // On 21B91 this initializer takes an identifier and resolves the exact
        // existing legacy Scene. Passing an FBScene object here is incorrect.
        self.transaction=[(id<MFExistingNativeTransaction>)transaction
            initWithSceneToUpdate:MFExistingSceneObject(self.scene,@"identifier") newSettings:copy transitionContext:nil];
        if(self.transaction==nil || MFExistingSceneObject(self.transaction,@"scene")!=self.scene ||
            !MFExistingSceneIdentity(self.scene,self.handle,self.process)) {
            [self finish:MFExistingSceneError(@"The transaction resolved another Scene.")];return;
        }
        self.deadline=NSProcessInfo.processInfo.systemUptime+5.0;
        self.issued=MFExistingSceneSendVoid(self.transaction,@"begin");
        if(!self.issued){[self finish:MFExistingSceneError(@"Existing Scene transaction could not begin.")];return;}
        NSLog(@"[MeiFlow] small-window direct-existing stage=transaction-issued-v288 scene=%@ foreground=%d nativeGeometry=%@ workspaceActivation=0 sceneCreated=0",
              MFExistingSceneToken(self.scene),self.foreground,self.geometry);
        [self poll];
    } @catch(NSException *exception) {[self finish:MFExistingSceneError(exception.reason)];}
}
- (void)poll {
    if(self.finished)return;
    if(!MFExistingSceneIdentity(self.scene,self.handle,self.process)) {
        [self finish:MFExistingSceneError(@"Scene identity changed during the native transaction.")];return;
    }
    NSDictionary *geometry=MFExistingSceneGeometry(MFExistingSceneObject(self.scene,@"settings"));
    if(MFExistingSceneIsForeground(self.scene,self.foreground)) {
        // The system may replace an equivalent map resolver during activation;
        // orientation, host angle/mode and frame still have to remain native.
        NSMutableDictionary *before=[self.geometry mutableCopy],*after=[geometry mutableCopy];
        [before removeObjectForKey:@"resolver"];[after removeObjectForKey:@"resolver"];
        if(geometry==nil || ![before isEqual:after]) {
            [self finish:MFExistingSceneError(@"Native geometry changed while resuming the existing Scene.")];return;
        }
        [self finish:nil];return;
    }
    if(NSProcessInfo.processInfo.systemUptime>=self.deadline) {
        [self finish:MFExistingSceneError(@"Existing Scene lifecycle readback timed out.")];return;
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(.05*NSEC_PER_SEC)),dispatch_get_main_queue(),^{[self poll];});
}
@end

void MFBackgroundPreparedScene(id scene, id handle, id process,
                               MFHostedSceneSessionCloseCompletion completion) {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{ MFBackgroundPreparedScene(scene,handle,process,completion); });
        return;
    }
    NSString *bundle = MFExistingSceneObject(process, @"bundleIdentifier");
    if (MFExistingSceneTargetIsWorkspaceOwner(bundle)) {
        if (completion) completion(nil);
        return;
    }
    MFExistingSceneTransition *transition = [MFExistingSceneTransition new];
    transition.scene = scene; transition.handle = handle; transition.process = process;
    transition.foreground = NO; transition.completion = completion;
    [transition start];
}

@interface MFExistingHostedSceneSession : NSObject <MFHostedSceneSession>
@property(nonatomic, strong) MFScenePreservationResult *preservationResult;
@property(nonatomic, copy) NSString *sessionIdentifier;
@property(nonatomic, copy) NSString *bundleIdentifier;
@property(nonatomic, assign) MFHostedSceneSessionPhase phase;
@property(nonatomic, strong) UIView *hostView;
@property(nonatomic, strong) id scene;
@property(nonatomic, strong) id handle;
@property(nonatomic, strong) id process;
@property(nonatomic, strong) MFScenePresentationLease *presentationLease;
@property(nonatomic, strong) MFExistingSceneTransition *transition;
@property(nonatomic, copy) NSDictionary *nativeGeometry;
- (void)closeKeepingTask:(BOOL)keep completion:(MFHostedSceneSessionCloseCompletion)completion;
@end
@implementation MFExistingHostedSceneSession
MF_LIVE_OBJECTS_TRACK(MFExistingHostedSceneSession)
- (id)sceneObject{return self.scene;}
- (id)sceneHandleObject{return self.handle;}
- (id)scenePresenterObject{return self.presentationLease.presenter;}
- (id)applicationObject{return MFExistingSceneObject(self.handle,@"application");}
- (NSString *)sceneIdentifierValue{return MFExistingSceneObject(self.scene,@"identifier") ?: @"";}
- (NSDictionary *)diagnosticSnapshot {
    id layerManager=MFExistingSceneObject(self.scene,@"layerManager");
    id layers=MFExistingSceneObject(layerManager,@"layers");
    NSUInteger layerCount=0;
    MFExistingSceneRead(layers,@"count",@encode(NSUInteger),&layerCount);
    NSMutableArray *layerSnapshots=[NSMutableArray array];
    if([layers conformsToProtocol:@protocol(NSFastEnumeration)]) {
        for(id layer in layers) {
            if(layerSnapshots.count>=8)break;
            unsigned int contextID=0;
            BOOL readable=MFExistingSceneRead(layer,@"contextID","I",&contextID);
            [layerSnapshots addObject:@{ @"values":@{ @"contextID":@{ @"available":@(readable),@"value":@(contextID) } } }];
        }
    }
    BOOL ready=self.phase==MFHostedSceneSessionPhaseReady && self.presentationLease.active &&
        MFExistingSceneIdentity(self.scene,self.handle,self.process) && MFExistingSceneIsForeground(self.scene,YES);
    NSInteger orientation=[self.nativeGeometry[@"orientation"] integerValue];
    BOOL landscape=UIInterfaceOrientationIsLandscape(orientation);
    return @{ @"sessionIdentifier":self.sessionIdentifier ?: @"",@"phase":@(self.phase),
        @"sceneIdentifier":self.sceneIdentifierValue,@"sceneToken":MFExistingSceneToken(self.scene),
        @"handleToken":MFExistingSceneToken(self.handle),@"clientProcessToken":MFExistingSceneToken(self.process),
        @"nativeGeometry":self.nativeGeometry ?: @{},
        @"hostDetails":@{ @"route":@"direct-existing-scene-v288",@"directNativeSceneViewHost":@NO,
            @"sceneSurfaceContainerView":@YES,@"workspaceActivation":@NO },
        @"runtimeContracts":@{ @"targetOrientationPolicy":@{
            @"resolved":@YES,@"constrained":@YES,@"aspectValue":@(landscape?2:1),
            @"source":@"initial-existing-scene-orientation",@"preferredOrientation":@(orientation) } },
        @"presentationReadiness":@{ @"presenterReady":@(ready),@"ready":@(ready&&layerCount>0),
            @"layerCount":@(layerCount),@"layers":[layerSnapshots copy] } };
}
- (void)closeKeepingTask:(BOOL)keep completion:(MFHostedSceneSessionCloseCompletion)completion {
    if(!NSThread.isMainThread){dispatch_async(dispatch_get_main_queue(),^{[self closeKeepingTask:keep completion:completion];});return;}
    if(self.phase==MFHostedSceneSessionPhaseClosed || self.phase==MFHostedSceneSessionPhaseBackgrounded){if(completion)completion(nil);return;}
    if(self.phase==MFHostedSceneSessionPhaseClosing){if(completion)completion(MFExistingSceneError(@"Existing Scene close is already in progress."));return;}
    self.phase=MFHostedSceneSessionPhaseClosing;
    self.preservationResult=nil;
    [self.hostView removeFromSuperview];self.hostView=nil;
    NSError *releaseError=nil;
    if(self.presentationLease!=nil && ![self.presentationLease invalidateWithError:&releaseError]) {
        self.phase=MFHostedSceneSessionPhaseFailed;if(completion)completion(releaseError);return;
    }
    if(MFExistingSceneTargetIsWorkspaceOwner(self.bundleIdentifier)) {
        // A new explicit workspace owner must never be backgrounded by cleanup.
        self.preservationResult=[MFScenePreservationResult resultWithDisposition:MFScenePreservationDispositionWorkspaceRetained
            scene:self.scene handle:self.handle clientProcess:self.process];
        self.phase=MFHostedSceneSessionPhaseClosed;if(completion)completion(nil);return;
    }
    MFExistingSceneTransition *transition=[MFExistingSceneTransition new];
    transition.scene=self.scene;transition.handle=self.handle;transition.process=self.process;transition.foreground=NO;
    self.transition=transition;
    transition.completion=^(NSError *error){
        // The bounded transition clears its completion before calling it.
        // Retain this session until close completes even if its caller lets go.
        BOOL exact=MFExistingSceneIdentity(self.scene,self.handle,self.process);
        BOOL background=error==nil && exact && MFExistingSceneIsForeground(self.scene,NO);
        BOOL workspace=error==nil && exact && MFExistingSceneTargetIsWorkspaceOwner(self.bundleIdentifier);
        self.preservationResult=[MFScenePreservationResult resultWithDisposition:
            (background?MFScenePreservationDispositionBackgrounded:(workspace?MFScenePreservationDispositionWorkspaceRetained:MFScenePreservationDispositionFailed))
            scene:self.scene handle:self.handle clientProcess:self.process];
        self.phase=error!=nil?MFHostedSceneSessionPhaseFailed:(keep&&background?MFHostedSceneSessionPhaseBackgrounded:MFHostedSceneSessionPhaseClosed);
        if(completion)completion(error);
    };
    [transition start];
}
- (void)closeWithCompletion:(MFHostedSceneSessionCloseCompletion)completion {[self closeKeepingTask:NO completion:completion];}
- (void)preserveApplicationTaskWithCompletion:(MFHostedSceneSessionCloseCompletion)completion {[self closeKeepingTask:YES completion:completion];}
- (void)relinquishFloatingPresenterAfterWorkspaceCommitWithCompletion:(MFHostedSceneSessionCloseCompletion)completion {
    if(!NSThread.isMainThread){dispatch_async(dispatch_get_main_queue(),^{[self relinquishFloatingPresenterAfterWorkspaceCommitWithCompletion:completion];});return;}
    [self.hostView removeFromSuperview];self.hostView=nil;
    NSError *error=nil;[self.presentationLease invalidateWithError:&error];
    // Workspace retains the exact task; never reactivate this presenter.
    self.phase=MFHostedSceneSessionPhaseBackgrounded;if(completion)completion(error);
}
@end

@interface MFExistingSceneSessionProvider ()
@property(nonatomic, strong) id scene;
@property(nonatomic, strong) id handle;
@property(nonatomic, strong) id process;
@property(nonatomic, strong) MFExistingSceneTransition *transition;
@property(nonatomic, strong) MFExistingHostedSceneSession *preparedSession;
@property(nonatomic, copy) MFSceneSessionPreparationCompletion completion;
@property(nonatomic, copy) MFHostedSceneSessionCloseCompletion cancellationCompletion;
@property(nonatomic, copy) NSString *bundleIdentifier;
@property(nonatomic, strong) NSError *cleanupError;
@property(nonatomic, assign) BOOL preparing;
@property(nonatomic, assign) BOOL cancelled;
@property (nonatomic, assign) BOOL presenterReplacement;
- (void)finish:(MFExistingHostedSceneSession *)session error:(NSError *)error;
- (void)rollback:(NSError *)error;
@end
@implementation MFExistingSceneSessionProvider
MF_LIVE_OBJECTS_TRACK(MFExistingSceneSessionProvider)
+ (BOOL)canResumeScene:(id)scene handle:(id)handle clientProcess:(id)process {
    return NSThread.isMainThread && MFExistingSceneIdentity(scene,handle,process) &&
        MFExistingSceneIsForeground(scene,NO) && MFExistingSceneGeometry(MFExistingSceneObject(scene,@"settings"))!=nil &&
        NSClassFromString(@"FBUpdateSceneTransaction")!=Nil;
}
// 456 (B32): the direct existing-scene route is preferred over the
// cross-aspect bootstrap, but its gate was a bare BOOL. Douyin failed it with
// a lifecycle identical to WeChat's (device 2026-10-20, 15:43:58), so each
// condition is reported for the open-owner classification.
+ (NSDictionary<NSString *, id> *)resumeGateDiagnosticsForScene:(id)scene handle:(id)handle clientProcess:(id)process {
    id identifier=MFExistingSceneObject(scene,@"identifier");
    id manager=MFExistingSceneObject(NSClassFromString(@"FBSceneManager"),@"sharedInstance");
    BOOL running=NO,foreground=NO,backgrounded=NO;
    NSString *legacyContract=nil;
    BOOL legacy=MFExistingSceneIsLegacy(scene,&legacyContract);
    BOOL legacyReadable=![legacyContract isEqual:@"unavailable"];
    BOOL runningReadable=MFExistingSceneRead(process,@"isRunning",@encode(BOOL),&running);
    id settings=MFExistingSceneObject(scene,@"settings");
    BOOL foregroundReadable=MFExistingSceneRead(settings,@"isForeground",@encode(BOOL),&foreground);
    BOOL backgroundedReadable=MFExistingSceneRead(settings,@"isBackgrounded",@encode(BOOL),&backgrounded);
    CGRect frame=CGRectZero;long long orientation=0,mode=0;unsigned long long angleMode=0;double angle=0;
    NSDictionary *geometry=MFExistingSceneGeometry(settings);
    return @{
        @"mainThread":@(NSThread.isMainThread),
        @"identifierValid":@([identifier isKindOfClass:NSString.class] && [identifier length]>0),
        @"identifier":[identifier isKindOfClass:NSString.class] ? identifier : @"",
        @"identifierMatchesHandle":@([identifier isEqual:MFExistingSceneObject(handle,@"sceneIdentifier")]),
        @"handleSceneMatches":@(MFExistingSceneObject(handle,@"sceneIfExists")==scene),
        @"clientProcessMatches":@(MFExistingSceneObject(scene,@"clientProcess")==process),
        @"managerSceneMatches":@(manager!=nil && MFExistingSceneOneObject(manager,@"sceneWithIdentifier:",identifier)==scene),
        @"legacyReadable":@(legacyReadable), @"legacy":@(legacy), @"legacyContract":legacyContract ?: @"",
        @"processRunningReadable":@(runningReadable), @"processRunning":@(running),
        @"settingsClass":settings==nil ? @"" : NSStringFromClass([settings class]),
        @"foregroundReadable":@(foregroundReadable), @"foreground":@(foreground),
        @"backgroundedReadable":@(backgroundedReadable), @"backgrounded":@(backgrounded),
        @"notForeground":@(MFExistingSceneIsForeground(scene,NO)),
        @"geometryValid":@(geometry!=nil),
        @"frameReadable":@(MFExistingSceneRead(settings,@"frame",@encode(CGRect),&frame)),
        @"orientationReadable":@(MFExistingSceneRead(settings,@"interfaceOrientation","q",&orientation)),
        @"orientation":@(orientation),
        @"modeReadable":@(MFExistingSceneRead(settings,@"interfaceOrientationMode","q",&mode)),
        @"angleModeReadable":@(MFExistingSceneRead(settings,@"hostReferenceAngleMode","Q",&angleMode)),
        @"angleReadable":@(MFExistingSceneRead(settings,@"angleFromHostReferenceUprightDirection","d",&angle)),
        @"resolverPresent":@(MFExistingSceneObject(settings,@"interfaceOrientationMapResolver")!=nil),
        @"displayPresent":@(MFExistingSceneObject(settings,@"displayConfiguration")!=nil),
        @"updateTransactionClassPresent":@(NSClassFromString(@"FBUpdateSceneTransaction")!=Nil),
        @"canResume":@([self canResumeScene:scene handle:handle clientProcess:process])
    };
}
+ (BOOL)canReplacePresenterForScene:(id)scene handle:(id)handle clientProcess:(id)process {
    return NSThread.isMainThread && MFExistingSceneIdentity(scene,handle,process) &&
        MFExistingSceneIsForeground(scene,YES) && MFExistingSceneGeometry(MFExistingSceneObject(scene,@"settings"))!=nil &&
        NSClassFromString(@"FBUpdateSceneTransaction")!=Nil;
}
- (instancetype)initWithExpectedScene:(id)scene handle:(id)handle clientProcess:(id)process {
    self=[super init];if(self){_scene=scene;_handle=handle;_process=process;}return self;
}
- (instancetype)initForPresenterReplacementWithExpectedScene:(id)scene handle:(id)handle clientProcess:(id)process {
    self=[self initWithExpectedScene:scene handle:handle clientProcess:process];
    if(self)_presenterReplacement=YES;
    return self;
}
- (void)finish:(MFExistingHostedSceneSession *)session error:(NSError *)error {
    if(!self.preparing)return;self.preparing=NO;self.preparedSession=session;
    MFSceneSessionPreparationCompletion completion=self.completion;self.completion=nil;
    if(completion)completion(session,error);
    MFHostedSceneSessionCloseCompletion cancelled=self.cancellationCompletion;self.cancellationCompletion=nil;
    if(cancelled)cancelled(self.cleanupError);
}
- (void)rollback:(NSError *)error {
    // A presenter replacement never wrote foreground=YES into a backgrounded
    // Scene, so there is nothing to undo; backgrounding it here would hide a
    // still-presented window's App (443).
    if(!self.transition.issued || self.presenterReplacement || !MFExistingSceneIdentity(self.scene,self.handle,self.process) ||
        MFExistingSceneTargetIsWorkspaceOwner(self.bundleIdentifier)) {[self finish:nil error:error];return;}
    MFExistingSceneTransition *rollback=[MFExistingSceneTransition new];rollback.scene=self.scene;
    rollback.handle=self.handle;rollback.process=self.process;rollback.foreground=NO;self.transition=rollback;
    __weak typeof(self) weakSelf=self;
    rollback.completion=^(NSError *cleanupError){
        weakSelf.cleanupError=cleanupError;
        NSLog(@"[MeiFlow] small-window direct-existing stage=rollback-v288 cleanupError=%@ workspaceActivation=0",cleanupError.localizedDescription ?: @"");
        [weakSelf finish:nil error:error];
    };[rollback start];
}
- (void)prepareSessionForRequest:(MFSmallWindowRequest *)request completion:(MFSceneSessionPreparationCompletion)completion {
    if(!NSThread.isMainThread){dispatch_async(dispatch_get_main_queue(),^{[self prepareSessionForRequest:request completion:completion];});return;}
    BOOL gate=self.presenterReplacement ?
        [self.class canReplacePresenterForScene:self.scene handle:self.handle clientProcess:self.process] :
        [self.class canResumeScene:self.scene handle:self.handle clientProcess:self.process];
    if(self.preparing || !request.isValid || !gate ||
        ![request.bundleIdentifier isEqual:MFExistingSceneObject(self.process,@"bundleIdentifier")] ||
        MFExistingSceneTargetIsWorkspaceOwner(request.bundleIdentifier)) {
        completion(nil,MFExistingSceneError(@"Exact background Scene contract is unavailable."));return;
    }
    self.preparing=YES;self.cancelled=NO;self.cleanupError=nil;self.completion=completion;self.bundleIdentifier=request.bundleIdentifier;
    MFExistingSceneTransition *transition=[MFExistingSceneTransition new];transition.scene=self.scene;
    transition.handle=self.handle;transition.process=self.process;transition.foreground=YES;self.transition=transition;
    __weak typeof(self) weakSelf=self;
    transition.completion=^(NSError *error){
        typeof(self) self=weakSelf;if(self==nil)return;
        if(error!=nil || self.cancelled || MFExistingSceneTargetIsWorkspaceOwner(self.bundleIdentifier)) {
            [self rollback:error ?: MFExistingSceneError(@"Existing Scene preparation was cancelled or superseded by workspace ownership.")];return;
        }
        id manager=MFExistingSceneObject(self.scene,@"uiPresentationManager");
        id presenter=MFExistingSceneOneObject(manager,@"createPresenterWithIdentifier:",
            [@"meiflow-existing-" stringByAppendingString:request.requestIdentifier]);
        UIView *view=nil;
        BOOL abi=MFExistingSceneSignature(presenter,@"deactivate",0,"v")!=nil &&
            MFExistingSceneSignature(presenter,@"invalidate",0,"v")!=nil;
        if(!abi || !MFExistingSceneSendVoid(presenter,@"activate")) {
            MFExistingSceneSendVoid(presenter,@"deactivate");MFExistingSceneSendVoid(presenter,@"invalidate");
            [self rollback:MFExistingSceneError(@"The native presenter lifecycle ABI is unavailable.")];return;
        }
        view=MFExistingSceneObject(presenter,@"presentationView");
        MFLiveSystemObjectTrack(presenter,@"existingPresenter");MFLiveSystemObjectTrack(view,@"existingPresentationView");
        if(![view isKindOfClass:UIView.class] || CGRectIsEmpty(view.bounds) ||
            !MFExistingSceneIdentity(self.scene,self.handle,self.process)) {
            MFExistingSceneSendVoid(presenter,@"deactivate");MFExistingSceneSendVoid(presenter,@"invalidate");
            [self rollback:MFExistingSceneError(@"The native presenter returned no exact presentation view.")];return;
        }
        MFSceneSurfaceContainerView *host=[[MFSceneSurfaceContainerView alloc] initWithPresentationView:view];
        host.nativeContentOrientation=(UIInterfaceOrientation)[self.transition.geometry[@"orientation"] integerValue];
        if(!host.orientationNormalizationSupported) {
            [view removeFromSuperview];MFExistingSceneSendVoid(presenter,@"deactivate");MFExistingSceneSendVoid(presenter,@"invalidate");
            [self rollback:MFExistingSceneError(@"The native presentation transform is unsupported.")];return;
        }
        MFExistingHostedSceneSession *session=[MFExistingHostedSceneSession new];
        session.sessionIdentifier=NSUUID.UUID.UUIDString;session.bundleIdentifier=request.bundleIdentifier;
        session.scene=self.scene;session.handle=self.handle;session.process=self.process;
        session.nativeGeometry=self.transition.geometry;session.transition=self.transition;session.hostView=host;
        session.presentationLease=[[MFScenePresentationLease alloc] initWithScene:self.scene presenter:presenter presentationView:view contextIdentifier:0];
        session.phase=MFHostedSceneSessionPhaseReady;
        NSLog(@"[MeiFlow] small-window direct-existing stage=presenter-ready-v288 bundle=%@ scene=%@ nativeGeometry=%@ hostBounds=%@ workspaceActivation=0 shellRevealPending=1",
              request.bundleIdentifier,MFExistingSceneToken(self.scene),session.nativeGeometry,NSStringFromCGRect(host.bounds));
        [self finish:session error:nil];
    };[transition start];
}
- (void)cancelPreparationWithCompletion:(MFHostedSceneSessionCloseCompletion)completion {
    if(!NSThread.isMainThread){dispatch_async(dispatch_get_main_queue(),^{[self cancelPreparationWithCompletion:completion];});return;}
    self.cancelled=YES;
    if(self.preparing){self.cancellationCompletion=completion;return;}
    if(self.preparedSession!=nil){[self.preparedSession closeWithCompletion:completion];return;}
    if(completion)completion(nil);
}
@end
