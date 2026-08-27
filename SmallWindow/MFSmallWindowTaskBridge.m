#import "MFSmallWindowTaskBridge.h"
#import "MFSmallWindowEnvironment.h"

#import <objc/message.h>
#import <objc/runtime.h>
#import <substrate.h>
#include <float.h>
#include <stdatomic.h>

static NSString *MFTaskObjectToken(id object) {
    return object == nil ? @"" :
        [NSString stringWithFormat:@"%p", (__bridge void *)object];
}

static NSString *MFTaskPersistencePolicyName(
    MFSmallWindowTaskPersistencePolicy policy
) {
    switch (policy) {
        case MFSmallWindowTaskPersistencePolicySnapshotOnly:
            return @"snapshot-only";
        case MFSmallWindowTaskPersistencePolicyEnsureSwitcherTaskExists:
            return @"ensure-switcher-task-exists";
        case MFSmallWindowTaskPersistencePolicyExplicitSwitcherOrder:
            return @"explicit-switcher-order";
    }
    return @"invalid-snapshot-only";
}

static Method MFTaskInstanceMethod(Class candidate, NSString *selectorName) {
    return candidate == Nil ? NULL : class_getInstanceMethod(
        candidate, NSSelectorFromString(selectorName));
}

// class_getInstanceMethod walks superclasses. Private hook contracts must not
// accidentally replace NSObject's inherited -description when the expected
// SpringBoard event implementation is absent.
static Method MFTaskExactInstanceMethod(Class candidate,
                                        NSString *selectorName) {
    if (candidate == Nil || selectorName.length == 0) {
        return NULL;
    }
    SEL selector = NSSelectorFromString(selectorName);
    unsigned int count = 0;
    Method *methods = class_copyMethodList(candidate, &count);
    Method match = NULL;
    for (unsigned int index = 0; index < count; index += 1) {
        if (method_getName(methods[index]) == selector) {
            match = methods[index];
            break;
        }
    }
    free(methods);
    return match;
}

// Resolve the class that actually owns an inherited implementation. Hooking
// that owner would affect sibling classes, so callers may only use this as
// evidence for a subclass-local override on the requested candidate.
static Class MFTaskInstanceMethodOwner(Class candidate,
                                       NSString *selectorName,
                                       Method *resolvedMethod) {
    if (resolvedMethod != NULL) {
        *resolvedMethod = NULL;
    }
    for (Class current = candidate;
         current != Nil;
         current = class_getSuperclass(current)) {
        Method exactMethod = MFTaskExactInstanceMethod(current, selectorName);
        if (exactMethod != NULL) {
            if (resolvedMethod != NULL) {
                *resolvedMethod = exactMethod;
            }
            return current;
        }
    }
    return Nil;
}

static Method MFTaskClassMethod(Class candidate, NSString *selectorName) {
    return candidate == Nil ? NULL : class_getClassMethod(
        candidate, NSSelectorFromString(selectorName));
}

static NSString *MFTaskMethodTypes(Method method) {
    const char *types = method == NULL ? NULL : method_getTypeEncoding(method);
    return types == NULL ? @"" : [NSString stringWithUTF8String:types];
}

static NSArray<NSDictionary<NSString *, id> *> *
MFTaskDescriptionMethodInventory(Class candidate) {
    if (candidate == Nil) {
        return @[];
    }
    NSMutableArray<NSDictionary<NSString *, id> *> *items =
        [NSMutableArray array];
    for (Class current = candidate;
         current != Nil && items.count < 24;
         current = class_getSuperclass(current)) {
        unsigned int count = 0;
        Method *methods = class_copyMethodList(current, &count);
        for (unsigned int index = 0;
             index < count && items.count < 24;
             index += 1) {
            SEL selector = method_getName(methods[index]);
            const char *selectorName = selector == NULL ? NULL :
                sel_getName(selector);
            NSString *name = selectorName == NULL ? @"" :
                [NSString stringWithUTF8String:selectorName];
            if ([name rangeOfString:@"description"
                            options:NSCaseInsensitiveSearch].location ==
                    NSNotFound) {
                continue;
            }
            [items addObject:@{
                @"ownerClass": NSStringFromClass(current) ?: @"",
                @"selector": name,
                @"types": MFTaskMethodTypes(methods[index]),
                @"implementationAvailable":
                    @(method_getImplementation(methods[index]) != NULL),
                @"directOnTarget": @(current == candidate)
            }];
        }
        free(methods);
        if (current == NSObject.class) {
            break;
        }
    }
    return [items copy];
}

static BOOL MFTaskObjectGetterMethod(Method method) {
    if (method == NULL || method_getNumberOfArguments(method) != 2) {
        return NO;
    }
    char *returnType = method_copyReturnType(method);
    BOOL valid = returnType != NULL &&
        (returnType[0] == '@' || returnType[0] == '#');
    free(returnType);
    return valid;
}

static id MFTaskObjectGetter(id target, NSString *selectorName) {
    Method method = target == nil ? NULL : MFTaskInstanceMethod(
        [target class], selectorName);
    if (!MFTaskObjectGetterMethod(method)) {
        return nil;
    }
    @try {
        id (*sendObject)(id, SEL) = (void *)objc_msgSend;
        return sendObject(target, NSSelectorFromString(selectorName));
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

static NSString *MFTaskSceneIdentifier(id candidate) {
    if (candidate == nil) {
        return @"";
    }
    NSMutableArray *queue = [NSMutableArray arrayWithObject:candidate];
    NSHashTable *visited = [NSHashTable hashTableWithOptions:
        NSPointerFunctionsObjectPointerPersonality];
    NSArray<NSString *> *links = @[
        @"scene", @"sceneIfExists", @"sceneHandle", @"applicationSceneHandle",
        @"entity", @"deactivatingEntity", @"activatingEntity"
    ];
    while (queue.count > 0 && visited.count < 24) {
        id object = queue.firstObject;
        [queue removeObjectAtIndex:0];
        if (object == nil || [visited containsObject:object]) {
            continue;
        }
        [visited addObject:object];
        for (NSString *identifierGetter in @[
                @"identifier", @"sceneIdentifier", @"identifierString"
            ]) {
            id value = MFTaskObjectGetter(object, identifierGetter);
            if ([value isKindOfClass:NSString.class] && [value length] > 0) {
                return value;
            }
        }
        for (NSString *link in links) {
            id value = MFTaskObjectGetter(object, link);
            if (value != nil && ![visited containsObject:value]) {
                [queue addObject:value];
            }
        }
    }
    return @"";
}

@interface MFTaskSceneProtectionLease : NSObject

@property (nonatomic, weak, nullable) id scene;
@property (nonatomic, copy) NSString *sceneIdentifier;
@property (nonatomic, copy) NSString *token;

@end

@implementation MFTaskSceneProtectionLease
@end

@interface MFSmallWindowTaskBridge ()

@property (nonatomic, strong) NSHashTable *protectedObjects;
@property (nonatomic, strong) NSHashTable *protectedSessions;
@property (nonatomic, strong) NSMutableSet<NSString *> *protectedSceneIdentifiers;
@property (nonatomic, strong)
    NSMutableDictionary<NSString *, MFTaskSceneProtectionLease *>
        *sceneProtectionLeases;
@property (nonatomic, assign) BOOL hooksInstalled;
@property (nonatomic, assign) BOOL stableLifecycleHooksInstalled;
// Hook installation is main-thread serialized.  The aggregate flag above is
// diagnostic only; it must not prevent a late-loaded private selector from
// being checked independently.
@property (nonatomic, assign) BOOL switcherHookInstalled;
@property (nonatomic, assign) BOOL switcherHookMSHookCalled;
@property (nonatomic, assign) BOOL switcherHookClassAddMethodCalled;
@property (nonatomic, assign) BOOL switcherHookQuarantined;
@property (nonatomic, assign) BOOL switcherHookABIRejected;
@property (nonatomic, assign) BOOL switcherHookRetryScheduled;
@property (nonatomic, assign) BOOL switcherHookRetryExhausted;
@property (nonatomic, assign) NSUInteger switcherHookAttemptCount;
@property (nonatomic, assign) NSUInteger switcherHookStartupAttemptCount;
@property (nonatomic, assign) NSUInteger switcherHookEventProbeCount;
@property (nonatomic, assign) BOOL switcherHookStartupRetryExhausted;
@property (nonatomic, assign) NSTimeInterval switcherHookLastEventProbeTime;
@property (nonatomic, copy) NSString *switcherHookLastFailureReason;
@property (nonatomic, assign) BOOL workspacePrepareHookInstalled;
@property (nonatomic, assign) BOOL workspaceCompletionHookInstalled;
@property (nonatomic, assign) BOOL sceneDeactivationHookInstalled;
@property (nonatomic, assign) BOOL frontDisplayHookInstalled;
@property (nonatomic, assign) BOOL sceneDidDestroyHookInstalled;
@property (nonatomic, copy) NSDictionary<NSString *, id> *hookContracts;
@property (nonatomic, copy) NSDictionary<NSString *, id> *lastSwitcherSync;
@property (nonatomic, copy) NSDictionary<NSString *, id> *lastProtectedSnapshotRefresh;
@property (nonatomic, assign) NSUInteger protectedSnapshotRefreshGeneration;
@property (nonatomic, assign) NSTimeInterval protectedSnapshotRefreshTime;
@property (nonatomic, assign) BOOL protectedSnapshotRefreshInProgress;
@property (nonatomic, copy) NSDictionary<NSString *, id> *lastLifecycleObservation;
@property (nonatomic, assign) NSUInteger prunedObjectCount;
@property (nonatomic, assign) NSUInteger clearedDeactivationCount;
@property (nonatomic, assign) NSUInteger frontDisplayChangeCount;
@property (nonatomic, assign) NSUInteger destroyedSceneCount;

- (void)installStableLifecycleHooks;
- (void)attemptSwitcherDescriptionHookForTrigger:(NSString *)trigger;
- (void)scheduleSwitcherHookRetryWithTrigger:(NSString *)trigger
                                       reason:(NSString *)reason;
- (void)updateSwitcherHookContract:(NSDictionary<NSString *, id> *)contract;
- (NSString *)switcherHookStateName;

@end

static NSUInteger const MFTaskSwitcherHookStartupMaximumAttempts = 6;
static NSUInteger const MFTaskSwitcherHookEventMaximumAttempts = 6;

static __weak MFSmallWindowTaskBridge *MFTaskBridgeInstance;

static BOOL MFTaskBridgeProtectsObject(id object) {
    MFSmallWindowTaskBridge *bridge = MFTaskBridgeInstance;
    if (bridge == nil || object == nil) {
        return NO;
    }
    if ([bridge.protectedObjects containsObject:object]) {
        return YES;
    }
    NSString *sceneIdentifier = MFTaskSceneIdentifier(object);
    return sceneIdentifier.length > 0 &&
        [bridge.protectedSceneIdentifiers containsObject:sceneIdentifier];
}

static Ivar MFTaskFindObjectIvar(Class candidate, const char *name) {
    for (Class cursor = candidate; cursor != Nil; cursor = class_getSuperclass(cursor)) {
        Ivar ivar = class_getInstanceVariable(cursor, name);
        const char *type = ivar == NULL ? NULL : ivar_getTypeEncoding(ivar);
        if (ivar != NULL && type != NULL && type[0] == '@') {
            return ivar;
        }
    }
    return NULL;
}

static id MFTaskFilteredCollection(id collection, NSUInteger *removedOut) {
    if (removedOut != NULL) {
        *removedOut = 0;
    }
    if ([collection isKindOfClass:NSArray.class]) {
        NSMutableArray *filtered = [NSMutableArray array];
        for (id object in (NSArray *)collection) {
            if (MFTaskBridgeProtectsObject(object)) {
                if (removedOut != NULL) {
                    *removedOut += 1;
                }
            } else {
                [filtered addObject:object];
            }
        }
        return filtered;
    }
    if ([collection isKindOfClass:NSSet.class]) {
        NSMutableSet *filtered = [NSMutableSet set];
        for (id object in (NSSet *)collection) {
            if (MFTaskBridgeProtectsObject(object)) {
                if (removedOut != NULL) {
                    *removedOut += 1;
                }
            } else {
                [filtered addObject:object];
            }
        }
        return filtered;
    }
    if ([collection isKindOfClass:NSOrderedSet.class]) {
        NSMutableOrderedSet *filtered = [NSMutableOrderedSet orderedSet];
        for (id object in (NSOrderedSet *)collection) {
            if (MFTaskBridgeProtectsObject(object)) {
                if (removedOut != NULL) {
                    *removedOut += 1;
                }
            } else {
                [filtered addObject:object];
            }
        }
        return filtered;
    }
    return collection;
}

static void MFTaskPruneWorkspaceTransaction(id transaction, NSString *stage) {
    MFSmallWindowTaskBridge *bridge = MFTaskBridgeInstance;
    if (bridge == nil || bridge.protectedSceneIdentifiers.count == 0) {
        return;
    }
    NSUInteger totalRemoved = 0;
    for (NSString *ivarName in @[
            @"_backgroundingAppSceneEntities", @"_scenesToBackground"
        ]) {
        Ivar ivar = MFTaskFindObjectIvar([transaction class],
                                        ivarName.UTF8String);
        if (ivar == NULL) {
            continue;
        }
        id existing = object_getIvar(transaction, ivar);
        NSUInteger removed = 0;
        id filtered = MFTaskFilteredCollection(existing, &removed);
        if (removed > 0 && filtered != nil) {
            object_setIvar(transaction, ivar, filtered);
            totalRemoved += removed;
        }
    }
    if (totalRemoved > 0) {
        bridge.prunedObjectCount += totalRemoved;
        NSLog(@"[MeiFlow] task-bridge stage=%@ transaction=%@ pruned=%lu protected=%@",
              stage,
              NSStringFromClass([transaction class]),
              (unsigned long)totalRemoved,
              bridge.protectedSceneIdentifiers);
    }
}

static void (*MFTaskOriginalPrepare)(id, SEL);
static void MFTaskPrepare(id self, SEL selector) {
    // This is only a late-class probe.  It does not publish AppSwitcher state
    // and it does not infer authority from a workspace transaction.
    if (NSClassFromString(@"SBTransitionSwitcherModifierEvent") != Nil) {
        [MFTaskBridgeInstance
            ensureSwitcherDescriptionHookForTrigger:
                @"workspace-prepare-class-available"];
    }
    MFTaskPruneWorkspaceTransaction(self, @"prepare-before");
    MFTaskOriginalPrepare(self, selector);
    MFTaskPruneWorkspaceTransaction(self, @"prepare-after");
}

static void (*MFTaskOriginalCompletion)(id, SEL);
static void MFTaskCompletion(id self, SEL selector) {
    MFTaskPruneWorkspaceTransaction(self, @"completion-before");
    MFTaskOriginalCompletion(self, selector);
    MFTaskPruneWorkspaceTransaction(self, @"completion-after");
}

static void (*MFTaskOriginalSetDeactivation)(id, SEL, unsigned long long,
                                             id, id, id);
static void MFTaskSetDeactivation(id self,
                                  SEL selector,
                                  unsigned long long reasons,
                                  id scene,
                                  id settings,
                                  id reason) {
    unsigned long long originalReasons = reasons;
    BOOL protected = MFTaskBridgeProtectsObject(scene);
    if (protected) {
        MFTaskBridgeInstance.clearedDeactivationCount += 1;
        reasons = 0;
        NSLog(@"[MeiFlow] task-bridge stage=scene-deactivation-suppressed-v160 scene=%@ sceneIdentifier=%@ originalReasons=%llu forwardedReasons=0 leaseCount=%lu protectedSessionCount=%lu mutation=exact-scene-deactivation-reasons-cleared",
              MFTaskObjectToken(scene),
              MFTaskSceneIdentifier(scene),
              originalReasons,
              (unsigned long)
                  MFTaskBridgeInstance.sceneProtectionLeases.count,
              (unsigned long)
                  MFTaskBridgeInstance.protectedSessions.count);
    }
    MFTaskOriginalSetDeactivation(self, selector, reasons,
                                  scene, settings, reason);
}

static void MFTaskDeliverFrontDisplayObservation(id frontDisplay) {
    void (^deliver)(void) = ^{
        MFSmallWindowTaskBridge *bridge = MFTaskBridgeInstance;
        if (bridge == nil) {
            return;
        }
        bridge.frontDisplayChangeCount += 1;
        bridge.lastLifecycleObservation = @{
            @"event": @"front-display-did-change",
            @"frontDisplayClass": frontDisplay == nil ? @"" :
                NSStringFromClass([frontDisplay class]),
            @"frontDisplayToken": MFTaskObjectToken(frontDisplay)
        };
        MFSmallWindowFrontDisplayDidChangeObserver observer =
            bridge.frontDisplayDidChangeObserver;
        if (observer != nil) {
            observer(frontDisplay);
        }
    };
    if (NSThread.isMainThread) {
        deliver();
    } else {
        dispatch_async(dispatch_get_main_queue(), deliver);
    }
}

static void (*MFTaskOriginalFrontDisplayDidChange)(id, SEL, id);
static void MFTaskFrontDisplayDidChange(id self, SEL selector, id frontDisplay) {
    if (MFTaskOriginalFrontDisplayDidChange != NULL) {
        MFTaskOriginalFrontDisplayDidChange(self, selector, frontDisplay);
    }
    MFTaskDeliverFrontDisplayObservation(frontDisplay);
}

static void MFTaskDeliverDestroyedSceneObservation(id sceneHandle, id scene) {
    void (^deliver)(void) = ^{
        MFSmallWindowTaskBridge *bridge = MFTaskBridgeInstance;
        if (bridge == nil) {
            return;
        }
        bridge.destroyedSceneCount += 1;
        bridge.lastLifecycleObservation = @{
            @"event": @"scene-did-destroy",
            @"sceneHandleClass": sceneHandle == nil ? @"" :
                NSStringFromClass([sceneHandle class]),
            @"sceneHandleToken": MFTaskObjectToken(sceneHandle),
            @"sceneClass": scene == nil ? @"" :
                NSStringFromClass([scene class]),
            @"sceneToken": MFTaskObjectToken(scene),
            @"sceneIdentifier": MFTaskSceneIdentifier(sceneHandle)
        };
        MFSmallWindowSceneDidDestroyObserver observer =
            bridge.sceneDidDestroyObserver;
        if (observer != nil) {
            observer(sceneHandle, scene);
        }
    };
    if (NSThread.isMainThread) {
        deliver();
    } else {
        dispatch_async(dispatch_get_main_queue(), deliver);
    }
}

static void (*MFTaskOriginalDidDestroyScene)(id, SEL, id);
static void MFTaskDidDestroyScene(id self, SEL selector, id scene) {
    if (MFTaskOriginalDidDestroyScene != NULL) {
        MFTaskOriginalDidDestroyScene(self, selector, scene);
    }
    MFTaskDeliverDestroyedSceneObservation(self, scene);
}

static _Atomic(IMP) MFTaskOriginalSwitcherEventDescription = NULL;
static __thread BOOL MFTaskObservingSwitcherEventDescription = NO;

static id MFTaskSwitcherEventDescription(id self, SEL selector) {
    IMP originalIMP = atomic_load_explicit(
        &MFTaskOriginalSwitcherEventDescription,
        memory_order_acquire
    );
    id (*originalDescription)(id, SEL) =
        (id (*)(id, SEL))originalIMP;
    id description = originalDescription == NULL ? nil :
        originalDescription(self, selector);
    if (MFTaskObservingSwitcherEventDescription ||
        ![description isKindOfClass:NSString.class]) {
        return description;
    }
    MFTaskObservingSwitcherEventDescription = YES;
    @try {
        MFSystemAppSwitcherObserveTransitionDescription(description);
    } @finally {
        MFTaskObservingSwitcherEventDescription = NO;
    }
    return description;
}

static BOOL MFTaskVoidNoArgumentMethod(Method method) {
    if (method == NULL || method_getNumberOfArguments(method) != 2) {
        return NO;
    }
    char *returnType = method_copyReturnType(method);
    BOOL valid = returnType != NULL && returnType[0] == 'v';
    free(returnType);
    return valid;
}

static BOOL MFTaskDeactivationMethod(Method method) {
    if (method == NULL || method_getNumberOfArguments(method) != 6) {
        return NO;
    }
    char *returnType = method_copyReturnType(method);
    char *reasonsType = method_copyArgumentType(method, 2);
    char *sceneType = method_copyArgumentType(method, 3);
    char *settingsType = method_copyArgumentType(method, 4);
    char *reasonType = method_copyArgumentType(method, 5);
    BOOL valid = returnType != NULL && returnType[0] == 'v' &&
        reasonsType != NULL &&
        (reasonsType[0] == 'Q' || reasonsType[0] == 'q' ||
         reasonsType[0] == 'L' || reasonsType[0] == 'l') &&
        sceneType != NULL && sceneType[0] == '@' &&
        settingsType != NULL && settingsType[0] == '@' &&
        reasonType != NULL && reasonType[0] == '@';
    free(returnType);
    free(reasonsType);
    free(sceneType);
    free(settingsType);
    free(reasonType);
    return valid;
}

static BOOL MFTaskOneObjectVoidMethod(Method method) {
    if (method == NULL || method_getNumberOfArguments(method) != 3) {
        return NO;
    }
    char *returnType = method_copyReturnType(method);
    char *argumentType = method_copyArgumentType(method, 2);
    BOOL valid = returnType != NULL && returnType[0] == 'v' &&
        argumentType != NULL && argumentType[0] == '@';
    free(returnType);
    free(argumentType);
    return valid;
}

static BOOL MFTaskOneObjectBoolMethod(Method method) {
    if (method == NULL || method_getNumberOfArguments(method) != 3) {
        return NO;
    }
    char *returnType = method_copyReturnType(method);
    char *argumentType = method_copyArgumentType(method, 2);
    BOOL valid = returnType != NULL &&
        (returnType[0] == 'B' || returnType[0] == 'c' ||
         returnType[0] == 'C') &&
        argumentType != NULL && argumentType[0] == '@';
    free(returnType);
    free(argumentType);
    return valid;
}

static BOOL MFTaskOneObjectObjectMethod(Method method) {
    if (method == NULL || method_getNumberOfArguments(method) != 3) {
        return NO;
    }
    char *returnType = method_copyReturnType(method);
    char *argumentType = method_copyArgumentType(method, 2);
    BOOL valid = returnType != NULL &&
        (returnType[0] == '@' || returnType[0] == '#') &&
        argumentType != NULL && argumentType[0] == '@';
    free(returnType);
    free(argumentType);
    return valid;
}

static BOOL MFTaskOneBoolVoidMethod(Method method) {
    if (method == NULL || method_getNumberOfArguments(method) != 3) {
        return NO;
    }
    char *returnType = method_copyReturnType(method);
    char *argumentType = method_copyArgumentType(method, 2);
    BOOL valid = returnType != NULL && returnType[0] == 'v' &&
        argumentType != NULL &&
        (argumentType[0] == 'B' || argumentType[0] == 'c' ||
         argumentType[0] == 'C');
    free(returnType);
    free(argumentType);
    return valid;
}

static BOOL MFTaskTwoObjectVoidMethod(Method method) {
    if (method == NULL || method_getNumberOfArguments(method) != 4) {
        return NO;
    }
    char *returnType = method_copyReturnType(method);
    char *firstType = method_copyArgumentType(method, 2);
    char *secondType = method_copyArgumentType(method, 3);
    BOOL valid = returnType != NULL && returnType[0] == 'v' &&
        firstType != NULL && firstType[0] == '@' &&
        secondType != NULL && secondType[0] == '@';
    free(returnType);
    free(firstType);
    free(secondType);
    return valid;
}

static BOOL MFTaskThreeObjectVoidMethod(Method method) {
    if (method == NULL || method_getNumberOfArguments(method) != 5) {
        return NO;
    }
    char *returnType = method_copyReturnType(method);
    char *firstType = method_copyArgumentType(method, 2);
    char *secondType = method_copyArgumentType(method, 3);
    char *thirdType = method_copyArgumentType(method, 4);
    BOOL valid = returnType != NULL && returnType[0] == 'v' &&
        firstType != NULL && firstType[0] == '@' &&
        secondType != NULL && secondType[0] == '@' &&
        thirdType != NULL && thirdType[0] == '@';
    free(returnType);
    free(firstType);
    free(secondType);
    free(thirdType);
    return valid;
}

static BOOL MFTaskSnapshotSaveMethod(Method method) {
    if (method == NULL || method_getNumberOfArguments(method) != 5) {
        return NO;
    }
    char *returnType = method_copyReturnType(method);
    char *handleType = method_copyArgumentType(method, 2);
    char *contextType = method_copyArgumentType(method, 3);
    char *completionType = method_copyArgumentType(method, 4);
    BOOL valid = returnType != NULL && returnType[0] == 'v' &&
        handleType != NULL && handleType[0] == '@' &&
        contextType != NULL && contextType[0] == '@' &&
        completionType != NULL && completionType[0] == '@';
    free(returnType);
    free(handleType);
    free(contextType);
    free(completionType);
    return valid;
}

// Preserve the verified owner sequence: mark the real Scene handle
// foregrounded once, ask the active
// _UIScenePresenter for its snapshot context/snapshot, then persist through
// the real SBApplication.
// Every message remains disabled unless the live receiver exposes the observed
// object/bool ABI; there is no class-name-only invocation.
static NSDictionary<NSString *, id> *MFTaskPersistSuspendSnapshot(
    id scenePresenter,
    id sceneHandle,
    id application
) {
    Method foregroundMethod = MFTaskInstanceMethod(
        [sceneHandle class], @"setHasMainSceneBeenForegroundAtLeastOnce:");
    Method contextMethod = MFTaskInstanceMethod(
        [scenePresenter class], @"newSnapshotContext");
    Method snapshotMethod = MFTaskInstanceMethod(
        [scenePresenter class], @"newSnapshot");
    Method saveMethod = MFTaskInstanceMethod(
        [application class], @"saveSnapshotForSceneHandle:context:completion:");
    Method saveSuspendMethod = MFTaskInstanceMethod(
        [application class], @"saveSuspendSnapshot:forSceneHandle:");
    Method handleSaveSuspendMethod = MFTaskInstanceMethod(
        [sceneHandle class], @"saveSuspendSnapshot:");
    BOOL foregroundSafe = MFTaskOneBoolVoidMethod(foregroundMethod);
    BOOL contextSafe = MFTaskObjectGetterMethod(contextMethod);
    BOOL snapshotSafe = MFTaskObjectGetterMethod(snapshotMethod);
    BOOL saveSafe = MFTaskSnapshotSaveMethod(saveMethod);
    BOOL saveSuspendSafe = MFTaskTwoObjectVoidMethod(saveSuspendMethod);
    BOOL handleSaveSuspendSafe =
        MFTaskOneObjectVoidMethod(handleSaveSuspendMethod);
    NSString *route = @"unavailable";
    NSString *foregroundExceptionName = @"";
    NSString *contextExceptionName = @"";
    NSString *contextSaveExceptionName = @"";
    NSString *snapshotExceptionName = @"";
    NSString *applicationSuspendSaveExceptionName = @"";
    NSString *handleSuspendSaveExceptionName = @"";
    BOOL foregroundFlagWritten = NO;
    BOOL contextSaveAttempted = NO;
    BOOL contextSaveSucceeded = NO;
    BOOL applicationSuspendSaveAttempted = NO;
    BOOL applicationSuspendSaveSucceeded = NO;
    BOOL handleSuspendSaveAttempted = NO;
    BOOL handleSuspendSaveSucceeded = NO;
    id context = nil;
    id snapshot = nil;

    // Each private call is an independent, ABI-gated evidence boundary. A
    // rejected context-save call must not suppress newSnapshot or either
    // suspend-save fallback.
    if (foregroundSafe) {
        @try {
            void (*sendBool)(id, SEL, BOOL) = (void *)objc_msgSend;
            sendBool(sceneHandle,
                     NSSelectorFromString(
                         @"setHasMainSceneBeenForegroundAtLeastOnce:"),
                     YES);
            foregroundFlagWritten = YES;
        } @catch (NSException *exception) {
            foregroundExceptionName = exception.name ?: @"";
        }
    }
    if (contextSafe) {
        @try {
            id (*sendObject)(id, SEL) = (void *)objc_msgSend;
            context = sendObject(scenePresenter,
                                 NSSelectorFromString(@"newSnapshotContext"));
        } @catch (NSException *exception) {
            contextExceptionName = exception.name ?: @"";
        }
    }
    if (saveSafe && sceneHandle != nil && context != nil) {
        contextSaveAttempted = YES;
        @try {
            void (*sendSave)(id, SEL, id, id, id) = (void *)objc_msgSend;
            sendSave(application,
                     NSSelectorFromString(
                         @"saveSnapshotForSceneHandle:context:completion:"),
                     sceneHandle,
                     context,
                     nil);
            contextSaveSucceeded = YES;
        } @catch (NSException *exception) {
            contextSaveExceptionName = exception.name ?: @"";
        }
    }
    if (snapshotSafe) {
        @try {
            id (*sendObject)(id, SEL) = (void *)objc_msgSend;
            snapshot = sendObject(scenePresenter,
                                  NSSelectorFromString(@"newSnapshot"));
        } @catch (NSException *exception) {
            snapshotExceptionName = exception.name ?: @"";
        }
    }
    if (snapshot != nil && saveSuspendSafe && sceneHandle != nil) {
        applicationSuspendSaveAttempted = YES;
        @try {
            void (*sendTwoObjects)(id, SEL, id, id) = (void *)objc_msgSend;
            sendTwoObjects(application,
                           NSSelectorFromString(
                               @"saveSuspendSnapshot:forSceneHandle:"),
                           snapshot,
                           sceneHandle);
            applicationSuspendSaveSucceeded = YES;
        } @catch (NSException *exception) {
            applicationSuspendSaveExceptionName = exception.name ?: @"";
        }
    }
    if (snapshot != nil && !applicationSuspendSaveSucceeded &&
        handleSaveSuspendSafe) {
        handleSuspendSaveAttempted = YES;
        @try {
            void (*sendObjectVoid)(id, SEL, id) = (void *)objc_msgSend;
            sendObjectVoid(sceneHandle,
                           NSSelectorFromString(@"saveSuspendSnapshot:"),
                           snapshot);
            handleSuspendSaveSucceeded = YES;
        } @catch (NSException *exception) {
            handleSuspendSaveExceptionName = exception.name ?: @"";
        }
    }

    if (applicationSuspendSaveSucceeded) {
        route = @"SBApplication-saveSuspendSnapshot-forSceneHandle";
    } else if (handleSuspendSaveSucceeded) {
        route = @"sceneHandle-saveSuspendSnapshot";
    } else if (contextSaveSucceeded) {
        route = @"saveSnapshot-context-only";
    } else if (snapshot != nil) {
        route = @"snapshot-created-no-save-route";
    } else if (context != nil) {
        route = @"context-created-no-save-route";
    } else if (foregroundFlagWritten) {
        route = @"foreground-flag-only";
    }
    NSArray<NSString *> *exceptionNames = @[
        foregroundExceptionName,
        contextExceptionName,
        contextSaveExceptionName,
        snapshotExceptionName,
        applicationSuspendSaveExceptionName,
        handleSuspendSaveExceptionName
    ];
    NSString *exceptionName = @"";
    for (NSString *candidate in exceptionNames) {
        if (candidate.length > 0) {
            exceptionName = candidate;
            break;
        }
    }
    return @{
        @"route": route,
        @"exceptionName": exceptionName,
        @"snapshotReceiver": @"_UIScenePresenter",
        @"presenterClass": scenePresenter == nil ? @"" :
            NSStringFromClass([scenePresenter class]),
        @"presenterAvailable": @(scenePresenter != nil),
        @"foregroundMethodTypes": MFTaskMethodTypes(foregroundMethod),
        @"contextMethodTypes": MFTaskMethodTypes(contextMethod),
        @"snapshotMethodTypes": MFTaskMethodTypes(snapshotMethod),
        @"saveMethodTypes": MFTaskMethodTypes(saveMethod),
        @"saveSuspendMethodTypes": MFTaskMethodTypes(saveSuspendMethod),
        @"handleSaveSuspendMethodTypes":
            MFTaskMethodTypes(handleSaveSuspendMethod),
        @"foregroundFlagWritten": @(foregroundFlagWritten),
        @"contextCreated": @(context != nil),
        @"snapshotCreated": @(snapshot != nil),
        @"contextSaveAttempted": @(contextSaveAttempted),
        @"contextSaveSucceeded": @(contextSaveSucceeded),
        @"applicationSuspendSaveAttempted":
            @(applicationSuspendSaveAttempted),
        @"applicationSuspendSaveSucceeded":
            @(applicationSuspendSaveSucceeded),
        @"handleSuspendSaveAttempted": @(handleSuspendSaveAttempted),
        @"handleSuspendSaveSucceeded": @(handleSuspendSaveSucceeded),
        @"foregroundExceptionName": foregroundExceptionName,
        @"contextExceptionName": contextExceptionName,
        @"contextSaveExceptionName": contextSaveExceptionName,
        @"snapshotExceptionName": snapshotExceptionName,
        @"applicationSuspendSaveExceptionName":
            applicationSuspendSaveExceptionName,
        @"handleSuspendSaveExceptionName":
            handleSuspendSaveExceptionName,
        @"exceptionIsolationEnabled": @YES
    };
}

static NSDictionary<NSString *, id> *MFTaskCurrentSwitcherObservation(void) {
    Class coordinatorClass = NSClassFromString(
        @"SBMainSwitcherControllerCoordinator");
    Method sharedMethod = MFTaskClassMethod(
        coordinatorClass, @"sharedInstanceIfExists");
    if (!MFTaskObjectGetterMethod(sharedMethod)) {
        sharedMethod = MFTaskClassMethod(coordinatorClass, @"sharedInstance");
    }
    id coordinator = nil;
    id activeController = nil;
    Method activeMethod = NULL;
    NSString *exceptionName = @"";
    @try {
        if (MFTaskObjectGetterMethod(sharedMethod)) {
            id (*sendObject)(id, SEL) = (void *)objc_msgSend;
            coordinator = sendObject(coordinatorClass,
                                     method_getName(sharedMethod));
            activeMethod = MFTaskInstanceMethod(
                [coordinator class], @"_activeDisplaySwitcherController");
            if (MFTaskObjectGetterMethod(activeMethod)) {
                activeController = sendObject(
                    coordinator,
                    NSSelectorFromString(
                        @"_activeDisplaySwitcherController")
                );
            }
        }
    } @catch (NSException *exception) {
        exceptionName = exception.name ?: @"";
    }
    return @{
        @"capturedAt": [NSDate date],
        @"coordinatorClass": coordinator == nil ? @"" :
            NSStringFromClass([coordinator class]),
        @"coordinatorToken": MFTaskObjectToken(coordinator),
        @"sharedMethodTypes": MFTaskMethodTypes(sharedMethod),
        @"activeControllerGetterTypes": MFTaskMethodTypes(activeMethod),
        @"activeControllerClass": activeController == nil ? @"" :
            NSStringFromClass([activeController class]),
        @"activeControllerToken": MFTaskObjectToken(activeController),
        @"activeControllerAvailable": @(activeController != nil),
        @"exceptionName": exceptionName,
        @"readOnly": @YES,
        @"presenceDoesNotProveSwitcherVisible": @YES
    };
}

@implementation MFSmallWindowTaskBridge

+ (instancetype)sharedBridge {
    static MFSmallWindowTaskBridge *bridge;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        bridge = [self new];
        bridge.protectedObjects = [NSHashTable hashTableWithOptions:
            NSPointerFunctionsObjectPointerPersonality |
            NSPointerFunctionsWeakMemory];
        bridge.protectedSessions = [NSHashTable hashTableWithOptions:
            NSPointerFunctionsObjectPointerPersonality |
            NSPointerFunctionsWeakMemory];
        bridge.protectedSceneIdentifiers = [NSMutableSet set];
        bridge.sceneProtectionLeases = [NSMutableDictionary dictionary];
        bridge.hookContracts = @{};
        bridge.lastSwitcherSync = @{};
        bridge.lastProtectedSnapshotRefresh = @{};
        bridge.lastLifecycleObservation = @{};
        MFTaskBridgeInstance = bridge;
    });
    return bridge;
}

- (void)installLifecycleHooks {
    if (![NSThread isMainThread]) {
        __weak typeof(self) weakSelf = self;
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf installLifecycleHooks];
        });
        return;
    }
    [self installStableLifecycleHooks];
    [self ensureSwitcherDescriptionHookForTrigger:@"service-start"];
    NSLog(@"[MeiFlow] task-bridge stage=hooks-installed contracts=%@ "
          "switcherState=%@ stableAttemptCompleted=%d",
          self.hookContracts,
          [self switcherHookStateName],
          self.stableLifecycleHooksInstalled);
}

- (void)installStableLifecycleHooks {
    NSAssert([NSThread isMainThread],
             @"Task hook installation must run on the main thread.");
    if (self.stableLifecycleHooksInstalled) {
        return;
    }
    NSMutableDictionary *contracts =
        [self.hookContracts mutableCopy] ?: [NSMutableDictionary dictionary];
    Class transactionClass = NSClassFromString(
        @"SBSceneLayoutWorkspaceTransaction");
    Method prepare = MFTaskInstanceMethod(
        transactionClass, @"_prepareScenesForTransition");
    Method completion = MFTaskInstanceMethod(
        transactionClass, @"_updateScenesForTransitionCompletion");
    BOOL prepareSafe = MFTaskVoidNoArgumentMethod(prepare);
    BOOL completionSafe = MFTaskVoidNoArgumentMethod(completion);
    contracts[@"workspacePrepare"] = @{
        @"types": MFTaskMethodTypes(prepare), @"installed": @(prepareSafe)
    };
    contracts[@"workspaceCompletion"] = @{
        @"types": MFTaskMethodTypes(completion),
        @"installed": @(completionSafe)
    };
    if (prepareSafe) {
        MSHookMessageEx(transactionClass,
                        NSSelectorFromString(@"_prepareScenesForTransition"),
                        (IMP)MFTaskPrepare,
                        (IMP *)&MFTaskOriginalPrepare);
        self.workspacePrepareHookInstalled = YES;
    }
    if (completionSafe) {
        MSHookMessageEx(
            transactionClass,
            NSSelectorFromString(@"_updateScenesForTransitionCompletion"),
            (IMP)MFTaskCompletion,
            (IMP *)&MFTaskOriginalCompletion
        );
        self.workspaceCompletionHookInstalled = YES;
    }

    Class deactivationClass = NSClassFromString(
        @"UIApplicationSceneDeactivationManager");
    Method deactivation = MFTaskInstanceMethod(
        deactivationClass,
        @"_setDeactivationReasons:onScene:withSettings:reason:"
    );
    BOOL deactivationSafe = MFTaskDeactivationMethod(deactivation);
    contracts[@"sceneDeactivation"] = @{
        @"types": MFTaskMethodTypes(deactivation),
        @"installed": @(deactivationSafe)
    };
    if (deactivationSafe) {
        MSHookMessageEx(
            deactivationClass,
            NSSelectorFromString(
                @"_setDeactivationReasons:onScene:withSettings:reason:"
            ),
            (IMP)MFTaskSetDeactivation,
            (IMP *)&MFTaskOriginalSetDeactivation
        );
        self.sceneDeactivationHookInstalled = YES;
    }

    Class springBoardClass = NSClassFromString(@"SpringBoard");
    Method frontDisplayDidChange = MFTaskInstanceMethod(
        springBoardClass, @"frontDisplayDidChange:");
    BOOL frontDisplaySafe =
        MFTaskOneObjectVoidMethod(frontDisplayDidChange);
    contracts[@"frontDisplayDidChange"] = @{
        @"types": MFTaskMethodTypes(frontDisplayDidChange),
        @"installed": @(frontDisplaySafe),
        @"observerOnly": @YES
    };
    if (frontDisplaySafe) {
        MSHookMessageEx(
            springBoardClass,
            NSSelectorFromString(@"frontDisplayDidChange:"),
            (IMP)MFTaskFrontDisplayDidChange,
            (IMP *)&MFTaskOriginalFrontDisplayDidChange
        );
        self.frontDisplayHookInstalled = YES;
    }

    Class sceneHandleClass = NSClassFromString(
        @"SBDeviceApplicationSceneHandle");
    Method didDestroyScene = MFTaskInstanceMethod(
        sceneHandleClass, @"_didDestroyScene:");
    BOOL didDestroySceneSafe = MFTaskOneObjectVoidMethod(didDestroyScene);
    contracts[@"sceneDidDestroy"] = @{
        @"types": MFTaskMethodTypes(didDestroyScene),
        @"installed": @(didDestroySceneSafe),
        @"observerOnly": @YES
    };
    if (didDestroySceneSafe) {
        MSHookMessageEx(
            sceneHandleClass,
            NSSelectorFromString(@"_didDestroyScene:"),
            (IMP)MFTaskDidDestroyScene,
            (IMP *)&MFTaskOriginalDidDestroyScene
        );
        self.sceneDidDestroyHookInstalled = YES;
    }
    self.stableLifecycleHooksInstalled = YES;
    self.hookContracts = [contracts copy];
    self.hooksInstalled = self.switcherHookInstalled ||
        self.workspacePrepareHookInstalled ||
        self.workspaceCompletionHookInstalled ||
        self.sceneDeactivationHookInstalled ||
        self.frontDisplayHookInstalled ||
        self.sceneDidDestroyHookInstalled;
}

- (NSString *)switcherHookStateName {
    if (self.switcherHookInstalled) {
        return @"installed";
    }
    if (self.switcherHookQuarantined) {
        return @"quarantined";
    }
    if (self.switcherHookABIRejected) {
        return @"abi-rejected";
    }
    if (self.switcherHookRetryExhausted) {
        return @"retry-exhausted";
    }
    if (self.switcherHookRetryScheduled) {
        return @"startup-retry-scheduled";
    }
    if (self.switcherHookStartupRetryExhausted) {
        return @"startup-retry-exhausted-event-probe-armed";
    }
    return @"pending";
}

- (void)updateSwitcherHookContract:
    (NSDictionary<NSString *, id> *)contract {
    NSAssert([NSThread isMainThread],
             @"Switcher hook contract must update on the main thread.");
    NSMutableDictionary *contracts =
        [self.hookContracts mutableCopy] ?: [NSMutableDictionary dictionary];
    contracts[@"switcherTransitionDescription"] = contract ?: @{};
    self.hookContracts = [contracts copy];
    self.hooksInstalled = self.switcherHookInstalled ||
        self.workspacePrepareHookInstalled ||
        self.workspaceCompletionHookInstalled ||
        self.sceneDeactivationHookInstalled ||
        self.frontDisplayHookInstalled ||
        self.sceneDidDestroyHookInstalled;
}

- (void)ensureSwitcherDescriptionHookForTrigger:(NSString *)trigger {
    NSString *capturedTrigger = trigger.length > 0 ?
        [trigger copy] : @"unspecified";
    if (![NSThread isMainThread]) {
        __weak typeof(self) weakSelf = self;
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf ensureSwitcherDescriptionHookForTrigger:capturedTrigger];
        });
        return;
    }
    if (self.switcherHookInstalled || self.switcherHookABIRejected ||
        self.switcherHookQuarantined || self.switcherHookRetryExhausted) {
        return;
    }
    BOOL startupTrigger = [capturedTrigger isEqualToString:@"service-start"] ||
        [capturedTrigger hasPrefix:@"startup-retry-"];
    if (startupTrigger && self.switcherHookStartupRetryExhausted) {
        return;
    }
    if (!startupTrigger) {
        NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
        if (self.switcherHookLastEventProbeTime > 0.0 &&
            now - self.switcherHookLastEventProbeTime < 0.25) {
            return;
        }
        self.switcherHookLastEventProbeTime = now;
        if (self.switcherHookEventProbeCount >=
                MFTaskSwitcherHookEventMaximumAttempts) {
            self.switcherHookRetryExhausted = YES;
            self.switcherHookLastFailureReason =
                @"late-event-probe-budget-exhausted";
            MFSystemAppSwitcherSetTransitionObserverContract(
                NO, @"", @"exact-description-abi-retry-exhausted");
            NSLog(@"[MeiFlow] task-bridge "
                  "stage=switcher-hook-retry-exhausted "
                  "trigger=%@ eventAttempts=%lu totalAttempts=%lu state=%@",
                  capturedTrigger,
                  (unsigned long)self.switcherHookEventProbeCount,
                  (unsigned long)self.switcherHookAttemptCount,
                  [self switcherHookStateName]);
            return;
        }
    }
    [self attemptSwitcherDescriptionHookForTrigger:capturedTrigger];
}

- (void)attemptSwitcherDescriptionHookForTrigger:(NSString *)trigger {
    NSAssert([NSThread isMainThread],
             @"Switcher hook attempts must run on the main thread.");
    BOOL startupTrigger = [trigger isEqualToString:@"service-start"] ||
        [trigger hasPrefix:@"startup-retry-"];
    self.switcherHookAttemptCount += 1;
    if (startupTrigger) {
        self.switcherHookStartupAttemptCount += 1;
    } else {
        self.switcherHookEventProbeCount += 1;
    }

    Class eventClass = NSClassFromString(
        @"SBTransitionSwitcherModifierEvent");
    Method exactDescriptionMethod = MFTaskExactInstanceMethod(
        eventClass, @"description");
    Method resolvedDescriptionMethod = NULL;
    Class descriptionOwner = MFTaskInstanceMethodOwner(
        eventClass, @"description", &resolvedDescriptionMethod);
    Method descriptionMethod = exactDescriptionMethod != NULL ?
        exactDescriptionMethod : resolvedDescriptionMethod;
    NSString *types = MFTaskMethodTypes(descriptionMethod);
    unsigned int argumentCount = descriptionMethod == NULL ? 0 :
        method_getNumberOfArguments(descriptionMethod);
    IMP candidateIMP = descriptionMethod == NULL ? NULL :
        method_getImplementation(descriptionMethod);
    BOOL exactClassImplementation = exactDescriptionMethod != NULL;
    BOOL inheritedImplementation = exactDescriptionMethod == NULL &&
        resolvedDescriptionMethod != NULL;
    BOOL inheritedOwnerIsNSObject = inheritedImplementation &&
        descriptionOwner == NSObject.class;
    NSString *descriptionOwnerName = descriptionOwner == Nil ? @"" :
        NSStringFromClass(descriptionOwner);
    BOOL exactABI = descriptionMethod != NULL && argumentCount == 2 &&
        [types isEqualToString:@"@16@0:8"];
    NSMutableDictionary<NSString *, id> *contract =
        [@{
            @"class": @"SBTransitionSwitcherModifierEvent",
            @"selector": @"description",
            @"classAvailable": @(eventClass != Nil),
            @"types": types,
            @"expectedTypes": @"@16@0:8",
            @"argumentCount": @(argumentCount),
            @"exactClassImplementation": @(exactClassImplementation),
            @"inheritedImplementation": @(inheritedImplementation),
            @"implementationOwnerClass": descriptionOwnerName,
            @"inheritedOwnerIsNSObject": @(inheritedOwnerIsNSObject),
            @"descriptionMethodInventory":
                MFTaskDescriptionMethodInventory(eventClass),
            @"implementationAvailable": @(candidateIMP != NULL),
            @"installed": @NO,
            @"authority": @"MainTransition-Prepare-toEnvironmentMode",
            @"attempt": @(self.switcherHookAttemptCount),
            @"startupAttempt": @(self.switcherHookStartupAttemptCount),
            @"eventAttempt": @(self.switcherHookEventProbeCount),
            @"startupMaximum":
                @(MFTaskSwitcherHookStartupMaximumAttempts),
            @"eventMaximum": @(MFTaskSwitcherHookEventMaximumAttempts),
            @"trigger": trigger ?: @"",
            @"mSHookCalled": @(self.switcherHookMSHookCalled),
            @"classAddMethodCalled":
                @(self.switcherHookClassAddMethodCalled),
            @"state": [self switcherHookStateName]
        } mutableCopy];
    NSLog(@"[MeiFlow] task-bridge stage=switcher-hook-attempt "
          "details=%@", contract);

    if (descriptionMethod == NULL || candidateIMP == NULL) {
        NSString *reason = eventClass == Nil ? @"class-unavailable" :
            (descriptionMethod == NULL ? @"resolved-method-unavailable" :
             @"implementation-unavailable");
        self.switcherHookLastFailureReason = reason;
        contract[@"failureReason"] = reason;
        if (startupTrigger && self.switcherHookStartupAttemptCount <
                MFTaskSwitcherHookStartupMaximumAttempts) {
            MFSystemAppSwitcherSetTransitionObserverContract(
                NO, types, @"exact-description-abi-unavailable-retry");
            [self scheduleSwitcherHookRetryWithTrigger:trigger reason:reason];
        } else if (startupTrigger) {
            self.switcherHookStartupRetryExhausted = YES;
            MFSystemAppSwitcherSetTransitionObserverContract(
                NO,
                types,
                @"exact-description-abi-startup-retry-exhausted-"
                 "event-probe-armed"
            );
            NSLog(@"[MeiFlow] task-bridge "
                  "stage=switcher-hook-startup-retry-exhausted "
                  "details=%@", contract);
        } else if (self.switcherHookEventProbeCount >=
                       MFTaskSwitcherHookEventMaximumAttempts) {
            self.switcherHookRetryExhausted = YES;
            MFSystemAppSwitcherSetTransitionObserverContract(
                NO, types, @"exact-description-abi-retry-exhausted");
            NSLog(@"[MeiFlow] task-bridge "
                  "stage=switcher-hook-retry-exhausted details=%@",
                  contract);
        } else {
            MFSystemAppSwitcherSetTransitionObserverContract(
                NO, types, @"exact-description-abi-unavailable-event-probe");
        }
        contract[@"state"] = [self switcherHookStateName];
        [self updateSwitcherHookContract:contract];
        return;
    }

    if (inheritedOwnerIsNSObject) {
        self.switcherHookABIRejected = YES;
        self.switcherHookLastFailureReason =
            @"inherited-description-owner-is-NSObject";
        contract[@"failureReason"] = self.switcherHookLastFailureReason;
        contract[@"state"] = [self switcherHookStateName];
        MFSystemAppSwitcherSetTransitionObserverContract(
            NO, types, @"description-owner-rejected-NSObject");
        [self updateSwitcherHookContract:contract];
        NSLog(@"[MeiFlow] task-bridge "
              "stage=switcher-hook-owner-rejected details=%@",
              contract);
        return;
    }

    if (!exactABI) {
        self.switcherHookABIRejected = YES;
        self.switcherHookLastFailureReason = @"exact-abi-mismatch";
        contract[@"failureReason"] = self.switcherHookLastFailureReason;
        contract[@"state"] = [self switcherHookStateName];
        MFSystemAppSwitcherSetTransitionObserverContract(
            NO, types, @"exact-description-abi-rejected");
        [self updateSwitcherHookContract:contract];
        NSLog(@"[MeiFlow] task-bridge stage=switcher-hook-abi-rejected "
              "details=%@", contract);
        return;
    }

    IMP wrapperIMP = (IMP)MFTaskSwitcherEventDescription;
    if (candidateIMP == wrapperIMP) {
        IMP forwardingIMP = atomic_load_explicit(
            &MFTaskOriginalSwitcherEventDescription,
            memory_order_acquire
        );
        if (forwardingIMP == NULL || forwardingIMP == wrapperIMP) {
            self.switcherHookQuarantined = YES;
            self.switcherHookLastFailureReason =
                @"existing-wrapper-forwarding-target-invalid";
            contract[@"failureReason"] =
                self.switcherHookLastFailureReason;
            contract[@"state"] = [self switcherHookStateName];
            MFSystemAppSwitcherSetTransitionObserverContract(
                NO, types, @"exact-description-hook-quarantined");
            [self updateSwitcherHookContract:contract];
            return;
        }
        self.switcherHookInstalled = YES;
        contract[@"installed"] = @YES;
        contract[@"state"] = [self switcherHookStateName];
        contract[@"forwardingTargetAvailable"] =
            @(forwardingIMP != NULL && forwardingIMP != wrapperIMP);
        MFSystemAppSwitcherSetTransitionObserverContract(
            YES, types, @"exact-description-abi-installed-existing-wrapper");
        [self updateSwitcherHookContract:contract];
        return;
    }

    if (inheritedImplementation) {
        if (self.switcherHookClassAddMethodCalled) {
            self.switcherHookQuarantined = YES;
            self.switcherHookLastFailureReason =
                @"class-add-method-already-consumed-without-verified-install";
            contract[@"failureReason"] =
                self.switcherHookLastFailureReason;
            contract[@"state"] = [self switcherHookStateName];
            MFSystemAppSwitcherSetTransitionObserverContract(
                NO, types, @"subclass-description-override-quarantined");
            [self updateSwitcherHookContract:contract];
            return;
        }

        // Apple runtime guarantees class_addMethod adds a subclass override
        // when the selector is inherited. The owning superclass is never
        // modified, and NSObject ownership was rejected above.
        IMP wrapperIMP = (IMP)MFTaskSwitcherEventDescription;
        atomic_store_explicit(
            &MFTaskOriginalSwitcherEventDescription,
            candidateIMP,
            memory_order_release
        );
        self.switcherHookClassAddMethodCalled = YES;
        BOOL methodAdded = class_addMethod(
            eventClass,
            @selector(description),
            wrapperIMP,
            method_getTypeEncoding(descriptionMethod)
        );
        Method postInstallMethod = MFTaskExactInstanceMethod(
            eventClass, @"description");
        IMP postInstallIMP = postInstallMethod == NULL ? NULL :
            method_getImplementation(postInstallMethod);
        IMP forwardingIMP = atomic_load_explicit(
            &MFTaskOriginalSwitcherEventDescription,
            memory_order_acquire
        );
        BOOL postInstallVerified = methodAdded &&
            postInstallIMP == wrapperIMP && forwardingIMP != NULL &&
            forwardingIMP != wrapperIMP;
        contract[@"classAddMethodCalled"] = @YES;
        contract[@"classAddMethodSucceeded"] = @(methodAdded);
        contract[@"publicationRoute"] = @"subclass-local-override";
        contract[@"postInstallWrapperPublished"] =
            @(postInstallIMP == wrapperIMP);
        contract[@"forwardingTargetAvailable"] =
            @(forwardingIMP != NULL && forwardingIMP != wrapperIMP);
        contract[@"postInstallVerified"] = @(postInstallVerified);
        if (postInstallVerified) {
            self.switcherHookInstalled = YES;
            self.switcherHookRetryScheduled = NO;
            self.switcherHookLastFailureReason = @"";
            contract[@"installed"] = @YES;
            contract[@"state"] = [self switcherHookStateName];
            MFSystemAppSwitcherSetTransitionObserverContract(
                YES,
                types,
                @"inherited-description-subclass-override-installed"
            );
        } else {
            self.switcherHookQuarantined = YES;
            self.switcherHookRetryScheduled = NO;
            self.switcherHookLastFailureReason =
                @"subclass-description-publication-postcheck-failed";
            contract[@"failureReason"] =
                self.switcherHookLastFailureReason;
            contract[@"state"] = [self switcherHookStateName];
            MFSystemAppSwitcherSetTransitionObserverContract(
                NO, types, @"subclass-description-override-quarantined");
        }
        [self updateSwitcherHookContract:contract];
        NSLog(@"[MeiFlow] task-bridge "
              "stage=switcher-hook-install-finished details=%@",
              contract);
        return;
    }

    if (self.switcherHookMSHookCalled) {
        self.switcherHookQuarantined = YES;
        self.switcherHookLastFailureReason =
            @"hook-call-already-consumed-without-verified-install";
        contract[@"failureReason"] = self.switcherHookLastFailureReason;
        contract[@"state"] = [self switcherHookStateName];
        MFSystemAppSwitcherSetTransitionObserverContract(
            NO, types, @"exact-description-hook-quarantined");
        [self updateSwitcherHookContract:contract];
        return;
    }

    // Seed a safe forwarding target before publishing the replacement.  A
    // returned Substrate original supersedes it after the one allowed call.
    atomic_store_explicit(
        &MFTaskOriginalSwitcherEventDescription,
        candidateIMP,
        memory_order_release
    );
    self.switcherHookMSHookCalled = YES;
    IMP returnedOriginal = NULL;
    MSHookMessageEx(
        eventClass,
        @selector(description),
        wrapperIMP,
        &returnedOriginal
    );
    if (returnedOriginal != NULL && returnedOriginal != wrapperIMP) {
        atomic_store_explicit(
            &MFTaskOriginalSwitcherEventDescription,
            returnedOriginal,
            memory_order_release
        );
    }
    Method postInstallMethod = MFTaskExactInstanceMethod(
        eventClass, @"description");
    IMP postInstallIMP = postInstallMethod == NULL ? NULL :
        method_getImplementation(postInstallMethod);
    IMP forwardingIMP = atomic_load_explicit(
        &MFTaskOriginalSwitcherEventDescription,
        memory_order_acquire
    );
    BOOL postInstallVerified = returnedOriginal != NULL &&
        returnedOriginal != wrapperIMP && postInstallIMP == wrapperIMP &&
        forwardingIMP != NULL && forwardingIMP != wrapperIMP;
    contract[@"mSHookCalled"] = @YES;
    contract[@"returnedOriginalAvailable"] =
        @(returnedOriginal != NULL && returnedOriginal != wrapperIMP);
    contract[@"postInstallWrapperPublished"] =
        @(postInstallIMP == wrapperIMP);
    contract[@"forwardingTargetAvailable"] =
        @(forwardingIMP != NULL && forwardingIMP != wrapperIMP);
    contract[@"postInstallVerified"] = @(postInstallVerified);
    if (postInstallVerified) {
        self.switcherHookInstalled = YES;
        self.switcherHookRetryScheduled = NO;
        self.switcherHookLastFailureReason = @"";
        contract[@"installed"] = @YES;
        contract[@"state"] = [self switcherHookStateName];
        MFSystemAppSwitcherSetTransitionObserverContract(
            YES, types, @"exact-description-abi-installed");
    } else {
        self.switcherHookQuarantined = YES;
        self.switcherHookRetryScheduled = NO;
        self.switcherHookLastFailureReason =
            @"hook-publication-postcheck-failed";
        contract[@"failureReason"] = self.switcherHookLastFailureReason;
        contract[@"state"] = [self switcherHookStateName];
        MFSystemAppSwitcherSetTransitionObserverContract(
            NO, types, @"exact-description-hook-quarantined");
    }
    [self updateSwitcherHookContract:contract];
    NSLog(@"[MeiFlow] task-bridge "
          "stage=switcher-hook-install-finished details=%@", contract);
}

- (void)scheduleSwitcherHookRetryWithTrigger:(NSString *)trigger
                                       reason:(NSString *)reason {
    NSAssert([NSThread isMainThread],
             @"Switcher hook retry scheduling must run on the main thread.");
    if (self.switcherHookRetryScheduled || self.switcherHookInstalled ||
        self.switcherHookABIRejected || self.switcherHookQuarantined ||
        self.switcherHookStartupRetryExhausted ||
        self.switcherHookStartupAttemptCount >=
            MFTaskSwitcherHookStartupMaximumAttempts) {
        return;
    }
    static NSTimeInterval const delays[] = {0.25, 0.50, 1.0, 2.0, 4.0};
    NSUInteger delayIndex = self.switcherHookStartupAttemptCount == 0 ? 0 :
        MIN(self.switcherHookStartupAttemptCount - 1,
            (sizeof(delays) / sizeof(delays[0])) - 1);
    NSTimeInterval delay = delays[delayIndex];
    NSUInteger nextAttempt = self.switcherHookStartupAttemptCount + 1;
    NSString *nextTrigger = [NSString stringWithFormat:
        @"startup-retry-%lu", (unsigned long)nextAttempt];
    self.switcherHookRetryScheduled = YES;
    NSLog(@"[MeiFlow] task-bridge "
          "stage=switcher-hook-retry-scheduled "
          "trigger=%@ nextTrigger=%@ delay=%.2f reason=%@ "
          "startupAttempt=%lu startupMaximum=%lu",
          trigger ?: @"", nextTrigger, delay, reason ?: @"",
          (unsigned long)self.switcherHookStartupAttemptCount,
          (unsigned long)MFTaskSwitcherHookStartupMaximumAttempts);
    __weak typeof(self) weakSelf = self;
    dispatch_after(
        dispatch_time(DISPATCH_TIME_NOW,
                      (int64_t)(delay * (NSTimeInterval)NSEC_PER_SEC)),
        dispatch_get_main_queue(),
        ^{
            __strong typeof(weakSelf) self = weakSelf;
            if (self == nil) {
                return;
            }
            self.switcherHookRetryScheduled = NO;
            [self ensureSwitcherDescriptionHookForTrigger:nextTrigger];
        }
    );
}

- (void)beginProtectingSession:(id<MFHostedSceneSession>)session {
    if (session == nil ||
        ![session respondsToSelector:@selector(sceneObject)]) {
        return;
    }
    id scene = session.sceneObject;
    id handle = [session respondsToSelector:@selector(sceneHandleObject)]
        ? session.sceneHandleObject : nil;
    id entity = [session respondsToSelector:@selector(sceneEntityObject)]
        ? session.sceneEntityObject : nil;
    NSString *identifier =
        [session respondsToSelector:@selector(sceneIdentifierValue)]
            ? session.sceneIdentifierValue : MFTaskSceneIdentifier(scene);
    for (id object in @[scene ?: NSNull.null,
                        handle ?: NSNull.null,
                        entity ?: NSNull.null]) {
        if (object != NSNull.null) {
            [self.protectedObjects addObject:object];
        }
    }
    if (identifier.length > 0) {
        [self.protectedSceneIdentifiers addObject:identifier];
    }
    [self.protectedSessions addObject:session];
}

- (void)stopProtectingSession:(id<MFHostedSceneSession>)session {
    if (session == nil) {
        return;
    }
    id scene = [session respondsToSelector:@selector(sceneObject)]
        ? session.sceneObject : nil;
    id handle = [session respondsToSelector:@selector(sceneHandleObject)]
        ? session.sceneHandleObject : nil;
    id entity = [session respondsToSelector:@selector(sceneEntityObject)]
        ? session.sceneEntityObject : nil;
    for (id object in @[scene ?: NSNull.null,
                        handle ?: NSNull.null,
                        entity ?: NSNull.null]) {
        if (object != NSNull.null) {
            [self.protectedObjects removeObject:object];
        }
    }
    NSString *identifier =
        [session respondsToSelector:@selector(sceneIdentifierValue)]
            ? session.sceneIdentifierValue : MFTaskSceneIdentifier(scene);
    if (identifier.length > 0) {
        [self.protectedSceneIdentifiers removeObject:identifier];
    }
    [self.protectedSessions removeObject:session];
}

- (NSString *)beginProtectingSceneObject:(id)scene
                         sceneIdentifier:(NSString *)sceneIdentifier
                                  reason:(NSString *)reason {
    if (!NSThread.isMainThread || scene == nil ||
        sceneIdentifier.length == 0 || !self.stableLifecycleHooksInstalled) {
        return nil;
    }
    NSString *resolvedIdentifier = MFTaskSceneIdentifier(scene);
    if (resolvedIdentifier.length == 0 ||
        ![resolvedIdentifier isEqualToString:sceneIdentifier]) {
        return nil;
    }
    NSString *token = NSUUID.UUID.UUIDString;
    MFTaskSceneProtectionLease *lease = [MFTaskSceneProtectionLease new];
    lease.scene = scene;
    lease.sceneIdentifier = sceneIdentifier;
    lease.token = token;
    self.sceneProtectionLeases[token] = lease;
    [self.protectedObjects addObject:scene];
    [self.protectedSceneIdentifiers addObject:sceneIdentifier];
    NSLog(@"[MeiFlow] task-bridge stage=scene-protection-began-v160 token=%@ scene=%@ sceneIdentifier=%@ reason=%@ leaseCount=%lu protectedObjectCount=%lu protectedSessionCount=%lu hooksInstalled=1 mutation=exact-scene-background-suppression",
          token,
          MFTaskObjectToken(scene),
          sceneIdentifier,
          reason ?: @"",
          (unsigned long)self.sceneProtectionLeases.count,
          (unsigned long)self.protectedObjects.count,
          (unsigned long)self.protectedSessions.count);
    return token;
}

- (BOOL)stopProtectingSceneLeaseToken:(NSString *)token
                               reason:(NSString *)reason {
    if (!NSThread.isMainThread || token.length == 0) {
        return NO;
    }
    MFTaskSceneProtectionLease *lease = self.sceneProtectionLeases[token];
    if (lease == nil || ![lease.token isEqualToString:token]) {
        return NO;
    }
    id scene = lease.scene;
    NSString *sceneIdentifier = lease.sceneIdentifier ?: @"";
    [self.sceneProtectionLeases removeObjectForKey:token];

    BOOL protectedByAnotherLease = NO;
    BOOL sceneProtectedByAnotherLease = NO;
    BOOL identifierProtectedByAnotherLease = NO;
    for (MFTaskSceneProtectionLease *candidate in
            self.sceneProtectionLeases.allValues) {
        if (scene != nil && candidate.scene == scene) {
            sceneProtectedByAnotherLease = YES;
        }
        if (sceneIdentifier.length > 0 &&
            [candidate.sceneIdentifier isEqualToString:sceneIdentifier]) {
            identifierProtectedByAnotherLease = YES;
        }
    }
    protectedByAnotherLease = sceneProtectedByAnotherLease ||
        identifierProtectedByAnotherLease;

    BOOL protectedBySession = NO;
    BOOL sceneProtectedBySession = NO;
    BOOL identifierProtectedBySession = NO;
    for (id<MFHostedSceneSession> session in
            self.protectedSessions.allObjects) {
        id sessionScene = [session respondsToSelector:@selector(sceneObject)] ?
            session.sceneObject : nil;
        NSString *sessionIdentifier = [session respondsToSelector:
                @selector(sceneIdentifierValue)] ?
            session.sceneIdentifierValue : MFTaskSceneIdentifier(sessionScene);
        if (scene != nil && sessionScene == scene) {
            sceneProtectedBySession = YES;
        }
        if (sceneIdentifier.length > 0 &&
            [sessionIdentifier isEqualToString:sceneIdentifier]) {
            identifierProtectedBySession = YES;
        }
    }
    protectedBySession = sceneProtectedBySession ||
        identifierProtectedBySession;

    if (scene != nil && !sceneProtectedByAnotherLease &&
        !sceneProtectedBySession) {
        [self.protectedObjects removeObject:scene];
    }
    if (sceneIdentifier.length > 0 &&
        !identifierProtectedByAnotherLease &&
        !identifierProtectedBySession) {
        [self.protectedSceneIdentifiers removeObject:sceneIdentifier];
    }
    NSLog(@"[MeiFlow] task-bridge stage=scene-protection-ended-v160 token=%@ scene=%@ sceneIdentifier=%@ reason=%@ protectedByAnotherLease=%d protectedBySession=%d remainingLeaseCount=%lu protectedObjectCount=%lu protectedSessionCount=%lu mutation=exact-scene-background-suppression-ended",
          token,
          MFTaskObjectToken(scene),
          sceneIdentifier,
          reason ?: @"",
          protectedByAnotherLease,
          protectedBySession,
          (unsigned long)self.sceneProtectionLeases.count,
          (unsigned long)self.protectedObjects.count,
          (unsigned long)self.protectedSessions.count);
    return YES;
}

- (NSDictionary<NSString *, id> *)refreshProtectedSessionSnapshotsForTrigger:
        (NSString *)trigger {
    if (![NSThread isMainThread]) {
        __weak typeof(self) weakSelf = self;
        NSString *copiedTrigger = [trigger copy] ?: @"off-main";
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf refreshProtectedSessionSnapshotsForTrigger:copiedTrigger];
        });
        return @{
            @"trigger": copiedTrigger,
            @"route": @"scheduled-on-main",
            @"snapshotOnly": @YES
        };
    }

    NSArray<id<MFHostedSceneSession>> *sessions =
        self.protectedSessions.allObjects ?: @[];
    if (sessions.count == 0) {
        return @{
            @"trigger": trigger ?: @"",
            @"route": @"no-protected-session",
            @"snapshotOnly": @YES
        };
    }

    NSTimeInterval now = NSProcessInfo.processInfo.systemUptime;
    NSTimeInterval elapsed = self.protectedSnapshotRefreshTime <= 0.0 ?
        DBL_MAX : now - self.protectedSnapshotRefreshTime;
    if (self.protectedSnapshotRefreshInProgress || elapsed < 0.25) {
        NSDictionary<NSString *, id> *coalesced = @{
            @"trigger": trigger ?: @"",
            @"route": self.protectedSnapshotRefreshInProgress ?
                @"refresh-in-progress" : @"coalesced-close-trigger",
            @"elapsed": @(elapsed == DBL_MAX ? -1.0 : elapsed),
            @"generation": @(self.protectedSnapshotRefreshGeneration),
            @"protectedSessionCount": @(sessions.count),
            @"snapshotOnly": @YES
        };
        NSLog(@"[MeiFlow] task-bridge stage=protected-snapshot-refresh-coalesced details=%@",
              coalesced);
        return coalesced;
    }

    self.protectedSnapshotRefreshTime = now;
    self.protectedSnapshotRefreshGeneration += 1;
    NSUInteger generation = self.protectedSnapshotRefreshGeneration;
    self.protectedSnapshotRefreshInProgress = YES;
    NSMutableArray<NSDictionary<NSString *, id> *> *results =
        [NSMutableArray arrayWithCapacity:sessions.count];
    @try {
        for (id<MFHostedSceneSession> session in sessions) {
            id scene = [session respondsToSelector:@selector(sceneObject)] ?
                session.sceneObject : nil;
            id sceneHandle =
                [session respondsToSelector:@selector(sceneHandleObject)] ?
                    session.sceneHandleObject : nil;
            id scenePresenter =
                [session respondsToSelector:@selector(scenePresenterObject)] ?
                    session.scenePresenterObject : nil;
            id application =
                [session respondsToSelector:@selector(applicationObject)] ?
                    session.applicationObject : nil;
            NSString *sceneIdentifier =
                [session respondsToSelector:@selector(sceneIdentifierValue)] ?
                    session.sceneIdentifierValue :
                    MFTaskSceneIdentifier(scene);
            NSString *bundleIdentifier =
                [session respondsToSelector:@selector(bundleIdentifier)] ?
                    session.bundleIdentifier : @"";
            NSDictionary<NSString *, id> *snapshot =
                MFTaskPersistSuspendSnapshot(
                    scenePresenter, sceneHandle, application);
            [results addObject:@{
                @"bundleIdentifier": bundleIdentifier ?: @"",
                @"sceneIdentifier": sceneIdentifier ?: @"",
                @"route": snapshot[@"route"] ?: @"",
                @"exceptionName": snapshot[@"exceptionName"] ?: @"",
                @"presenterAvailable":
                    snapshot[@"presenterAvailable"] ?: @NO,
                @"foregroundFlagWritten":
                    snapshot[@"foregroundFlagWritten"] ?: @NO,
                @"contextCreated": snapshot[@"contextCreated"] ?: @NO,
                @"snapshotCreated": snapshot[@"snapshotCreated"] ?: @NO,
                @"contextSaveAttempted":
                    snapshot[@"contextSaveAttempted"] ?: @NO,
                @"contextSaveSucceeded":
                    snapshot[@"contextSaveSucceeded"] ?: @NO,
                @"applicationSuspendSaveAttempted":
                    snapshot[@"applicationSuspendSaveAttempted"] ?: @NO,
                @"applicationSuspendSaveSucceeded":
                    snapshot[@"applicationSuspendSaveSucceeded"] ?: @NO,
                @"handleSuspendSaveAttempted":
                    snapshot[@"handleSuspendSaveAttempted"] ?: @NO,
                @"handleSuspendSaveSucceeded":
                    snapshot[@"handleSuspendSaveSucceeded"] ?: @NO,
                @"contextSaveExceptionName":
                    snapshot[@"contextSaveExceptionName"] ?: @"",
                @"snapshotExceptionName":
                    snapshot[@"snapshotExceptionName"] ?: @"",
                @"applicationSuspendSaveExceptionName":
                    snapshot[@"applicationSuspendSaveExceptionName"] ?: @"",
                @"handleSuspendSaveExceptionName":
                    snapshot[@"handleSuspendSaveExceptionName"] ?: @"",
                @"exceptionIsolationEnabled":
                    snapshot[@"exceptionIsolationEnabled"] ?: @NO,
                @"saveMethodTypes": snapshot[@"saveMethodTypes"] ?: @"",
                @"saveSuspendMethodTypes":
                    snapshot[@"saveSuspendMethodTypes"] ?: @"",
                // The runtime method encoding only proves an object argument;
                // it does not prove the private completion block's signature.
                // Keep nil rather than guessing a callable block ABI.
                @"completionOmittedByContract": @YES
            }];
        }
    } @finally {
        self.protectedSnapshotRefreshInProgress = NO;
    }
    self.lastProtectedSnapshotRefresh = @{
        @"trigger": trigger ?: @"",
        @"route": @"snapshot-only-refresh-attempted",
        @"generation": @(generation),
        @"protectedSessionCount": @(sessions.count),
        @"snapshotOnly": @YES,
        @"taskExistenceMutationPerformed": @NO,
        @"switcherOrderMutationPerformed": @NO,
        @"results": [results copy]
    };
    NSLog(@"[MeiFlow] task-bridge stage=protected-snapshot-refresh details=%@",
          self.lastProtectedSnapshotRefresh);
    return self.lastProtectedSnapshotRefresh;
}

- (NSDictionary<NSString *, id> *)persistSwitcherTaskForSession:
        (id<MFHostedSceneSession>)session
                                                 reason:(NSString *)reason {
    // Keep the historical selector's observable semantics intact.  New
    // lifecycle call sites use the policy-bearing API and normally choose
    // SnapshotOnly.
    return [self persistSwitcherTaskForSession:session
                                        reason:reason
                                        policy:
        MFSmallWindowTaskPersistencePolicyExplicitSwitcherOrder];
}

- (NSDictionary<NSString *, id> *)persistSwitcherTaskForSession:
        (id<MFHostedSceneSession>)session
                                                 reason:(NSString *)reason
                                                 policy:
        (MFSmallWindowTaskPersistencePolicy)policy {
    BOOL policyValid =
        policy == MFSmallWindowTaskPersistencePolicySnapshotOnly ||
        policy ==
            MFSmallWindowTaskPersistencePolicyEnsureSwitcherTaskExists ||
        policy ==
            MFSmallWindowTaskPersistencePolicyExplicitSwitcherOrder;
    // Unknown policy values are fail-closed: snapshot persistence remains
    // available but no switcher mutation is permitted.
    MFSmallWindowTaskPersistencePolicy effectivePolicy = policyValid
        ? policy : MFSmallWindowTaskPersistencePolicySnapshotOnly;
    BOOL allowsTaskExistenceMutation =
        MFSmallWindowTaskPolicyAllowsTaskExistenceMutation(effectivePolicy);
    BOOL allowsSwitcherOrderMutation =
        MFSmallWindowTaskPolicyAllowsSwitcherOrderMutation(effectivePolicy);
    id scene = [session respondsToSelector:@selector(sceneObject)]
        ? session.sceneObject : nil;
    id sceneHandle = [session respondsToSelector:@selector(sceneHandleObject)]
        ? session.sceneHandleObject : nil;
    id scenePresenter =
        [session respondsToSelector:@selector(scenePresenterObject)]
            ? session.scenePresenterObject : nil;
    id application = [session respondsToSelector:@selector(applicationObject)]
        ? session.applicationObject : nil;
    NSString *sceneIdentifier =
        [session respondsToSelector:@selector(sceneIdentifierValue)]
            ? session.sceneIdentifierValue : MFTaskSceneIdentifier(scene);
    NSString *bundleIdentifier = session.bundleIdentifier ?: @"";

    Method displayItemGetter = MFTaskInstanceMethod(
        [sceneHandle class], @"displayItemRepresentation");
    Method windowSceneGetter = MFTaskInstanceMethod(
        [sceneHandle class], @"_windowScene");
    BOOL displayItemGetterSafe =
        MFTaskObjectGetterMethod(displayItemGetter);
    BOOL windowSceneGetterSafe = MFTaskObjectGetterMethod(windowSceneGetter);
    id displayItem = nil;
    id windowScene = nil;
    NSString *displayItemSource =
        effectivePolicy == MFSmallWindowTaskPersistencePolicySnapshotOnly
            ? @"not-requested-by-policy" : @"unavailable";
    if (effectivePolicy !=
        MFSmallWindowTaskPersistencePolicySnapshotOnly) {
        @try {
            if (displayItemGetterSafe) {
                displayItem = MFTaskObjectGetter(
                    sceneHandle, @"displayItemRepresentation");
                if (displayItem != nil) {
                    displayItemSource = @"scene-handle-display-item";
                }
            }
            if (windowSceneGetterSafe) {
                windowScene = MFTaskObjectGetter(sceneHandle, @"_windowScene");
            }
        } @catch (__unused NSException *exception) {
            displayItem = nil;
            windowScene = nil;
            displayItemSource = @"handle-getter-exception";
        }
    }

    Class displayItemClass = NSClassFromString(@"SBDisplayItem");
    Method itemMethod = MFTaskClassMethod(
        displayItemClass,
        @"applicationDisplayItemWithBundleIdentifier:sceneIdentifier:"
    );
    Class coordinatorClass = NSClassFromString(
        @"SBMainSwitcherControllerCoordinator");
    Method sharedMethod = MFTaskClassMethod(
        coordinatorClass, @"sharedInstanceIfExists");
    if (!MFTaskObjectGetterMethod(sharedMethod)) {
        sharedMethod = MFTaskClassMethod(coordinatorClass, @"sharedInstance");
    }
    BOOL itemContract = itemMethod != NULL &&
        method_getNumberOfArguments(itemMethod) == 4;
    if (itemContract) {
        char *returnType = method_copyReturnType(itemMethod);
        char *bundleType = method_copyArgumentType(itemMethod, 2);
        char *sceneIdentifierType = method_copyArgumentType(itemMethod, 3);
        itemContract = returnType != NULL && returnType[0] == '@' &&
            bundleType != NULL && bundleType[0] == '@' &&
            sceneIdentifierType != NULL && sceneIdentifierType[0] == '@';
        free(returnType);
        free(bundleType);
        free(sceneIdentifierType);
    }
    if (effectivePolicy !=
            MFSmallWindowTaskPersistencePolicySnapshotOnly &&
        displayItem == nil && bundleIdentifier.length > 0 &&
        sceneIdentifier.length > 0 && itemContract) {
        @try {
            id (*sendTwoObjects)(id, SEL, id, id) = (void *)objc_msgSend;
            displayItem = sendTwoObjects(
                displayItemClass,
                NSSelectorFromString(
                    @"applicationDisplayItemWithBundleIdentifier:sceneIdentifier:"
                ),
                bundleIdentifier,
                sceneIdentifier
            );
            if (displayItem != nil) {
                displayItemSource = @"SBDisplayItem-factory";
            }
        } @catch (__unused NSException *exception) {
            displayItemSource = @"display-item-factory-exception";
        }
    }

    id coordinator = nil;
    NSString *route = effectivePolicy ==
            MFSmallWindowTaskPersistencePolicySnapshotOnly
        ? (policyValid ? @"snapshot-only" :
                         @"invalid-policy-snapshot-only")
        : @"unavailable";
    NSString *exceptionName = @"";
    BOOL existingLayoutChecked = NO;
    BOOL hasExistingLayout = NO;
    BOOL taskExistenceMutationPerformed = NO;
    BOOL switcherOrderMutationPerformed = NO;
    id existingLayout = nil;
    id activeDisplaySwitcherController = nil;
    id recentAppLayouts = nil;
    NSDictionary<NSString *, id> *snapshotPersistence =
        MFTaskPersistSuspendSnapshot(
            scenePresenter, sceneHandle, application);

    if (effectivePolicy !=
            MFSmallWindowTaskPersistencePolicySnapshotOnly &&
        MFTaskObjectGetterMethod(sharedMethod)) {
        @try {
            id (*sendObject)(id, SEL) = (void *)objc_msgSend;
            coordinator = sendObject(
                coordinatorClass,
                method_getName(sharedMethod)
            );
        } @catch (NSException *exception) {
            exceptionName = exception.name ?: @"";
            route = @"coordinator-exception";
        }
    }

    Class liveCoordinatorClass = coordinator == nil ? Nil : [coordinator class];
    Method hasLayoutMethod = MFTaskInstanceMethod(
        liveCoordinatorClass, @"hasAppLayoutForDisplayItem:");
    Method layoutLookupMethod = MFTaskInstanceMethod(
        liveCoordinatorClass, @"_appLayoutContainingDisplayItem:");
    Method bringFrontMethod = MFTaskInstanceMethod(
        liveCoordinatorClass, @"_addAppLayoutToFront:");
    Method bringFrontRemoveMethod = MFTaskInstanceMethod(
        liveCoordinatorClass, @"_addAppLayoutToFront:removeAppLayout:");
    Method recentLayoutsMethod = MFTaskInstanceMethod(
        liveCoordinatorClass, @"recentAppLayouts");
    Method addWindowSceneMethod = MFTaskInstanceMethod(
        liveCoordinatorClass,
        @"addAppLayoutForDisplayItem:windowScene:completion:");
    Method addCenterWindowSceneMethod = MFTaskInstanceMethod(
        liveCoordinatorClass,
        @"addCenterRoleAppLayoutForDisplayItem:windowScene:completion:");
    Method activeControllerMethod = MFTaskInstanceMethod(
        liveCoordinatorClass, @"_activeDisplaySwitcherController");
    Method recentAddToFrontMethod = NULL;
    Method activeControllerAddMethod = NULL;

    if (displayItem != nil && coordinator != nil &&
        ![route isEqualToString:@"coordinator-exception"]) {
        @try {
            if (MFTaskOneObjectBoolMethod(hasLayoutMethod)) {
                BOOL (*sendBool)(id, SEL, id) = (void *)objc_msgSend;
                existingLayoutChecked = YES;
                hasExistingLayout = sendBool(
                    coordinator,
                    NSSelectorFromString(@"hasAppLayoutForDisplayItem:"),
                    displayItem
                );
            }

            if (hasExistingLayout) {
                if (!allowsSwitcherOrderMutation) {
                    // Presence synchronization is intentionally idempotent:
                    // an existing AppLayout is left at its current position.
                    route = @"existing-layout-order-preserved";
                } else {
                    if (MFTaskOneObjectObjectMethod(layoutLookupMethod)) {
                        id (*sendObjectArgument)(id, SEL, id) =
                            (void *)objc_msgSend;
                        existingLayout = sendObjectArgument(
                            coordinator,
                            NSSelectorFromString(
                                @"_appLayoutContainingDisplayItem:"),
                            displayItem
                        );
                    }
                    if (existingLayout != nil &&
                        MFTaskOneObjectVoidMethod(bringFrontMethod)) {
                        void (*sendObjectVoid)(id, SEL, id) =
                            (void *)objc_msgSend;
                        sendObjectVoid(
                            coordinator,
                            NSSelectorFromString(@"_addAppLayoutToFront:"),
                            existingLayout
                        );
                        switcherOrderMutationPerformed = YES;
                        route = @"existing-layout-_addAppLayoutToFront:";
                    } else if (existingLayout != nil &&
                               MFTaskTwoObjectVoidMethod(
                                   bringFrontRemoveMethod)) {
                        void (*sendTwoObjectsVoid)(id, SEL, id, id) =
                            (void *)objc_msgSend;
                        sendTwoObjectsVoid(
                            coordinator,
                            NSSelectorFromString(
                                @"_addAppLayoutToFront:removeAppLayout:"),
                            existingLayout,
                            nil
                        );
                        switcherOrderMutationPerformed = YES;
                        route = @"existing-layout-_addAppLayoutToFront:removeAppLayout:";
                    } else if (existingLayout != nil &&
                               MFTaskObjectGetterMethod(recentLayoutsMethod)) {
                        id (*sendObject)(id, SEL) = (void *)objc_msgSend;
                        recentAppLayouts = sendObject(
                            coordinator,
                            NSSelectorFromString(@"recentAppLayouts")
                        );
                        recentAddToFrontMethod = MFTaskInstanceMethod(
                            [recentAppLayouts class], @"addToFront:");
                        if (MFTaskOneObjectVoidMethod(
                                recentAddToFrontMethod)) {
                            void (*sendObjectVoid)(id, SEL, id) =
                                (void *)objc_msgSend;
                            sendObjectVoid(
                                recentAppLayouts,
                                NSSelectorFromString(@"addToFront:"),
                                existingLayout
                            );
                            switcherOrderMutationPerformed = YES;
                            route = @"existing-layout-recentAppLayouts-addToFront:";
                        }
                    }
                    if ([route isEqualToString:@"unavailable"]) {
                        route = existingLayout == nil ?
                            @"existing-layout-object-unavailable" :
                            @"existing-layout-move-route-unavailable";
                    }
                }
            } else if (!existingLayoutChecked) {
                // Never create a duplicate AppLayout when the live receiver
                // did not expose the exact bool(object) presence ABI.
                route = @"task-presence-check-unavailable";
            } else if (!allowsTaskExistenceMutation) {
                route = @"missing-layout-mutation-blocked-by-policy";
            } else {
                void (^completion)(void) = ^{
                    NSLog(@"[MeiFlow] task-bridge stage=switcher-layout-completion bundle=%@ scene=%@",
                          bundleIdentifier, sceneIdentifier);
                };
                if (windowScene != nil &&
                    MFTaskThreeObjectVoidMethod(addWindowSceneMethod)) {
                    void (*sendAdd)(id, SEL, id, id, id) =
                        (void *)objc_msgSend;
                    sendAdd(
                        coordinator,
                        NSSelectorFromString(
                            @"addAppLayoutForDisplayItem:windowScene:completion:"),
                        displayItem,
                        windowScene,
                        completion
                    );
                    taskExistenceMutationPerformed = YES;
                    route = @"addAppLayoutForDisplayItem:windowScene:completion:";
                } else if (windowScene != nil &&
                           MFTaskThreeObjectVoidMethod(
                               addCenterWindowSceneMethod)) {
                    void (*sendAdd)(id, SEL, id, id, id) =
                        (void *)objc_msgSend;
                    sendAdd(
                        coordinator,
                        NSSelectorFromString(
                            @"addCenterRoleAppLayoutForDisplayItem:windowScene:completion:"),
                        displayItem,
                        windowScene,
                        completion
                    );
                    taskExistenceMutationPerformed = YES;
                    route = @"addCenterRoleAppLayoutForDisplayItem:windowScene:completion:";
                }

                if ([route isEqualToString:@"unavailable"] &&
                    MFTaskObjectGetterMethod(activeControllerMethod)) {
                    id (*sendObject)(id, SEL) = (void *)objc_msgSend;
                    activeDisplaySwitcherController = sendObject(
                        coordinator,
                        NSSelectorFromString(
                            @"_activeDisplaySwitcherController")
                    );
                    activeControllerAddMethod = MFTaskInstanceMethod(
                        [activeDisplaySwitcherController class],
                        @"addAppLayoutForDisplayItem:completion:"
                    );
                    if (activeDisplaySwitcherController != nil &&
                        MFTaskTwoObjectVoidMethod(
                            activeControllerAddMethod)) {
                        void (*sendAdd)(id, SEL, id, id) =
                            (void *)objc_msgSend;
                        sendAdd(
                            activeDisplaySwitcherController,
                            NSSelectorFromString(
                                @"addAppLayoutForDisplayItem:completion:"),
                            displayItem,
                            completion
                        );
                        taskExistenceMutationPerformed = YES;
                        route = @"active-display-switcher-addAppLayoutForDisplayItem:completion:";
                    }
                }
                if ([route isEqualToString:@"unavailable"]) {
                    route = windowScene == nil ?
                        @"window-scene-unavailable" :
                        @"new-layout-add-route-unavailable";
                }
            }
        } @catch (NSException *exception) {
            exceptionName = exception.name ?: @"";
            route = @"exception";
        }
    }

    NSDictionary<NSString *, id> *routeContracts = @{
        @"displayItemRepresentation": @{
            @"types": MFTaskMethodTypes(displayItemGetter),
            @"safe": @(displayItemGetterSafe)
        },
        @"windowScene": @{
            @"selector": @"_windowScene",
            @"types": MFTaskMethodTypes(windowSceneGetter),
            @"safe": @(windowSceneGetterSafe)
        },
        @"hasAppLayout": @{
            @"types": MFTaskMethodTypes(hasLayoutMethod),
            @"safe": @(MFTaskOneObjectBoolMethod(hasLayoutMethod))
        },
        @"appLayoutLookup": @{
            @"types": MFTaskMethodTypes(layoutLookupMethod),
            @"safe": @(MFTaskOneObjectObjectMethod(layoutLookupMethod))
        },
        @"bringLayoutFront": @{
            @"types": MFTaskMethodTypes(bringFrontMethod),
            @"safe": @(MFTaskOneObjectVoidMethod(bringFrontMethod)),
            @"permittedByPolicy": @(allowsSwitcherOrderMutation)
        },
        @"bringLayoutFrontRemoving": @{
            @"types": MFTaskMethodTypes(bringFrontRemoveMethod),
            @"safe": @(MFTaskTwoObjectVoidMethod(bringFrontRemoveMethod)),
            @"permittedByPolicy": @(allowsSwitcherOrderMutation)
        },
        @"recentAppLayouts": @{
            @"types": MFTaskMethodTypes(recentLayoutsMethod),
            @"safe": @(MFTaskObjectGetterMethod(recentLayoutsMethod))
        },
        @"recentAddToFront": @{
            @"types": MFTaskMethodTypes(recentAddToFrontMethod),
            @"safe": @(MFTaskOneObjectVoidMethod(recentAddToFrontMethod)),
            @"permittedByPolicy": @(allowsSwitcherOrderMutation)
        },
        @"addLayoutWithWindowScene": @{
            @"types": MFTaskMethodTypes(addWindowSceneMethod),
            @"safe": @(MFTaskThreeObjectVoidMethod(addWindowSceneMethod)),
            @"permittedByPolicy": @(allowsTaskExistenceMutation)
        },
        @"addCenterLayoutWithWindowScene": @{
            @"types": MFTaskMethodTypes(addCenterWindowSceneMethod),
            @"safe": @(MFTaskThreeObjectVoidMethod(
                addCenterWindowSceneMethod)),
            @"permittedByPolicy": @(allowsTaskExistenceMutation)
        },
        @"activeDisplaySwitcherController": @{
            @"types": MFTaskMethodTypes(activeControllerMethod),
            @"safe": @(MFTaskObjectGetterMethod(activeControllerMethod))
        },
        @"activeControllerAddLayout": @{
            @"types": MFTaskMethodTypes(activeControllerAddMethod),
            @"safe": @(MFTaskTwoObjectVoidMethod(
                activeControllerAddMethod)),
            @"permittedByPolicy": @(allowsTaskExistenceMutation)
        }
    };
    self.lastSwitcherSync = @{
        @"policy": MFTaskPersistencePolicyName(policy),
        @"effectivePolicy":
            MFTaskPersistencePolicyName(effectivePolicy),
        @"requestedPolicyValue": @(policy),
        @"policyValid": @(policyValid),
        @"taskExistenceMutationAllowed":
            @(allowsTaskExistenceMutation),
        @"switcherOrderMutationAllowed":
            @(allowsSwitcherOrderMutation),
        @"taskExistenceMutationPerformed":
            @(taskExistenceMutationPerformed),
        @"switcherOrderMutationPerformed":
            @(switcherOrderMutationPerformed),
        @"ownerEvidenceNotImplied": @YES,
        @"reason": reason ?: @"",
        @"bundleIdentifier": bundleIdentifier,
        @"sceneIdentifier": sceneIdentifier ?: @"",
        @"sceneClass": scene == nil ? @"" : NSStringFromClass([scene class]),
        @"sceneToken": MFTaskObjectToken(scene),
        @"sceneHandleClass": sceneHandle == nil ? @"" :
            NSStringFromClass([sceneHandle class]),
        @"sceneHandleToken": MFTaskObjectToken(sceneHandle),
        @"scenePresenterClass": scenePresenter == nil ? @"" :
            NSStringFromClass([scenePresenter class]),
        @"applicationClass": application == nil ? @"" :
            NSStringFromClass([application class]),
        @"snapshotPersistence": snapshotPersistence ?: @{},
        @"displayItemClass": displayItem == nil ? @"" :
            NSStringFromClass([displayItem class]),
        @"displayItemToken": MFTaskObjectToken(displayItem),
        @"displayItemSource": displayItemSource,
        @"windowSceneClass": windowScene == nil ? @"" :
            NSStringFromClass([windowScene class]),
        @"windowSceneToken": MFTaskObjectToken(windowScene),
        @"coordinatorClass": coordinator == nil ? @"" :
            NSStringFromClass([coordinator class]),
        @"coordinatorToken": MFTaskObjectToken(coordinator),
        @"existingLayoutChecked": @(existingLayoutChecked),
        @"hasExistingLayout": @(hasExistingLayout),
        @"existingLayoutClass": existingLayout == nil ? @"" :
            NSStringFromClass([existingLayout class]),
        @"existingLayoutToken": MFTaskObjectToken(existingLayout),
        @"activeDisplaySwitcherControllerClass":
            activeDisplaySwitcherController == nil ? @"" :
                NSStringFromClass([activeDisplaySwitcherController class]),
        @"activeDisplaySwitcherControllerToken":
            MFTaskObjectToken(activeDisplaySwitcherController),
        @"route": route,
        @"exceptionName": exceptionName,
        @"itemMethodTypes": MFTaskMethodTypes(itemMethod),
        @"sharedMethodTypes": MFTaskMethodTypes(sharedMethod),
        @"routeContracts": routeContracts
    };
    NSLog(@"[MeiFlow] task-bridge stage=switcher-sync details=%@",
          self.lastSwitcherSync);
    return self.lastSwitcherSync;
}

- (NSDictionary<NSString *, id> *)diagnosticSnapshot {
    return @{
        @"hooksInstalled": @(self.hooksInstalled),
        @"stableLifecycleHooksInstalled":
            @(self.stableLifecycleHooksInstalled),
        @"switcherHookState": [self switcherHookStateName],
        @"switcherHookInstalled": @(self.switcherHookInstalled),
        @"switcherHookMSHookCalled": @(self.switcherHookMSHookCalled),
        @"switcherHookClassAddMethodCalled":
            @(self.switcherHookClassAddMethodCalled),
        @"switcherHookQuarantined": @(self.switcherHookQuarantined),
        @"switcherHookABIRejected": @(self.switcherHookABIRejected),
        @"switcherHookRetryScheduled":
            @(self.switcherHookRetryScheduled),
        @"switcherHookStartupRetryExhausted":
            @(self.switcherHookStartupRetryExhausted),
        @"switcherHookRetryExhausted":
            @(self.switcherHookRetryExhausted),
        @"switcherHookAttemptCount": @(self.switcherHookAttemptCount),
        @"switcherHookStartupAttemptCount":
            @(self.switcherHookStartupAttemptCount),
        @"switcherHookEventProbeCount":
            @(self.switcherHookEventProbeCount),
        @"switcherHookLastFailureReason":
            self.switcherHookLastFailureReason ?: @"",
        @"hookContracts": self.hookContracts ?: @{},
        @"protectedSceneIdentifiers":
            self.protectedSceneIdentifiers.allObjects ?: @[],
        @"protectedObjectCount": @(self.protectedObjects.count),
        @"protectedSessionCount": @(self.protectedSessions.count),
        @"sceneProtectionLeaseCountV160":
            @(self.sceneProtectionLeases.count),
        @"prunedObjectCount": @(self.prunedObjectCount),
        @"clearedDeactivationCount": @(self.clearedDeactivationCount),
        @"frontDisplayChangeCount": @(self.frontDisplayChangeCount),
        @"destroyedSceneCount": @(self.destroyedSceneCount),
        @"lastLifecycleObservation":
            self.lastLifecycleObservation ?: @{},
        @"currentSwitcherObservation":
            MFTaskCurrentSwitcherObservation(),
        @"lastSwitcherSync": self.lastSwitcherSync ?: @{},
        @"lastProtectedSnapshotRefresh":
            self.lastProtectedSnapshotRefresh ?: @{}
    };
}

@end
