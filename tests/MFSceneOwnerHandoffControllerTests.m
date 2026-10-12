#import <Foundation/Foundation.h>
#import <objc/message.h>
#import <objc/runtime.h>

#import "../SmallWindow/Scene/MFSceneOwnerHandoffController.h"
#import "../SmallWindow/Scene/MFSceneTaskLifecycleBridge.h"

NSNotificationName const
    MFSystemMainTransitionPrepareDidObserveNotification =
        @"MFSystemMainTransitionPrepareDidObserveNotification";

static void MFTestSetter(id receiver, SEL selector, id value) {
    (void)receiver;
    (void)selector;
    (void)value;
}

static id MFTestNilGetter(id receiver, SEL selector) {
    (void)receiver;
    (void)selector;
    return nil;
}

void MSHookMessageEx(Class ownerClass,
                     SEL selector,
                     IMP replacement,
                     IMP *originalOut) {
    Method method = class_getInstanceMethod(ownerClass, selector);
    assert(method != NULL);
    IMP original = method_getImplementation(method);
    if (originalOut != NULL) {
        *originalOut = original;
    }
    method_setImplementation(method, replacement);
}

@implementation MFSceneTaskLifecycleBridge

+ (instancetype)sharedBridge {
    static MFSceneTaskLifecycleBridge *bridge = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        bridge = [MFSceneTaskLifecycleBridge new];
    });
    return bridge;
}

- (void)installLifecycleHooks {}
- (void)ensureSwitcherDescriptionHookForTrigger:
        (__unused NSString *)trigger {}
- (void)beginProtectingSession:
        (__unused id<MFHostedSceneSession>)session {}
- (void)stopProtectingSession:
        (__unused id<MFHostedSceneSession>)session {}
- (NSString *)beginProtectingSceneObject:(__unused id)scene
                         sceneIdentifier:(__unused NSString *)sceneIdentifier
                                  reason:(__unused NSString *)reason {
    return NSUUID.UUID.UUIDString;
}
- (BOOL)stopProtectingSceneLeaseToken:(__unused NSString *)token
                               reason:(__unused NSString *)reason {
    return YES;
}
- (NSDictionary<NSString *, id> *)
    refreshProtectedSessionSnapshotsForTrigger:
        (__unused NSString *)trigger {
    return @{};
}
- (NSDictionary<NSString *, id> *)persistSwitcherTaskForSession:
        (__unused id<MFHostedSceneSession>)session
                                                 reason:
        (__unused NSString *)reason {
    return @{};
}
- (NSDictionary<NSString *, id> *)persistSwitcherTaskForSession:
        (__unused id<MFHostedSceneSession>)session
                                                 reason:
        (__unused NSString *)reason
                                                 policy:
        (__unused MFSceneTaskPersistencePolicy)policy {
    return @{};
}
- (NSDictionary<NSString *, id> *)diagnosticSnapshot {
    return @{};
}

@end

static Method MFTestMethodWithTypes(const char *types) {
    static NSUInteger counter = 0;
    NSString *className = [NSString stringWithFormat:
        @"MFPresenterOwnerContract%lu", (unsigned long)++counter];
    Class candidate = objc_allocateClassPair(
        NSObject.class, className.UTF8String, 0);
    assert(candidate != Nil);
    SEL selector = NSSelectorFromString(@"setCandidate:");
    BOOL added = class_addMethod(candidate, selector,
                                 (IMP)MFTestSetter, types);
    assert(added);
    objc_registerClassPair(candidate);
    return class_getInstanceMethod(candidate, selector);
}

static Method MFTestGetterMethodWithTypes(const char *types) {
    static NSUInteger counter = 0;
    NSString *className = [NSString stringWithFormat:
        @"MFPresenterOwnerGetterContract%lu", (unsigned long)++counter];
    Class candidate = objc_allocateClassPair(
        NSObject.class, className.UTF8String, 0);
    assert(candidate != Nil);
    SEL selector = NSSelectorFromString(@"candidate");
    BOOL added = class_addMethod(candidate, selector,
                                 (IMP)MFTestSetter, types);
    assert(added);
    objc_registerClassPair(candidate);
    return class_getInstanceMethod(candidate, selector);
}

static void MFRegisterRejectedPresenterOwnerClasses(void) {
    Class badSetterClass = objc_allocateClassPair(
        NSObject.class, "MFTestRejectedPresenterOwnerSetterABI", 0);
    assert(badSetterClass != Nil);
    assert(class_addMethod(
        badSetterClass,
        NSSelectorFromString(@"_setActivePrioritizedPresenter:"),
        (IMP)MFTestSetter,
        "v@:@"
    ));
    assert(class_addMethod(
        badSetterClass,
        NSSelectorFromString(@"_activePrioritizedPresenter"),
        (IMP)MFTestNilGetter,
        "@16@0:8"
    ));
    objc_registerClassPair(badSetterClass);

    Class badGetterClass = objc_allocateClassPair(
        NSObject.class, "MFTestRejectedPresenterOwnerGetterABI", 0);
    assert(badGetterClass != Nil);
    assert(class_addMethod(
        badGetterClass,
        NSSelectorFromString(@"_setActivePrioritizedPresenter:"),
        (IMP)MFTestSetter,
        "v24@0:8@16"
    ));
    assert(class_addMethod(
        badGetterClass,
        NSSelectorFromString(@"_activePrioritizedPresenter"),
        (IMP)MFTestNilGetter,
        "@@:"
    ));
    objc_registerClassPair(badGetterClass);
}

@interface MFTestScene : NSObject
@end

@implementation MFTestScene
@end

@interface MFTestPresenter : NSObject
@property (nonatomic, copy) NSString *identifier;
@property (nonatomic, strong) MFTestScene *scene;
@end

@implementation MFTestPresenter
@end

@interface _UIScenePresenterOwner : NSObject
@property (nonatomic, strong) id activePresenter;
@property (nonatomic, strong) MFTestScene *scene;
@property (nonatomic, assign) NSUInteger nativeSetterCount;
- (id)_activePrioritizedPresenter;
- (void)_setActivePrioritizedPresenter:(id)presenter;
@end

@implementation _UIScenePresenterOwner

- (id)_activePrioritizedPresenter {
    return self.activePresenter;
}

- (void)_setActivePrioritizedPresenter:(id)presenter {
    self.nativeSetterCount += 1;
    self.activePresenter = presenter;
}

@end

@interface MFTestDirectPresenterOwner : _UIScenePresenterOwner
@property (nonatomic, assign) NSUInteger directSetterCount;
@end

@implementation MFTestDirectPresenterOwner

- (void)_setActivePrioritizedPresenter:(id)presenter {
    self.directSetterCount += 1;
    self.activePresenter = presenter;
}

@end


@interface MFTestSuperCallingPresenterOwner : _UIScenePresenterOwner
@property (nonatomic, assign) NSUInteger overrideSetterCount;
@end

@implementation MFTestSuperCallingPresenterOwner

- (void)_setActivePrioritizedPresenter:(id)presenter {
    self.overrideSetterCount += 1;
    [super _setActivePrioritizedPresenter:presenter];
}

@end


// This intentionally does not inherit from `_UIScenePresenterOwner`.  It
// models the runtime evidence in which a private forwarding implementation
// cannot be assumed to belong to the known hierarchy.  The observer may hook
// it only because both private selector ABIs match exactly.
@interface MFTestForwardingPresentationScene : NSObject
@property (nonatomic, strong) id activePresenter;
@property (nonatomic, strong) MFTestScene *scene;
@property (nonatomic, assign) NSUInteger nativeSetterCount;
- (id)_activePrioritizedPresenter;
- (void)_setActivePrioritizedPresenter:(id)presenter;
@end

@implementation MFTestForwardingPresentationScene

- (id)_activePrioritizedPresenter {
    return self.activePresenter;
}

- (void)_setActivePrioritizedPresenter:(id)presenter {
    self.nativeSetterCount += 1;
    self.activePresenter = presenter;
}

@end


// Matches the verified device runtime contract: the exact setter exists but
// `_activePrioritizedPresenter` does not.
@interface MFTestSetterOnlyPresenterOwner : NSObject
@property (nonatomic, strong) id activePresenter;
@property (nonatomic, strong) MFTestScene *scene;
@property (nonatomic, assign) NSUInteger nativeSetterCount;
- (void)_setActivePrioritizedPresenter:(id)presenter;
@end

@implementation MFTestSetterOnlyPresenterOwner

- (void)_setActivePrioritizedPresenter:(id)presenter {
    self.nativeSetterCount += 1;
    self.activePresenter = presenter;
}

@end


static NSDictionary<NSString *, id> *MFTestHookTargetDiagnostics(
        NSDictionary<NSString *, id> *snapshot,
        Class targetClass) {
    NSString *className = NSStringFromClass(targetClass);
    for (NSDictionary<NSString *, id> *entry in
            snapshot[@"hookTargetDiagnostics"]) {
        if ([entry[@"className"] isEqualToString:className]) {
            return entry;
        }
    }
    return nil;
}


static void MFTestStrictSetterContract(void) {
    assert(MFSceneOwnerHandoffSetterContractForTesting(
        MFTestMethodWithTypes("v24@0:8@16")));
    assert(!MFSceneOwnerHandoffSetterContractForTesting(
        MFTestMethodWithTypes("v@:@")));
    assert(!MFSceneOwnerHandoffSetterContractForTesting(
        MFTestMethodWithTypes("@24@0:8@16")));
    assert(!MFSceneOwnerHandoffSetterContractForTesting(
        MFTestMethodWithTypes("v24@0:8q16")));
    assert(!MFSceneOwnerHandoffSetterContractForTesting(
        MFTestMethodWithTypes("v32@0:8@16@24")));
    assert(!MFSceneOwnerHandoffSetterContractForTesting(NULL));
}

static void MFTestStrictActiveGetterContract(void) {
    assert(MFSceneOwnerHandoffActiveGetterContractForTesting(
        MFTestGetterMethodWithTypes("@16@0:8")));
    assert(!MFSceneOwnerHandoffActiveGetterContractForTesting(
        MFTestGetterMethodWithTypes("@@:")));
    assert(!MFSceneOwnerHandoffActiveGetterContractForTesting(
        MFTestGetterMethodWithTypes("v16@0:8")));
    assert(!MFSceneOwnerHandoffActiveGetterContractForTesting(
        MFTestGetterMethodWithTypes("@24@0:8@16")));
    assert(!MFSceneOwnerHandoffActiveGetterContractForTesting(NULL));
}

static void MFSpinMainRunLoopUntil(BOOL *done) {
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:2.0];
    while (!*done && [deadline timeIntervalSinceNow] > 0.0) {
        [[NSRunLoop mainRunLoop]
            runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
    }
    assert(*done);
}

static void MFTestHookAndObservationContract(void) {
    MFRegisterRejectedPresenterOwnerClasses();
    MFSceneOwnerHandoffController *observer =
        [MFSceneOwnerHandoffController sharedController];
    [observer installHook];
    NSDictionary<NSString *, id> *installDiagnostics =
        [observer diagnosticSnapshot];
    assert([installDiagnostics[@"hookInstalled"] boolValue]);
    assert([installDiagnostics[@"observedMethodTypes"]
        isEqualToString:@"v24@0:8@16"]);
    assert([installDiagnostics[@"expectedMethodTypes"]
        isEqualToString:@"v24@0:8@16"]);
    assert([installDiagnostics[@"contractDetails"][@"fullTypesMatch"]
        boolValue]);
    assert([installDiagnostics[@"hookedTargetCount"] unsignedIntegerValue] >=
        6);
    assert([installDiagnostics[@"authoritativeSetterShadowTargetCount"]
        unsignedIntegerValue] == 1);
    assert([installDiagnostics[@"diagnosticOnlyHookedTargetCount"]
        unsignedIntegerValue] + 1 ==
        [installDiagnostics[@"hookedTargetCount"] unsignedIntegerValue]);
    assert([installDiagnostics[@"authoritativeTakeoverEvidenceAvailable"]
        boolValue]);
    assert([installDiagnostics[@"observationMode"]
        isEqualToString:@"setter-shadow"]);
    assert([installDiagnostics[@"postInstallVerifiedTargetCount"]
        unsignedIntegerValue] ==
        [installDiagnostics[@"hookedTargetCount"] unsignedIntegerValue]);
    assert([installDiagnostics[@"hookTargetDiagnosticsLimit"]
        unsignedIntegerValue] == 64);
    NSDictionary<NSString *, id> *baseTarget =
        MFTestHookTargetDiagnostics(
            installDiagnostics, _UIScenePresenterOwner.class);
    NSDictionary<NSString *, id> *directTarget =
        MFTestHookTargetDiagnostics(
            installDiagnostics, MFTestDirectPresenterOwner.class);
    NSDictionary<NSString *, id> *superCallingTarget =
        MFTestHookTargetDiagnostics(
            installDiagnostics, MFTestSuperCallingPresenterOwner.class);
    NSDictionary<NSString *, id> *fallbackTarget =
        MFTestHookTargetDiagnostics(
            installDiagnostics, MFTestForwardingPresentationScene.class);
    NSDictionary<NSString *, id> *badSetterTarget =
        MFTestHookTargetDiagnostics(
            installDiagnostics,
            objc_getClass("MFTestRejectedPresenterOwnerSetterABI"));
    NSDictionary<NSString *, id> *badGetterTarget =
        MFTestHookTargetDiagnostics(
            installDiagnostics,
            objc_getClass("MFTestRejectedPresenterOwnerGetterABI"));
    NSDictionary<NSString *, id> *setterOnlyTarget =
        MFTestHookTargetDiagnostics(
            installDiagnostics, MFTestSetterOnlyPresenterOwner.class);
    assert([baseTarget[@"disposition"]
        isEqualToString:@"hooked-setter-shadow"]);
    assert([baseTarget[@"authoritativeForTakeover"] boolValue]);
    assert([baseTarget[@"ownerRelationship"]
        isEqualToString:@"owner-base"]);
    assert([directTarget[@"disposition"]
        isEqualToString:@"hooked-setter-shadow-diagnostic"]);
    assert([directTarget[@"ownerRelationship"]
        isEqualToString:@"owner-subclass"]);
    assert([directTarget[@"activeGetterImplementation"]
        isEqualToString:@"inherited"]);
    assert([superCallingTarget[@"disposition"]
        isEqualToString:@"hooked-setter-shadow-diagnostic"]);
    assert([fallbackTarget[@"disposition"]
        isEqualToString:@"hooked-setter-shadow-diagnostic"]);
    assert([fallbackTarget[@"ownerRelationship"]
        isEqualToString:@"exact-selector-contract-fallback"]);
    assert([fallbackTarget[@"activeGetterImplementation"]
        isEqualToString:@"direct"]);
    assert([badSetterTarget[@"disposition"]
        isEqualToString:@"rejected-setter-abi"]);
    assert([badGetterTarget[@"disposition"]
        isEqualToString:@"hooked-setter-shadow-diagnostic"]);
    assert(![badGetterTarget[@"activeGetterContractValid"] boolValue]);
    assert([setterOnlyTarget[@"disposition"]
        isEqualToString:@"hooked-setter-shadow-diagnostic"]);
    assert([setterOnlyTarget[@"activeGetterImplementation"]
        isEqualToString:@"missing"]);
    assert(![setterOnlyTarget[@"activeGetterContractValid"] boolValue]);
    assert([installDiagnostics[@"rejectedTargetCount"]
        unsignedIntegerValue] >= 1);

    _UIScenePresenterOwner *owner = [_UIScenePresenterOwner new];
    MFTestScene *scene = [MFTestScene new];
    MFTestPresenter *presenter = [MFTestPresenter new];
    presenter.identifier = @"presenter-A";
    presenter.scene = scene;
    owner.scene = scene;

    __block NSUInteger callbackCount = 0;
    __block NSDictionary<NSString *, id> *lastEvent = nil;
    observer.observerBlock = ^(NSDictionary<NSString *, id> *event) {
        callbackCount += 1;
        lastEvent = event;
        assert(NSThread.isMainThread);
        assert(owner.nativeSetterCount == 1);
        assert(owner.activePresenter == presenter);
        assert(event[@"ownerObject"] == owner);
        assert(event[@"oldPresenterObject"] == NSNull.null);
        assert(event[@"newPresenterObject"] == presenter);
        assert(event[@"currentPresenterObject"] == NSNull.null);
        assert(event[@"shadowPreviousPresenterObject"] == NSNull.null);
        assert(event[@"shadowNewPresenterObject"] == presenter);
        assert(![event[@"shadowKnownBefore"] boolValue]);
        assert([event[@"shadowSequence"] unsignedIntegerValue] == 1);
        assert([event[@"observationMode"]
            isEqualToString:@"setter-shadow-diagnostic"]);
        assert(![event[@"authoritativeForTakeover"] boolValue]);
        assert(![event[@"mutationEligible"] boolValue]);
        assert(event[@"shadowCapabilityObject"] == NSNull.null);
        assert(event[@"shadowOwnerEpochObject"] != NSNull.null);
        assert([event[@"actualReceiverRuntimeClass"]
            isEqualToString:NSStringFromClass([owner class])]);
        assert([event[@"prioritizedGetterTypes"]
            isEqualToString:@"@16@0:8"]);
        assert([event[@"runtimeActiveGetterContractValid"] boolValue]);
        assert(![event[@"prioritizedGetterAvailable"] boolValue]);
        assert(![event[@"oldPresenterGetterSucceeded"] boolValue]);
        assert(![event[@"currentPresenterGetterSucceeded"] boolValue]);
        assert(![event[@"postCurrentMatchesArgument"] boolValue]);
        assert([event[@"setterRanOnMainThread"] boolValue]);
        assert(event[@"sceneObject"] == scene);
        assert(event[@"ownerSceneObject"] == scene);
        assert([event[@"capturedAt"] isKindOfClass:NSDate.class]);
        assert([event[@"selector"] isEqualToString:
            @"_setActivePrioritizedPresenter:"]);
        assert([event[@"methodTypes"] isEqualToString:@"v24@0:8@16"]);
        assert([event[@"newPresenterIdentifier"]
            isEqualToString:@"presenter-A"]);
        assert([event[@"newPresenterToken"] length] > 0);
        assert([event[@"ownerToken"] length] > 0);
        assert([event[@"sceneToken"] length] > 0);
        assert([event[@"ownerSceneToken"] length] > 0);
        assert([event[@"ownerSceneGetterTypes"] length] > 0);
        assert([event[@"originalReturned"] boolValue]);
        assert([event[@"observerOnly"] boolValue]);
        assert(![event[@"argumentsMutated"] boolValue]);
        assert(![event[@"ownerStateMutated"] boolValue]);
        assert(![event[@"workspaceClassificationPerformed"] boolValue]);
    };
    [owner _setActivePrioritizedPresenter:presenter];
    assert(callbackCount == 1);
    assert(![observer consumeAuthoritativeShadowObservation:lastEvent]);

    __block BOOL backgroundObservationDelivered = NO;
    observer.observerBlock = ^(NSDictionary<NSString *, id> *event) {
        assert(NSThread.isMainThread);
        assert(![event[@"setterRanOnMainThread"] boolValue]);
        assert(event[@"ownerObject"] == owner);
        assert(event[@"oldPresenterObject"] == NSNull.null);
        assert(event[@"newPresenterObject"] == presenter);
        assert(event[@"currentPresenterObject"] == NSNull.null);
        assert(event[@"shadowPreviousPresenterObject"] == presenter);
        assert(event[@"shadowNewPresenterObject"] == presenter);
        assert([event[@"shadowKnownBefore"] boolValue]);
        assert([event[@"shadowSequence"] unsignedIntegerValue] == 2);
        assert(![event[@"authoritativeForTakeover"] boolValue]);
        assert(event[@"shadowCapabilityObject"] == NSNull.null);
        assert(event[@"sceneObject"] == scene);
        assert(event[@"ownerSceneObject"] == scene);
        backgroundObservationDelivered = YES;
    };
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_DEFAULT, 0), ^{
        [owner _setActivePrioritizedPresenter:presenter];
    });
    MFSpinMainRunLoopUntil(&backgroundObservationDelivered);
    assert(owner.nativeSetterCount == 2);

    MFTestPresenter *replacementPresenter = [MFTestPresenter new];
    replacementPresenter.identifier = @"presenter-B";
    replacementPresenter.scene = scene;
    __block BOOL reseedObserved = NO;
    observer.observerBlock = ^(NSDictionary<NSString *, id> *event) {
        assert(NSThread.isMainThread);
        assert(event[@"ownerObject"] == owner);
        assert(event[@"oldPresenterObject"] == NSNull.null);
        assert(event[@"newPresenterObject"] == replacementPresenter);
        assert(event[@"currentPresenterObject"] == NSNull.null);
        assert(event[@"shadowPreviousPresenterObject"] == NSNull.null);
        assert(event[@"shadowNewPresenterObject"] == replacementPresenter);
        assert(![event[@"shadowKnownBefore"] boolValue]);
        assert([event[@"shadowSequence"] unsignedIntegerValue] == 3);
        assert(![event[@"authoritativeForTakeover"] boolValue]);
        assert(![event[@"oldPresenterGetterSucceeded"] boolValue]);
        assert(![event[@"currentPresenterGetterSucceeded"] boolValue]);
        assert(![event[@"postCurrentMatchesArgument"] boolValue]);
        assert([event[@"setterRanOnMainThread"] boolValue]);
        assert([event[@"oldPresenterToken"] length] == 0);
        assert(event[@"sceneObject"] == scene);
        reseedObserved = YES;
    };
    [owner _setActivePrioritizedPresenter:replacementPresenter];
    assert(owner.nativeSetterCount == 3);
    assert(owner.activePresenter == replacementPresenter);
    assert(reseedObserved);

    // A clean repeated assignment preserves the trusted chain but never
    // authorizes mutation.  The following distinct transition issues exactly
    // one capability without fabricating getter evidence.
    __block BOOL repeatedObserved = NO;
    observer.observerBlock = ^(NSDictionary<NSString *, id> *event) {
        repeatedObserved = YES;
        assert([event[@"shadowKnownBefore"] boolValue]);
        assert([event[@"shadowContinuityValidBefore"] boolValue]);
        assert(event[@"shadowPreviousPresenterObject"] ==
            replacementPresenter);
        assert(event[@"shadowNewPresenterObject"] ==
            replacementPresenter);
        assert(![event[@"shadowAuthorityCandidate"] boolValue]);
        assert(event[@"shadowCapabilityObject"] == NSNull.null);
    };
    [owner _setActivePrioritizedPresenter:replacementPresenter];
    assert(repeatedObserved);

    MFTestPresenter *nativePresenter = [MFTestPresenter new];
    nativePresenter.identifier =
        @"SBDeviceApplicationSceneViewController:test-SBApplicationSceneView:test-1";
    nativePresenter.scene = scene;
    __block NSDictionary<NSString *, id> *capabilityEvent = nil;
    observer.observerBlock = ^(NSDictionary<NSString *, id> *event) {
        capabilityEvent = event;
        assert([event[@"observationMode"]
            isEqualToString:@"setter-shadow-v1"]);
        assert([event[@"authoritativeForTakeover"] boolValue]);
        assert([event[@"mutationEligible"] boolValue]);
        assert([event[@"shadowAuthorityCandidate"] boolValue]);
        assert(event[@"shadowPreviousPresenterObject"] ==
            replacementPresenter);
        assert(event[@"shadowNewPresenterObject"] == nativePresenter);
        assert(event[@"shadowPreviousPresenterSceneObject"] == scene);
        assert(event[@"sceneObject"] == scene);
        assert(event[@"ownerSceneObject"] == scene);
        assert(event[@"shadowCapabilityObject"] != NSNull.null);
        assert(event[@"shadowOwnerEpochObject"] != NSNull.null);
        assert([event[@"shadowCapabilitySequence"] unsignedIntegerValue] ==
            [event[@"shadowSequence"] unsignedIntegerValue]);
        assert(event[@"shadowHookTargetClassObject"] ==
            _UIScenePresenterOwner.class);
        assert(event[@"oldPresenterObject"] == NSNull.null);
        assert(event[@"currentPresenterObject"] == NSNull.null);
        assert(![event[@"prioritizedGetterAvailable"] boolValue]);
        assert(![event[@"oldPresenterGetterSucceeded"] boolValue]);
        assert(![event[@"currentPresenterGetterSucceeded"] boolValue]);
        assert(![event[@"postCurrentMatchesArgument"] boolValue]);
        assert([event[@"handoffRelevant"] boolValue]);
        assert([event[@"handoffEvidenceVersion"] unsignedIntegerValue] ==
            148);
        assert([event[@"newPresenterEvidence"]
            [@"relevantApplicationPresenter"] boolValue]);
    };
    [owner _setActivePrioritizedPresenter:nativePresenter];
    assert(capabilityEvent != nil);
    NSMutableDictionary<NSString *, id> *forgedSequenceEvent =
        [capabilityEvent mutableCopy];
    forgedSequenceEvent[@"shadowCapabilitySequence"] = @1;
    assert(![observer consumeAuthoritativeShadowObservation:
        forgedSequenceEvent]);
    assert([observer consumeAuthoritativeShadowObservation:capabilityEvent]);
    assert(![observer consumeAuthoritativeShadowObservation:capabilityEvent]);

    // A second receiver always starts from a seed and cannot reuse the first
    // receiver's epoch/capability.
    _UIScenePresenterOwner *secondOwner = [_UIScenePresenterOwner new];
    secondOwner.scene = scene;
    __block NSDictionary<NSString *, id> *secondOwnerSeed = nil;
    observer.observerBlock = ^(NSDictionary<NSString *, id> *event) {
        secondOwnerSeed = event;
    };
    [secondOwner _setActivePrioritizedPresenter:presenter];
    assert([secondOwnerSeed[@"shadowSequence"] unsignedIntegerValue] == 1);
    assert(![secondOwnerSeed[@"shadowAuthorityCandidate"] boolValue]);
    assert(![secondOwnerSeed[@"shadowOwnerEpochToken"] isEqualToString:
        capabilityEvent[@"shadowOwnerEpochToken"]]);

    // Nil breaks continuity; the next clean assignment is a seed.  A Scene
    // mismatch also invalidates an unconsumed capability, so replay fails.
    __block NSDictionary<NSString *, id> *nilEvent = nil;
    observer.observerBlock = ^(NSDictionary<NSString *, id> *event) {
        nilEvent = event;
        assert([event[@"handoffRelevant"] boolValue]);
        assert([event[@"handoffTransition"]
            isEqualToString:@"release-to-nil"]);
        assert([event[@"prePreviousPresenterEvidence"][@"alive"]
            boolValue]);
        assert([event[@"prePreviousPresenterEvidence"]
            [@"relevantApplicationPresenter"] boolValue]);
        assert([event[@"newPresenterEvidence"][@"alive"] boolValue] ==
            NO);
    };
    [owner _setActivePrioritizedPresenter:nil];
    assert(nilEvent != nil);
    assert(![nilEvent[@"shadowAuthorityCandidate"] boolValue]);
    assert(nilEvent[@"shadowCapabilityObject"] == NSNull.null);

    __block NSDictionary<NSString *, id> *seedAfterNil = nil;
    observer.observerBlock = ^(NSDictionary<NSString *, id> *event) {
        seedAfterNil = event;
    };
    [owner _setActivePrioritizedPresenter:presenter];
    assert(seedAfterNil != nil);
    assert(![seedAfterNil[@"shadowKnownBefore"] boolValue]);
    assert(![seedAfterNil[@"shadowAuthorityCandidate"] boolValue]);

    __block NSDictionary<NSString *, id> *unconsumedCapability = nil;
    observer.observerBlock = ^(NSDictionary<NSString *, id> *event) {
        unconsumedCapability = event;
    };
    [owner _setActivePrioritizedPresenter:replacementPresenter];
    assert([unconsumedCapability[@"shadowAuthorityCandidate"] boolValue]);

    MFTestScene *foreignScene = [MFTestScene new];
    MFTestPresenter *foreignPresenter = [MFTestPresenter new];
    foreignPresenter.identifier = @"foreign-scene";
    foreignPresenter.scene = foreignScene;
    __block NSDictionary<NSString *, id> *sceneMismatchEvent = nil;
    observer.observerBlock = ^(NSDictionary<NSString *, id> *event) {
        sceneMismatchEvent = event;
    };
    [owner _setActivePrioritizedPresenter:foreignPresenter];
    assert(sceneMismatchEvent != nil);
    assert(![sceneMismatchEvent[@"shadowSceneObjectsExact"] boolValue]);
    assert(![sceneMismatchEvent[@"shadowAuthorityCandidate"] boolValue]);
    assert(![observer consumeAuthoritativeShadowObservation:
        unconsumedCapability]);

    __block NSDictionary<NSString *, id> *seedAfterMismatch = nil;
    observer.observerBlock = ^(NSDictionary<NSString *, id> *event) {
        seedAfterMismatch = event;
    };
    [owner _setActivePrioritizedPresenter:presenter];
    assert(![seedAfterMismatch[@"shadowKnownBefore"] boolValue]);
    assert(![seedAfterMismatch[@"shadowAuthorityCandidate"] boolValue]);

    MFTestDirectPresenterOwner *directOwner =
        [MFTestDirectPresenterOwner new];
    directOwner.scene = scene;
    __block NSUInteger directObservationCount = 0;
    observer.observerBlock = ^(NSDictionary<NSString *, id> *event) {
        directObservationCount += 1;
        assert(event[@"ownerObject"] == directOwner);
        assert(event[@"oldPresenterObject"] == NSNull.null);
        assert(event[@"newPresenterObject"] == presenter);
        assert(event[@"currentPresenterObject"] == NSNull.null);
        assert(![event[@"shadowKnownBefore"] boolValue]);
        assert([event[@"shadowSequence"] unsignedIntegerValue] == 1);
        assert([event[@"hookTargetClassName"] isEqualToString:
            NSStringFromClass(MFTestDirectPresenterOwner.class)]);
        assert([event[@"hookTargetRelationship"]
            isEqualToString:@"owner-subclass"]);
        assert(![event[@"shadowTargetIntegrityValid"] boolValue]);
        assert(![event[@"shadowAuthorityCandidate"] boolValue]);
    };
    [directOwner _setActivePrioritizedPresenter:presenter];
    assert(directObservationCount == 1);
    assert(directOwner.directSetterCount == 1);
    assert(directOwner.nativeSetterCount == 0);

    MFTestSuperCallingPresenterOwner *superCallingOwner =
        [MFTestSuperCallingPresenterOwner new];
    superCallingOwner.scene = scene;
    NSUInteger nestedCountBefore = [[observer diagnosticSnapshot]
        [@"nestedSetterInvocationCount"] unsignedIntegerValue];
    __block NSUInteger superCallingObservationCount = 0;
    observer.observerBlock = ^(NSDictionary<NSString *, id> *event) {
        superCallingObservationCount += 1;
        assert(event[@"ownerObject"] == superCallingOwner);
        assert(event[@"oldPresenterObject"] == NSNull.null);
        assert(event[@"newPresenterObject"] == replacementPresenter);
        assert(event[@"currentPresenterObject"] == NSNull.null);
        assert(![event[@"shadowKnownBefore"] boolValue]);
        assert([event[@"shadowSequence"] unsignedIntegerValue] == 1);
        assert([event[@"hookTargetClassName"] isEqualToString:
            NSStringFromClass(MFTestSuperCallingPresenterOwner.class)]);
    };
    [superCallingOwner
        _setActivePrioritizedPresenter:replacementPresenter];
    assert(superCallingObservationCount == 1);
    assert(superCallingOwner.overrideSetterCount == 1);
    assert(superCallingOwner.nativeSetterCount == 1);
    assert([[[observer diagnosticSnapshot]
        objectForKey:@"nestedSetterInvocationCount"]
            unsignedIntegerValue] == nestedCountBefore + 1);

    MFTestForwardingPresentationScene *fallbackOwner =
        [MFTestForwardingPresentationScene new];
    fallbackOwner.scene = scene;
    MFTestPresenter *floatingPresenter = [MFTestPresenter new];
    floatingPresenter.identifier = @"sceneID:com.tencent.smoba-default";
    floatingPresenter.scene = scene;
    __block NSUInteger fallbackObservationCount = 0;
    observer.observerBlock = ^(NSDictionary<NSString *, id> *event) {
        fallbackObservationCount += 1;
        assert(event[@"ownerObject"] == fallbackOwner);
        assert([event[@"hookTargetClassName"] isEqualToString:
            NSStringFromClass(MFTestForwardingPresentationScene.class)]);
        assert([event[@"hookTargetRelationship"]
            isEqualToString:@"exact-selector-contract-fallback"]);
        assert(![event[@"shadowTargetIntegrityValid"] boolValue]);
        assert(![event[@"shadowAuthorityCandidate"] boolValue]);
        if (fallbackObservationCount == 1) {
            assert(event[@"oldPresenterObject"] == NSNull.null);
            assert(event[@"newPresenterObject"] == floatingPresenter);
            assert(event[@"currentPresenterObject"] == NSNull.null);
            assert(event[@"shadowPreviousPresenterObject"] == NSNull.null);
            assert(![event[@"shadowKnownBefore"] boolValue]);
            assert([event[@"shadowSequence"] unsignedIntegerValue] == 1);
            assert([event[@"handoffRelevant"] boolValue]);
            assert(![event[@"newPresenterEvidence"]
                [@"viewTraversalSkippedByIdentifier"] boolValue]);
        } else if (fallbackObservationCount == 2) {
            assert(event[@"oldPresenterObject"] == NSNull.null);
            assert(event[@"newPresenterObject"] == nativePresenter);
            assert(event[@"currentPresenterObject"] == NSNull.null);
            assert(event[@"shadowPreviousPresenterObject"] == NSNull.null);
            assert(![event[@"shadowKnownBefore"] boolValue]);
            assert([event[@"shadowSequence"] unsignedIntegerValue] == 2);
        } else if (fallbackObservationCount == 3) {
            assert(event[@"oldPresenterObject"] == NSNull.null);
            assert(event[@"newPresenterObject"] == floatingPresenter);
            assert(event[@"currentPresenterObject"] == NSNull.null);
            assert(event[@"shadowPreviousPresenterObject"] == NSNull.null);
            assert(![event[@"shadowKnownBefore"] boolValue]);
            assert([event[@"shadowSequence"] unsignedIntegerValue] == 3);
            assert([event[@"handoffRelevant"] boolValue]);
        } else {
            assert(false);
        }
    };
    [fallbackOwner _setActivePrioritizedPresenter:floatingPresenter];
    [fallbackOwner _setActivePrioritizedPresenter:nativePresenter];
    [fallbackOwner _setActivePrioritizedPresenter:floatingPresenter];
    assert(fallbackObservationCount == 3);
    assert(fallbackOwner.nativeSetterCount == 3);

    MFTestSetterOnlyPresenterOwner *setterOnlyOwner =
        [MFTestSetterOnlyPresenterOwner new];
    setterOnlyOwner.scene = scene;
    __block NSUInteger setterOnlyObservationCount = 0;
    observer.observerBlock = ^(NSDictionary<NSString *, id> *event) {
        setterOnlyObservationCount += 1;
        assert(event[@"ownerObject"] == setterOnlyOwner);
        assert([event[@"prioritizedGetterTypes"] length] == 0);
        assert(![event[@"runtimeActiveGetterContractValid"] boolValue]);
        assert(![event[@"prioritizedGetterAvailable"] boolValue]);
        assert(event[@"oldPresenterObject"] == NSNull.null);
        assert(event[@"currentPresenterObject"] == NSNull.null);
        if (setterOnlyObservationCount == 1) {
            assert(![event[@"shadowKnownBefore"] boolValue]);
            assert(event[@"shadowPreviousPresenterObject"] == NSNull.null);
            assert(event[@"shadowNewPresenterObject"] == floatingPresenter);
            assert([event[@"shadowSequence"] unsignedIntegerValue] == 1);
        } else if (setterOnlyObservationCount == 2) {
            assert(![event[@"shadowKnownBefore"] boolValue]);
            assert(event[@"shadowPreviousPresenterObject"] == NSNull.null);
            assert(event[@"shadowNewPresenterObject"] == nativePresenter);
            assert([event[@"shadowSequence"] unsignedIntegerValue] == 2);
            assert(![event[@"shadowAuthorityCandidate"] boolValue]);
        } else {
            assert(false);
        }
    };
    [setterOnlyOwner _setActivePrioritizedPresenter:floatingPresenter];
    [setterOnlyOwner _setActivePrioritizedPresenter:nativePresenter];
    assert(setterOnlyObservationCount == 2);
    assert(setterOnlyOwner.nativeSetterCount == 2);
    assert(setterOnlyOwner.activePresenter == nativePresenter);

    observer.observerBlock = nil;
    for (NSUInteger index = 0; index < 40; index += 1) {
        [owner _setActivePrioritizedPresenter:replacementPresenter];
    }
    [[NSRunLoop mainRunLoop]
        runUntilDate:[NSDate dateWithTimeIntervalSinceNow:1.1]];
    NSDictionary<NSString *, id> *diagnostics =
        [observer diagnosticSnapshot];
    NSArray<NSDictionary<NSString *, id> *> *history =
        diagnostics[@"observationHistory"];
    assert(history.count == 32);
    assert([diagnostics[@"historyLimit"] unsignedIntegerValue] == 32);
    assert(diagnostics[@"lastObservation"][@"sceneObject"] == nil);
    assert(diagnostics[@"lastObservation"][@"ownerSceneObject"] == nil);
    assert(diagnostics[@"lastObservation"][@"ownerObject"] == nil);
    assert(diagnostics[@"lastObservation"][@"oldPresenterObject"] == nil);
    assert(diagnostics[@"lastObservation"][@"newPresenterObject"] == nil);
    assert(diagnostics[@"lastObservation"][@"currentPresenterObject"] == nil);
    assert(diagnostics[@"lastObservation"]
        [@"shadowPreviousPresenterObject"] == nil);
    assert(diagnostics[@"lastObservation"]
        [@"shadowNewPresenterObject"] == nil);
    assert(diagnostics[@"lastObservation"]
        [@"shadowPreviousPresenterSceneObject"] == nil);
    assert(diagnostics[@"lastObservation"]
        [@"shadowOwnerEpochObject"] == nil);
    assert(diagnostics[@"lastObservation"]
        [@"shadowCapabilityObject"] == nil);
    assert(diagnostics[@"lastObservation"]
        [@"shadowHookTargetClassObject"] == nil);
    for (NSDictionary<NSString *, id> *entry in history) {
        assert(entry[@"sceneObject"] == nil);
        assert(entry[@"ownerSceneObject"] == nil);
        assert(entry[@"ownerObject"] == nil);
        assert(entry[@"oldPresenterObject"] == nil);
        assert(entry[@"newPresenterObject"] == nil);
        assert(entry[@"currentPresenterObject"] == nil);
        assert(entry[@"shadowPreviousPresenterObject"] == nil);
        assert(entry[@"shadowNewPresenterObject"] == nil);
        assert(entry[@"shadowPreviousPresenterSceneObject"] == nil);
        assert(entry[@"shadowOwnerEpochObject"] == nil);
        assert(entry[@"shadowCapabilityObject"] == nil);
        assert(entry[@"shadowHookTargetClassObject"] == nil);
        assert([entry[@"deliveredOnMainThread"] boolValue]);
    }
    assert(![diagnostics[@"retainsSceneObjectsInHistory"] boolValue]);
    assert(![diagnostics[@"workspaceClassificationPerformed"] boolValue]);
    assert([diagnostics[@"authoritativeTakeoverEvidenceAvailable"]
        boolValue]);
    assert([diagnostics[@"shadowCapabilityIssuedCount"]
        unsignedIntegerValue] >= 1);
    assert([diagnostics[@"shadowCapabilityConsumedCount"]
        unsignedIntegerValue] >= 1);
    assert([diagnostics[@"shadowCapabilityRejectedCount"]
        unsignedIntegerValue] >= 1);
    assert([diagnostics[@"handoffEvidenceVersion"]
        unsignedIntegerValue] == 148);
    assert([diagnostics[@"handoffEvidenceCount"]
        unsignedIntegerValue] >= 2);
    assert([diagnostics[@"handoffFollowupCount"]
        unsignedIntegerValue] >= 4);
    assert([diagnostics[@"lastHandoffEvidence"]
        [@"handoffRelevant"] boolValue]);
    assert([diagnostics[@"activeOwnerPolicyV162"]
        isEqualToString:
            @"prepare-fresh-target-canonical-identifier-plus-protection"]);
    assert(![diagnostics[@"activeOwnerSourceReleasedV162"] boolValue]);
    assert([diagnostics[@"activeOwnerAssignmentCountV162"]
        unsignedIntegerValue] == 0);
    assert([diagnostics[@"activeOwnerSourceReleaseCountV162"]
        unsignedIntegerValue] == 0);
    assert(![diagnostics[@"activeSceneProtectionActiveV162"] boolValue]);
    assert([diagnostics[@"activeSceneProtectionBeginCountV162"]
        unsignedIntegerValue] == 0);
    assert([diagnostics[@"activeSceneProtectionEndCountV162"]
        unsignedIntegerValue] == 0);
}

@interface MFTestHostLayer : NSObject
@property (nonatomic, strong) NSArray *sublayers;
@end
@implementation MFTestHostLayer
@end
@interface MFTestCALayerHost : MFTestHostLayer
@end
@implementation MFTestCALayerHost
@end
@interface MFTestHostView : NSObject
@property (nonatomic, strong) id layer;
@property (nonatomic, strong) NSArray *subviews;
@end
@implementation MFTestHostView
@end
@interface _MFTestUIKeyboardLayerHostView : MFTestHostView
@end
@implementation _MFTestUIKeyboardLayerHostView
@end

static MFTestHostView *MFTestHostTree(BOOL includeKeyboard,
                                      MFTestCALayerHost **appHostOut) {
    MFTestCALayerHost *appHost = [MFTestCALayerHost new];
    MFTestHostLayer *appLayer = [MFTestHostLayer new];
    appLayer.sublayers = @[appHost];
    MFTestHostView *appView = [MFTestHostView new];
    appView.layer = appLayer;
    MFTestHostLayer *rootLayer = [MFTestHostLayer new];
    MFTestHostView *root = [MFTestHostView new];
    root.layer = rootLayer;
    if (includeKeyboard) {
        MFTestHostLayer *keyboardLayer = [MFTestHostLayer new];
        keyboardLayer.sublayers = @[[MFTestCALayerHost new]];
        _MFTestUIKeyboardLayerHostView *keyboardView =
            [_MFTestUIKeyboardLayerHostView new];
        keyboardView.layer = keyboardLayer;
        // The keyboard layer is also reachable as a sublayer of the root
        // layer, exactly as in a real UIView hierarchy.
        rootLayer.sublayers = @[appLayer, keyboardLayer];
        root.subviews = @[appView, keyboardView];
    } else {
        rootLayer.sublayers = @[appLayer];
        root.subviews = @[appView];
    }
    if (appHostOut != NULL) {
        *appHostOut = appHost;
    }
    return root;
}

// 355: an App that has shown a keyboard must still present exactly one App
// layer host, so fullscreen -> Mini can verify its source.
static void MFTestKeyboardLayerHostExcludedFromSource(void) {
    MFTestCALayerHost *appHost = nil;
    NSUInteger excluded = 99;
    NSArray *plain = MFSceneOwnerHandoffLayerHostCandidatesForTesting(
        MFTestHostTree(NO, &appHost), &excluded);
    assert(plain.count == 1 && plain.firstObject == appHost && excluded == 0);
    NSArray *withKeyboard = MFSceneOwnerHandoffLayerHostCandidatesForTesting(
        MFTestHostTree(YES, &appHost), &excluded);
    assert(withKeyboard.count == 1 && withKeyboard.firstObject == appHost);
    assert(excluded == 1);
    assert(MFSceneOwnerHandoffLayerHostCandidatesForTesting(nil, &excluded).count == 0 &&
           excluded == 0);
    puts("PASS keyboard layer host excluded from exact source layer hosts");
}

int main(void) {
    @autoreleasepool {
        MFTestStrictSetterContract();
        MFTestStrictActiveGetterContract();
        MFTestHookAndObservationContract();
        MFTestKeyboardLayerHostExcludedFromSource();
    }
    return 0;
}
