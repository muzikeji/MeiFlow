#import "MFWorkspaceHandoffTransaction.h"
#import "Runtime/MFLiveObjects.h"

#import <objc/message.h>
#import <objc/runtime.h>
#include <string.h>

#import "MFSmallWindowEnvironment.h"

static NSString *MFHandoffObjectToken(id object) {
    return object == nil ? @"" :
        [NSString stringWithFormat:@"%p", (__bridge void *)object];
}

static Method MFHandoffInstanceMethod(id object, NSString *selectorName) {
    return object == nil || selectorName.length == 0 ? NULL :
        class_getInstanceMethod([object class],
                                NSSelectorFromString(selectorName));
}

static NSString *MFHandoffMethodTypes(Method method) {
    const char *types = method == NULL ? NULL : method_getTypeEncoding(method);
    return types == NULL ? @"" : [NSString stringWithUTF8String:types];
}

static BOOL MFHandoffObjectGetterContract(Method method) {
    if (method == NULL || method_getNumberOfArguments(method) != 2) {
        return NO;
    }
    char *returnType = method_copyReturnType(method);
    BOOL safe = returnType != NULL &&
        (returnType[0] == '@' || returnType[0] == '#');
    free(returnType);
    return safe;
}

static id MFHandoffObjectGetter(id object, NSString *selectorName) {
    Method method = MFHandoffInstanceMethod(object, selectorName);
    if (!MFHandoffObjectGetterContract(method)) {
        return nil;
    }
    @try {
        id (*sendObject)(id, SEL) = (void *)objc_msgSend;
        return sendObject(object, NSSelectorFromString(selectorName));
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

static id MFHandoffClassObjectGetter(Class candidate,
                                     NSString *selectorName,
                                     NSString **typesOut) {
    Method method = candidate == Nil ? NULL : class_getClassMethod(
        candidate, NSSelectorFromString(selectorName));
    if (typesOut != NULL) {
        *typesOut = MFHandoffMethodTypes(method);
    }
    if (!MFHandoffObjectGetterContract(method)) {
        return nil;
    }
    @try {
        id (*sendObject)(id, SEL) = (void *)objc_msgSend;
        return sendObject(candidate, NSSelectorFromString(selectorName));
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

static NSString *MFHandoffStringGetter(id object, NSString *selectorName) {
    id value = MFHandoffObjectGetter(object, selectorName);
    return [value isKindOfClass:NSString.class] ? value : @"";
}

static BOOL MFHandoffBoolGetter(id object,
                                NSString *selectorName,
                                BOOL *valueOut) {
    Method method = MFHandoffInstanceMethod(object, selectorName);
    if (method == NULL || method_getNumberOfArguments(method) != 2) {
        return NO;
    }
    char *returnType = method_copyReturnType(method);
    BOOL safe = returnType != NULL &&
        (returnType[0] == 'B' || returnType[0] == 'c' ||
         returnType[0] == 'C');
    free(returnType);
    if (!safe) {
        return NO;
    }
    @try {
        BOOL (*sendBool)(id, SEL) = (void *)objc_msgSend;
        BOOL value = sendBool(object, NSSelectorFromString(selectorName));
        if (valueOut != NULL) {
            *valueOut = value;
        }
        return YES;
    } @catch (__unused NSException *exception) {
        return NO;
    }
}

static BOOL MFHandoffIntegerGetter(id object,
                                   NSString *selectorName,
                                   NSInteger *valueOut) {
    Method method = MFHandoffInstanceMethod(object, selectorName);
    if (method == NULL || method_getNumberOfArguments(method) != 2) {
        return NO;
    }
    char *returnType = method_copyReturnType(method);
    BOOL safe = returnType != NULL &&
        strchr("qQlLiI", returnType[0]) != NULL;
    free(returnType);
    if (!safe) {
        return NO;
    }
    @try {
        NSInteger (*sendInteger)(id, SEL) = (void *)objc_msgSend;
        NSInteger value = sendInteger(object,
            NSSelectorFromString(selectorName));
        if (valueOut != NULL) {
            *valueOut = value;
        }
        return YES;
    } @catch (__unused NSException *exception) {
        return NO;
    }
}

static NSDictionary<NSString *, id> *MFHandoffOwnershipSnapshot(
    NSString *bundleIdentifier,
    NSString *sceneIdentifier,
    id expectedScene,
    id expectedHandle,
    id expectedClientProcess
) {
    NSString *managerGetterTypes = @"";
    id manager = MFHandoffClassObjectGetter(
        NSClassFromString(@"SBSceneManagerCoordinator"),
        @"mainDisplaySceneManager",
        &managerGetterTypes
    );
    Method handlesMethod = MFHandoffInstanceMethod(
        manager, @"externalApplicationSceneHandles");
    id handles = MFHandoffObjectGetter(
        manager, @"externalApplicationSceneHandles");
    NSString *requiredPrefix = [NSString stringWithFormat:@"sceneID:%@-",
                                                           bundleIdentifier];
    NSUInteger externalHandleCount = 0;
    NSUInteger targetMatchCount = 0;
    id observedHandle = nil;
    id observedScene = nil;
    NSString *observedSceneIdentifier = @"";
    if ([handles conformsToProtocol:@protocol(NSFastEnumeration)]) {
        for (id handle in handles) {
            externalHandleCount += 1;
            id scene = MFHandoffObjectGetter(handle, @"sceneIfExists");
            NSString *identifier = MFHandoffStringGetter(scene,
                                                          @"identifier");
            BOOL exactIdentifier = sceneIdentifier.length > 0 &&
                [identifier isEqualToString:sceneIdentifier];
            BOOL bundleMatch = identifier.length > 0 &&
                [identifier hasPrefix:requiredPrefix];
            if (!exactIdentifier && !bundleMatch) {
                continue;
            }
            targetMatchCount += 1;
            if (observedHandle == nil) {
                observedHandle = handle;
                observedScene = scene;
                observedSceneIdentifier = identifier;
            }
        }
    }
    id observedClientProcess = MFHandoffObjectGetter(observedScene,
                                                     @"clientProcess");
    id settings = MFHandoffObjectGetter(observedScene, @"settings");
    BOOL foreground = NO;
    BOOL backgrounded = YES;
    BOOL processRunning = NO;
    BOOL processForeground = NO;
    NSInteger contentState = -1;
    NSInteger processVisibility = -1;
    BOOL foregroundReadable = MFHandoffBoolGetter(
        settings, @"isForeground", &foreground);
    BOOL backgroundedReadable = MFHandoffBoolGetter(
        settings, @"isBackgrounded", &backgrounded);
    BOOL contentStateReadable = MFHandoffIntegerGetter(
        observedScene, @"contentState", &contentState);
    BOOL processRunningReadable = MFHandoffBoolGetter(
        observedClientProcess, @"isRunning", &processRunning);
    BOOL processForegroundReadable = MFHandoffBoolGetter(
        observedClientProcess, @"isForeground", &processForeground);
    BOOL processVisibilityReadable = MFHandoffIntegerGetter(
        observedClientProcess, @"visibility", &processVisibility);

    NSString *frontmost = MFFrontmostApplicationBundleIdentifier();
    BOOL sameScene = expectedScene != nil && observedScene == expectedScene;
    BOOL sameHandle = expectedHandle != nil && observedHandle == expectedHandle;
    BOOL sameProcess = expectedClientProcess != nil &&
        observedClientProcess == expectedClientProcess;
    BOOL uniqueExpectedOwner = targetMatchCount == 1 && sameScene &&
        sameHandle && sameProcess;
    BOOL frontmostMatches = bundleIdentifier.length > 0 &&
        [frontmost isEqualToString:bundleIdentifier];
    return @{
        @"capturedAt": [NSDate date],
        @"bundleIdentifier": bundleIdentifier ?: @"",
        @"expectedSceneIdentifier": sceneIdentifier ?: @"",
        @"expectedSceneToken": MFHandoffObjectToken(expectedScene),
        @"expectedHandleToken": MFHandoffObjectToken(expectedHandle),
        @"expectedClientProcessToken":
            MFHandoffObjectToken(expectedClientProcess),
        @"mainDisplaySceneManagerClass": manager == nil ? @"" :
            NSStringFromClass([manager class]),
        @"mainDisplaySceneManagerToken": MFHandoffObjectToken(manager),
        @"mainDisplaySceneManagerGetterTypes": managerGetterTypes ?: @"",
        @"externalHandlesGetterTypes": MFHandoffMethodTypes(handlesMethod),
        @"externalHandlesEnumerable": @(
            [handles conformsToProtocol:@protocol(NSFastEnumeration)]),
        @"externalHandleCount": @(externalHandleCount),
        @"externalMatchCount": @(targetMatchCount),
        @"observedSceneIdentifier": observedSceneIdentifier ?: @"",
        @"observedSceneToken": MFHandoffObjectToken(observedScene),
        @"observedHandleToken": MFHandoffObjectToken(observedHandle),
        @"observedClientProcessToken":
            MFHandoffObjectToken(observedClientProcess),
        @"sameScene": @(sameScene),
        @"sameHandle": @(sameHandle),
        @"sameClientProcess": @(sameProcess),
        @"uniqueExpectedOwner": @(uniqueExpectedOwner),
        @"frontmostBundleIdentifier": frontmost ?: @"",
        @"frontmostMatchesTarget": @(frontmostMatches),
        @"foregroundReadable": @(foregroundReadable),
        @"foreground": @(foreground),
        @"backgroundedReadable": @(backgroundedReadable),
        @"backgrounded": @(backgrounded),
        @"contentStateReadable": @(contentStateReadable),
        @"contentState": @(contentState),
        @"processRunningReadable": @(processRunningReadable),
        @"processRunning": @(processRunning),
        @"processForegroundReadable": @(processForegroundReadable),
        @"processForeground": @(processForeground),
        @"processVisibilityReadable": @(processVisibilityReadable),
        @"processVisibility": @(processVisibility),
        @"evidenceComplete": @(foregroundReadable &&
            backgroundedReadable && contentStateReadable &&
            processRunningReadable && processForegroundReadable &&
            processVisibilityReadable && expectedClientProcess != nil),
        @"ownerStateMatches": @(uniqueExpectedOwner &&
            frontmostMatches && foregroundReadable && foreground &&
            backgroundedReadable && !backgrounded &&
            contentStateReadable && contentState == 2 &&
            processRunningReadable && processRunning &&
            processForegroundReadable && processForeground &&
            processVisibilityReadable && processVisibility == 2),
        @"readOnlyObservation": @YES
    };
}

static NSString *MFHandoffDirectionName(MFWorkspaceHandoffDirection direction) {
    return direction == MFWorkspaceHandoffDirectionSmallWindowToFullscreen ?
        @"small-window-to-fullscreen" : @"fullscreen-to-small-window";
}

static NSString *MFHandoffPhaseName(MFWorkspaceHandoffPhase phase) {
    switch (phase) {
        case MFWorkspaceHandoffPhasePrepared: return @"prepared";
        case MFWorkspaceHandoffPhaseRequestIssued: return @"request-issued";
        case MFWorkspaceHandoffPhaseRequestMethodReturned:
            return @"request-method-returned";
        case MFWorkspaceHandoffPhaseOwnerAdopted: return @"owner-adopted";
        case MFWorkspaceHandoffPhaseShellDetached: return @"shell-detached";
        case MFWorkspaceHandoffPhaseCompleted: return @"completed";
        case MFWorkspaceHandoffPhaseRolledBack: return @"rolled-back";
    }
    return @"unknown";
}

@interface MFWorkspaceHandoffTransaction ()
@property (nonatomic, assign) BOOL nativeAnimationPolicyConsumed;
@property (nonatomic, copy) NSDictionary *nativeAnimationPolicyDecision;

@property (nonatomic, copy, readwrite) NSString *handoffIdentifier;
@property (nonatomic, assign, readwrite) NSUInteger generation;
@property (nonatomic, assign, readwrite) MFWorkspaceHandoffDirection direction;
@property (nonatomic, assign, readwrite) MFWorkspaceHandoffPhase phase;
@property (nonatomic, copy, readwrite) NSString *sourceBundleIdentifier;
@property (nonatomic, copy, readwrite) NSString *targetBundleIdentifier;
@property (nonatomic, copy, readwrite) NSString *expectedSceneIdentifier;
@property (nonatomic, copy, readwrite) NSString *expectedSceneToken;
@property (nonatomic, copy, readwrite) NSString *expectedHandleToken;
@property (nonatomic, copy, readwrite) NSString *expectedClientProcessToken;
@property (nonatomic, strong) id expectedScene;
@property (nonatomic, strong) id expectedHandle;
@property (nonatomic, strong) id expectedClientProcess;
@property (nonatomic, copy, readwrite) NSDictionary<NSString *, id>
    *lastOwnershipObservation;
@property (nonatomic, copy) NSDictionary<NSString *, id>
    *baselineOwnershipObservation;
@property (nonatomic, strong) NSDate *startedAt;
@property (nonatomic, strong, nullable) NSDate *requestIssuedAt;
@property (nonatomic, strong, nullable) NSDate *requestMethodReturnedAt;
@property (nonatomic, strong, nullable) NSDate *ownerAdoptedAt;
@property (nonatomic, strong, nullable) NSDate *shellDetachedAt;
@property (nonatomic, strong, nullable) NSDate *finishedAt;
@property (nonatomic, assign) NSUInteger consecutiveOwnerAdoptionSamples;
@property (nonatomic, assign) BOOL workspaceRouteObserved;
@property (nonatomic, copy) NSDictionary<NSString *, id> *lastWorkspaceRoute;
@property (nonatomic, strong, nullable) NSDate *workspaceRouteObservedAt;
@property (nonatomic, assign) BOOL frontDisplayTransitionObserved;
@property (nonatomic, copy) NSString *lastObservedFrontmostBundleIdentifier;
@property (nonatomic, strong, nullable) NSDate *frontDisplayTransitionObservedAt;
@property (nonatomic, copy) NSString *rollbackReason;

@end

@implementation MFWorkspaceHandoffTransaction
MF_LIVE_OBJECTS_TRACK(MFWorkspaceHandoffTransaction)

- (instancetype)initWithGeneration:(NSUInteger)generation
                         direction:(MFWorkspaceHandoffDirection)direction
             sourceBundleIdentifier:(NSString *)sourceBundleIdentifier
             targetBundleIdentifier:(NSString *)targetBundleIdentifier
             expectedSceneIdentifier:(NSString *)expectedSceneIdentifier
                       expectedScene:(id)expectedScene
                      expectedHandle:(id)expectedHandle {
    self = [super init];
    if (self != nil) {
        _handoffIdentifier = NSUUID.UUID.UUIDString;
        _generation = generation;
        _direction = direction;
        _phase = MFWorkspaceHandoffPhasePrepared;
        _sourceBundleIdentifier = [sourceBundleIdentifier copy] ?: @"";
        _targetBundleIdentifier = [targetBundleIdentifier copy] ?: @"";
        _expectedSceneIdentifier = [expectedSceneIdentifier copy] ?: @"";
        _expectedScene = expectedScene;
        _expectedHandle = expectedHandle;
        _expectedClientProcess = MFHandoffObjectGetter(expectedScene,
                                                       @"clientProcess");
        _expectedSceneToken = MFHandoffObjectToken(expectedScene);
        _expectedHandleToken = MFHandoffObjectToken(expectedHandle);
        _expectedClientProcessToken =
            MFHandoffObjectToken(_expectedClientProcess);
        _lastOwnershipObservation = @{};
        _baselineOwnershipObservation = MFHandoffOwnershipSnapshot(
            _targetBundleIdentifier,
            _expectedSceneIdentifier,
            _expectedScene,
            _expectedHandle,
            _expectedClientProcess
        );
        _lastWorkspaceRoute = @{};
        _lastObservedFrontmostBundleIdentifier = @"";
        _startedAt = [NSDate date];
        _rollbackReason = @"";
    }
    return self;
}

- (void)markRequestIssued {
    if (self.phase != MFWorkspaceHandoffPhasePrepared) {
        return;
    }
    self.phase = MFWorkspaceHandoffPhaseRequestIssued;
    self.requestIssuedAt = [NSDate date];
}

- (void)markRequestMethodReturned {
    if (self.phase != MFWorkspaceHandoffPhaseRequestIssued) {
        return;
    }
    self.phase = MFWorkspaceHandoffPhaseRequestMethodReturned;
    self.requestMethodReturnedAt = [NSDate date];
}

- (NSDictionary<NSString *, id> *)prepareNativeFullscreenRequest:(id)request
                                                       metadata:(NSDictionary *)metadata {
    NSMutableDictionary *facts=[@{@"handoffIdentifier":self.handoffIdentifier ?: @"",
        @"generation":@(self.generation),@"policy":@"exact-live-fullscreen-no-second-animation-v352",
        @"applied":@NO,@"setterInvoked":@NO,@"originalRequestPreserved":@YES,
        @"backgroundMutated":@NO,@"sceneMutated":@NO,@"additionalActivationIssued":@NO} mutableCopy];
    NSDictionary *(^finish)(NSString *, BOOL)=^NSDictionary *(NSString *reason, BOOL applied) {
        facts[@"reason"]=reason;facts[@"applied"]=@(applied);
        self.nativeAnimationPolicyDecision=[facts copy];
        return self.nativeAnimationPolicyDecision;
    };
    if (!NSThread.isMainThread || self.direction!=MFWorkspaceHandoffDirectionSmallWindowToFullscreen ||
        (self.phase!=MFWorkspaceHandoffPhaseRequestIssued && self.phase!=MFWorkspaceHandoffPhaseRequestMethodReturned))
        return finish(@"not-current-issued-fullscreen",NO);
    if (self.nativeAnimationPolicyConsumed) {
        facts[@"previousDecision"]=self.nativeAnimationPolicyDecision ?: @{};
        facts[@"reason"]=@"already-consumed";
        return [facts copy];
    }
    NSTimeInterval age=self.requestIssuedAt ? -self.requestIssuedAt.timeIntervalSinceNow : -1;
    if (age<0 || age>=15.0) return finish(@"request-expired-or-unissued",NO);
    if (![metadata[@"source"] isEqual:@"com.apple.springboard"] ||
        ![metadata[@"target"] isEqual:self.targetBundleIdentifier] ||
        ![metadata[@"actionCount"] isKindOfClass:NSNumber.class] ||
        [metadata[@"actionCount"] unsignedIntegerValue]!=0 ||
        ![metadata[@"scheme"] isKindOfClass:NSString.class] || [metadata[@"scheme"] length]!=0)
        return finish(@"not-owned-plain-activation",NO);
    id context=MFHandoffObjectGetter(request,@"applicationContext");
    Class contextClass=NSClassFromString(@"SBWorkspaceApplicationSceneTransitionContext");
    if (contextClass==Nil || ![context isKindOfClass:contextClass])
        return finish(@"native-context-unavailable",NO);
    id entities=MFHandoffObjectGetter(context,@"applicationSceneEntities");
    if ([entities isKindOfClass:NSSet.class]) entities=[entities allObjects];
    if (![entities isKindOfClass:NSArray.class] || [entities count]!=1)
        return finish(@"ambiguous-native-entities",NO);
    id entity=[entities firstObject];
    id handle=MFHandoffObjectGetter(entity,@"sceneHandle");
    id scene=MFHandoffObjectGetter(handle,@"sceneIfExists");
    id process=MFHandoffObjectGetter(scene,@"clientProcess");
    NSString *bundle=MFHandoffStringGetter(MFHandoffObjectGetter(entity,@"application"),@"bundleIdentifier");
    if (scene==nil || process==nil || scene!=self.expectedScene || handle!=self.expectedHandle ||
        process!=self.expectedClientProcess || ![bundle isEqual:self.targetBundleIdentifier] ||
        ![MFHandoffStringGetter(scene,@"identifier") isEqual:self.expectedSceneIdentifier])
        return finish(@"native-scene-handle-process-mismatch",NO);
    id actions=MFHandoffObjectGetter(entity,@"actions");
    if (actions!=nil && ((! [actions isKindOfClass:NSArray.class] && ![actions isKindOfClass:NSSet.class]) ||
        [actions count]>0)) return finish(@"native-entity-has-actions",NO);
    BOOL background=YES;
    if (!MFHandoffBoolGetter(context,@"isBackground",&background) || background)
        return finish(@"not-foreground-activation",NO);
    NSString *getter=@"isAnimationDisabled";
    BOOL before=NO;
    if (!MFHandoffBoolGetter(context,getter,&before)) {
        getter=@"animationDisabled";
        if (!MFHandoffBoolGetter(context,getter,&before)) return finish(@"animation-readback-unavailable",NO);
    }
    Method setter=MFHandoffInstanceMethod(context,@"setAnimationDisabled:");
    NSMethodSignature *signature=setter ? [NSMethodSignature signatureWithObjCTypes:method_getTypeEncoding(setter)] : nil;
    if (signature==nil || signature.numberOfArguments!=3 || strcmp(signature.methodReturnType,"v")!=0 ||
        (strcmp([signature getArgumentTypeAtIndex:2],"B")!=0 && strcmp([signature getArgumentTypeAtIndex:2],"c")!=0))
        return finish(@"animation-setter-abi-unavailable",NO);
    facts[@"context"]=MFHandoffObjectToken(context);facts[@"scene"]=MFHandoffObjectToken(scene);
    facts[@"handle"]=MFHandoffObjectToken(handle);facts[@"process"]=MFHandoffObjectToken(process);
    facts[@"beforeDisabled"]=@(before);facts[@"readbackGetter"]=getter;
    // Consume before the native setter can reenter the execution hook. A
    // duplicate request may still execute normally but cannot mutate twice.
    self.nativeAnimationPolicyConsumed=YES;
    @try {
        if (!before) {
            facts[@"setterInvoked"]=@YES;
            ((void(*)(id,SEL,BOOL))objc_msgSend)(context,NSSelectorFromString(@"setAnimationDisabled:"),YES);
        }
        BOOL after=NO;
        BOOL readable=MFHandoffBoolGetter(context,getter,&after);
        facts[@"afterDisabled"]=@(after);facts[@"readbackSucceeded"]=@(readable);
        return finish(readable&&after ? (before?@"already-disabled":@"disabled-exact-request") : @"readback-not-confirmed",readable&&after);
    } @catch (NSException *exception) {
        facts[@"exception"]=exception.name ?: @"";
        return finish(@"native-setter-exception",NO);
    }
}

- (BOOL)observeWorkspaceRoute:(NSDictionary<NSString *, id> *)route {
    if (![route isKindOfClass:NSDictionary.class] ||
        self.phase == MFWorkspaceHandoffPhaseCompleted ||
        self.phase == MFWorkspaceHandoffPhaseRolledBack ||
        self.requestIssuedAt == nil ||
        (self.phase != MFWorkspaceHandoffPhaseRequestIssued &&
         self.phase != MFWorkspaceHandoffPhaseRequestMethodReturned)) {
        return NO;
    }
    NSString *target = [route[@"targetBundleIdentifier"]
        isKindOfClass:NSString.class] ? route[@"targetBundleIdentifier"] : @"";
    NSString *stage = [route[@"stage"] isKindOfClass:NSString.class] ?
        route[@"stage"] : @"";
    // The open request is issued from SpringBoard.  Depending on whether the
    // Flyme underlay is another App or Home, its source field may be the
    // underlay bundle, SpringBoard, the target itself, or absent.  Bind the
    // observation to this transaction by time, exact target and selector
    // stage; source remains diagnostic and is never owner evidence.
    BOOL matches = target.length > 0 &&
        [target isEqualToString:self.targetBundleIdentifier] &&
        [stage hasSuffix:@"will-handle"];
    self.lastWorkspaceRoute = route;
    if (matches) {
        self.workspaceRouteObserved = YES;
        self.workspaceRouteObservedAt = [NSDate date];
    }
    return matches;
}

- (BOOL)observeFrontmostBundleIdentifier:(NSString *)bundleIdentifier {
    if (self.phase == MFWorkspaceHandoffPhaseCompleted ||
        self.phase == MFWorkspaceHandoffPhaseRolledBack ||
        self.requestIssuedAt == nil ||
        (self.phase != MFWorkspaceHandoffPhaseRequestIssued &&
         self.phase != MFWorkspaceHandoffPhaseRequestMethodReturned)) {
        return NO;
    }
    self.lastObservedFrontmostBundleIdentifier = bundleIdentifier ?: @"";
    // `sourceBundleIdentifier` is the Workspace underlay captured by Service,
    // not the floating Scene's foreground lifecycle bit. Empty is the Home
    // underlay and is therefore distinct from the target.
    BOOL baselineWasTarget = self.sourceBundleIdentifier.length > 0 &&
        [self.sourceBundleIdentifier isEqualToString:
            self.targetBundleIdentifier];
    BOOL matches = !baselineWasTarget && bundleIdentifier.length > 0 &&
        [bundleIdentifier isEqualToString:self.targetBundleIdentifier];
    if (matches) {
        self.frontDisplayTransitionObserved = YES;
        self.frontDisplayTransitionObservedAt = [NSDate date];
    }
    return matches;
}

- (BOOL)consumeCurrentOwnershipObservation {
    if (self.phase == MFWorkspaceHandoffPhaseCompleted ||
        self.phase == MFWorkspaceHandoffPhaseRolledBack) {
        return NO;
    }
    NSDictionary<NSString *, id> *snapshot = MFHandoffOwnershipSnapshot(
        self.targetBundleIdentifier,
        self.expectedSceneIdentifier,
        self.expectedScene,
        self.expectedHandle,
        self.expectedClientProcess
    );
    BOOL sourceTransitionRequired =
        self.sourceBundleIdentifier.length == 0 ||
        ![self.sourceBundleIdentifier isEqualToString:
            self.targetBundleIdentifier];
    BOOL candidate = [snapshot[@"ownerStateMatches"] boolValue] &&
        self.workspaceRouteObserved && self.frontDisplayTransitionObserved &&
        sourceTransitionRequired;
    NSMutableDictionary<NSString *, id> *annotated = [snapshot mutableCopy];
    annotated[@"workspaceRouteObserved"] = @(self.workspaceRouteObserved);
    annotated[@"sourceTransitionRequired"] = @(sourceTransitionRequired);
    annotated[@"frontDisplayTransitionObserved"] =
        @(self.frontDisplayTransitionObserved);
    annotated[@"initialFrontmostBundleIdentifier"] =
        self.sourceBundleIdentifier ?: @"";
    annotated[@"routeSourceIsOwnerEvidence"] = @NO;
    annotated[@"ownerAdoptionCandidate"] = @(candidate);
    self.lastOwnershipObservation = [annotated copy];
    if (candidate) {
        self.consecutiveOwnerAdoptionSamples += 1;
    } else {
        self.consecutiveOwnerAdoptionSamples = 0;
    }
    if (self.consecutiveOwnerAdoptionSamples < 2) {
        return NO;
    }
    self.phase = MFWorkspaceHandoffPhaseOwnerAdopted;
    self.ownerAdoptedAt = [NSDate date];
    return YES;
}

- (void)deferOwnerAdoptionUntilSurfaceReady {
    if (self.phase != MFWorkspaceHandoffPhaseOwnerAdopted) {
        return;
    }
    // Keep the issued Workspace request and route observations, but reopen the
    // observation phase so a later poll can require a visible target surface.
    self.phase = MFWorkspaceHandoffPhaseRequestMethodReturned;
    self.consecutiveOwnerAdoptionSamples = 0;
    self.ownerAdoptedAt = nil;
}

- (void)markShellDetached {
    if (self.phase != MFWorkspaceHandoffPhaseOwnerAdopted) {
        return;
    }
    self.phase = MFWorkspaceHandoffPhaseShellDetached;
    self.shellDetachedAt = [NSDate date];
}

- (void)markCompleted {
    if (self.phase != MFWorkspaceHandoffPhaseShellDetached) {
        return;
    }
    self.phase = MFWorkspaceHandoffPhaseCompleted;
    self.finishedAt = [NSDate date];
}

- (void)markRolledBackWithReason:(NSString *)reason {
    if (self.phase == MFWorkspaceHandoffPhaseCompleted) {
        return;
    }
    self.phase = MFWorkspaceHandoffPhaseRolledBack;
    self.rollbackReason = reason ?: @"unknown";
    self.finishedAt = [NSDate date];
}

- (NSDictionary<NSString *, id> *)diagnosticSnapshot {
    NSMutableDictionary<NSString *, id> *snapshot = [@{
        @"handoffIdentifier": self.handoffIdentifier ?: @"",
        @"generation": @(self.generation),
        @"direction": MFHandoffDirectionName(self.direction),
        @"phase": MFHandoffPhaseName(self.phase),
        @"sourceBundleIdentifier": self.sourceBundleIdentifier ?: @"",
        @"targetBundleIdentifier": self.targetBundleIdentifier ?: @"",
        @"expectedSceneIdentifier": self.expectedSceneIdentifier ?: @"",
        @"expectedSceneToken": self.expectedSceneToken ?: @"",
        @"expectedHandleToken": self.expectedHandleToken ?: @"",
        @"expectedClientProcessToken":
            self.expectedClientProcessToken ?: @"",
        @"consecutiveOwnerAdoptionSamples":
            @(self.consecutiveOwnerAdoptionSamples),
        @"startedAt": self.startedAt ?: [NSDate date],
        @"lastOwnershipObservation":
            self.lastOwnershipObservation ?: @{},
        @"baselineOwnershipObservation":
            self.baselineOwnershipObservation ?: @{},
        @"workspaceRouteObserved": @(self.workspaceRouteObserved),
        @"observationsMustFollowRequestIssued": @YES,
        @"lastWorkspaceRoute": self.lastWorkspaceRoute ?: @{},
        @"frontDisplayTransitionObserved":
            @(self.frontDisplayTransitionObserved),
        @"lastObservedFrontmostBundleIdentifier":
            self.lastObservedFrontmostBundleIdentifier ?: @"",
        @"rollbackReason": self.rollbackReason ?: @"",
        @"methodReturnIsCompletion": @NO,
        @"requiresAuthoritativeOwnerObservation": @YES
    } mutableCopy];
    snapshot[@"nativeAnimationPolicy"]=self.nativeAnimationPolicyDecision ?: @{@"applied":@NO,@"reason":@"not-observed"};
    for (NSArray *pair in @[
        @[@"requestIssuedAt", self.requestIssuedAt ?: NSNull.null],
        @[@"requestMethodReturnedAt",
          self.requestMethodReturnedAt ?: NSNull.null],
        @[@"workspaceRouteObservedAt",
          self.workspaceRouteObservedAt ?: NSNull.null],
        @[@"frontDisplayTransitionObservedAt",
          self.frontDisplayTransitionObservedAt ?: NSNull.null],
        @[@"ownerAdoptedAt", self.ownerAdoptedAt ?: NSNull.null],
        @[@"shellDetachedAt", self.shellDetachedAt ?: NSNull.null],
        @[@"finishedAt", self.finishedAt ?: NSNull.null]
    ]) {
        if (pair[1] != NSNull.null) {
            snapshot[pair[0]] = pair[1];
        }
    }
    return [snapshot copy];
}

@end
