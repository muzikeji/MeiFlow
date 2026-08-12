#import "MFSmallWindowTaskBridge.h"
#import "MFSmallWindowEnvironment.h"

#import <objc/message.h>
#import <objc/runtime.h>
#import <substrate.h>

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

static Method MFTaskClassMethod(Class candidate, NSString *selectorName) {
    return candidate == Nil ? NULL : class_getClassMethod(
        candidate, NSSelectorFromString(selectorName));
}

static NSString *MFTaskMethodTypes(Method method) {
    const char *types = method == NULL ? NULL : method_getTypeEncoding(method);
    return types == NULL ? @"" : [NSString stringWithUTF8String:types];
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

@interface MFSmallWindowTaskBridge ()

@property (nonatomic, strong) NSHashTable *protectedObjects;
@property (nonatomic, strong) NSMutableSet<NSString *> *protectedSceneIdentifiers;
@property (nonatomic, assign) BOOL hooksInstalled;
@property (nonatomic, copy) NSDictionary<NSString *, id> *hookContracts;
@property (nonatomic, copy) NSDictionary<NSString *, id> *lastSwitcherSync;
@property (nonatomic, copy) NSDictionary<NSString *, id> *lastLifecycleObservation;
@property (nonatomic, assign) NSUInteger prunedObjectCount;
@property (nonatomic, assign) NSUInteger clearedDeactivationCount;
@property (nonatomic, assign) NSUInteger frontDisplayChangeCount;
@property (nonatomic, assign) NSUInteger destroyedSceneCount;

@end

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
    BOOL protected = MFTaskBridgeProtectsObject(scene);
    if (protected) {
        MFTaskBridgeInstance.clearedDeactivationCount += 1;
        reasons = 0;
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

static id (*MFTaskOriginalSwitcherEventDescription)(id, SEL);
static __thread BOOL MFTaskObservingSwitcherEventDescription = NO;

static id MFTaskSwitcherEventDescription(id self, SEL selector) {
    id description = MFTaskOriginalSwitcherEventDescription == NULL ? nil :
        MFTaskOriginalSwitcherEventDescription(self, selector);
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

// TrollOpen 1.3.7's CloseKeepAlive path performs this exact owner sequence:
// mark the real Scene handle foregrounded once, ask the active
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
    NSString *exceptionName = @"";
    id context = nil;
    id snapshot = nil;
    @try {
        if (foregroundSafe) {
            void (*sendBool)(id, SEL, BOOL) = (void *)objc_msgSend;
            sendBool(sceneHandle,
                     NSSelectorFromString(
                         @"setHasMainSceneBeenForegroundAtLeastOnce:"),
                     YES);
        }
        if (contextSafe) {
            id (*sendObject)(id, SEL) = (void *)objc_msgSend;
            context = sendObject(scenePresenter,
                                 NSSelectorFromString(@"newSnapshotContext"));
        }
        if (saveSafe && sceneHandle != nil && context != nil) {
            void (*sendSave)(id, SEL, id, id, id) = (void *)objc_msgSend;
            sendSave(application,
                     NSSelectorFromString(
                         @"saveSnapshotForSceneHandle:context:completion:"),
                     sceneHandle,
                     context,
                     nil);
        }
        if (snapshotSafe) {
            id (*sendObject)(id, SEL) = (void *)objc_msgSend;
            snapshot = sendObject(scenePresenter,
                                  NSSelectorFromString(@"newSnapshot"));
        }
        if (snapshot != nil && saveSuspendSafe && sceneHandle != nil) {
            void (*sendTwoObjects)(id, SEL, id, id) = (void *)objc_msgSend;
            sendTwoObjects(application,
                           NSSelectorFromString(
                               @"saveSuspendSnapshot:forSceneHandle:"),
                           snapshot,
                           sceneHandle);
            route = @"SBApplication-saveSuspendSnapshot-forSceneHandle";
        } else if (snapshot != nil && handleSaveSuspendSafe) {
            void (*sendObjectVoid)(id, SEL, id) = (void *)objc_msgSend;
            sendObjectVoid(sceneHandle,
                           NSSelectorFromString(@"saveSuspendSnapshot:"),
                           snapshot);
            route = @"sceneHandle-saveSuspendSnapshot";
        } else if (saveSafe && context != nil) {
            route = @"saveSnapshot-context-only";
        } else if (foregroundSafe) {
            route = @"foreground-flag-only";
        }
    } @catch (NSException *exception) {
        route = @"exception";
        exceptionName = exception.name ?: @"";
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
        @"foregroundFlagWritten": @(foregroundSafe),
        @"contextCreated": @(context != nil),
        @"snapshotCreated": @(snapshot != nil)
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
        bridge.protectedSceneIdentifiers = [NSMutableSet set];
        bridge.hookContracts = @{};
        bridge.lastSwitcherSync = @{};
        bridge.lastLifecycleObservation = @{};
        MFTaskBridgeInstance = bridge;
    });
    return bridge;
}

- (void)installLifecycleHooks {
    if (self.hooksInstalled) {
        return;
    }
    NSMutableDictionary *contracts = [NSMutableDictionary dictionary];
    Class switcherEventClass = NSClassFromString(
        @"SBTransitionSwitcherModifierEvent");
    Method switcherDescription = MFTaskExactInstanceMethod(
        switcherEventClass, @"description");
    NSString *switcherDescriptionTypes =
        MFTaskMethodTypes(switcherDescription);
    BOOL switcherDescriptionSafe = switcherDescription != NULL &&
        method_getNumberOfArguments(switcherDescription) == 2 &&
        [switcherDescriptionTypes isEqualToString:@"@16@0:8"];
    contracts[@"switcherTransitionDescription"] = @{
        @"class": @"SBTransitionSwitcherModifierEvent",
        @"selector": @"description",
        @"types": switcherDescriptionTypes,
        @"expectedTypes": @"@16@0:8",
        @"exactClassImplementation": @(switcherDescription != NULL),
        @"installed": @(switcherDescriptionSafe),
        @"authority":
            @"MainTransition-Prepare-toEnvironmentMode"
    };
    MFSystemAppSwitcherSetTransitionObserverContract(
        switcherDescriptionSafe,
        switcherDescriptionTypes,
        switcherDescriptionSafe
            ? @"exact-description-abi-installed"
            : @"exact-description-abi-unavailable-diagnostic"
    );
    if (switcherDescriptionSafe) {
        MSHookMessageEx(
            switcherEventClass,
            @selector(description),
            (IMP)MFTaskSwitcherEventDescription,
            (IMP *)&MFTaskOriginalSwitcherEventDescription
        );
    }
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
    }
    if (completionSafe) {
        MSHookMessageEx(
            transactionClass,
            NSSelectorFromString(@"_updateScenesForTransitionCompletion"),
            (IMP)MFTaskCompletion,
            (IMP *)&MFTaskOriginalCompletion
        );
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
    }
    self.hookContracts = [contracts copy];
    self.hooksInstalled = switcherDescriptionSafe || prepareSafe ||
        completionSafe || deactivationSafe || frontDisplaySafe ||
        didDestroySceneSafe;
    NSLog(@"[MeiFlow] task-bridge stage=hooks-installed contracts=%@",
          self.hookContracts);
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
        @"hookContracts": self.hookContracts ?: @{},
        @"protectedSceneIdentifiers":
            self.protectedSceneIdentifiers.allObjects ?: @[],
        @"protectedObjectCount": @(self.protectedObjects.count),
        @"prunedObjectCount": @(self.prunedObjectCount),
        @"clearedDeactivationCount": @(self.clearedDeactivationCount),
        @"frontDisplayChangeCount": @(self.frontDisplayChangeCount),
        @"destroyedSceneCount": @(self.destroyedSceneCount),
        @"lastLifecycleObservation":
            self.lastLifecycleObservation ?: @{},
        @"currentSwitcherObservation":
            MFTaskCurrentSwitcherObservation(),
        @"lastSwitcherSync": self.lastSwitcherSync ?: @{}
    };
}

@end
