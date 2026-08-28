#import "MFWorkspaceApplicationLaunchPreparationObserver.h"

#import <objc/message.h>
#import <objc/runtime.h>
#import <substrate.h>
#import <stdatomic.h>
#import <stdlib.h>
#import <string.h>

static const NSUInteger MFLaunchPreparationMaximumObservations = 128;
static const NSUInteger MFLaunchPreparationMaximumInstallAttempts = 6;
static const NSUInteger MFLaunchPreparationMaximumBundleItems = 8;

static id (*MFLaunchPreparationHandleOriginal)(id, SEL, id);
static BOOL (*MFLaunchPreparationExecuteOriginal)(
    id, SEL, id, NSUInteger, id);
static BOOL (*MFLaunchPreparationPreflightOriginal)(id, SEL, id, BOOL);

static _Atomic(uint64_t) MFLaunchPreparationBoundarySequence = 0;
static _Atomic(uint64_t) MFLaunchPreparationHandleCount = 0;
static _Atomic(uint64_t) MFLaunchPreparationExecuteCount = 0;
static _Atomic(uint64_t) MFLaunchPreparationPreflightCount = 0;

static MFWorkspaceApplicationLaunchPreparationObserver *
    MFLaunchPreparationObserverInstance;

static const char *MFLaunchPreparationUnqualifiedType(const char *types) {
    if (types == NULL) {
        return NULL;
    }
    while (*types == 'r' || *types == 'n' || *types == 'N' ||
           *types == 'o' || *types == 'O' || *types == 'R' ||
           *types == 'V') {
        types += 1;
    }
    return types;
}

static NSString *MFLaunchPreparationBoundedString(NSString *value,
                                                   NSUInteger limit) {
    value = [value isKindOfClass:NSString.class] ? value : @"";
    NSArray<NSString *> *parts = [value
        componentsSeparatedByCharactersInSet:
            NSCharacterSet.whitespaceAndNewlineCharacterSet];
    value = [parts componentsJoinedByString:@""];
    if (value.length <= limit) {
        return value;
    }
    return [[value substringToIndex:limit] stringByAppendingString:@"~"];
}

static NSString *MFLaunchPreparationObjectToken(id object) {
    return object == nil ? @"" : [NSString stringWithFormat:@"%p",
        (__bridge void *)object];
}

static NSString *MFLaunchPreparationObjectIdentity(id object) {
    return object == nil ? @"nil" : [NSString stringWithFormat:@"%@@%@",
        NSStringFromClass([object class]) ?: @"",
        MFLaunchPreparationObjectToken(object)];
}

static Method MFLaunchPreparationExactInstanceMethod(
    Class objectClass,
    NSString *selectorName
) {
    if (objectClass == Nil || selectorName.length == 0) {
        return NULL;
    }
    SEL selector = NSSelectorFromString(selectorName);
    unsigned int count = 0;
    Method *methods = class_copyMethodList(objectClass, &count);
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

static NSString *MFLaunchPreparationMethodTypes(Method method) {
    const char *types = method == NULL ? NULL : method_getTypeEncoding(method);
    return types == NULL ? @"" : MFLaunchPreparationBoundedString(
        [NSString stringWithUTF8String:types], 180);
}

static id MFLaunchPreparationObjectGetter(id object,
                                          NSString *selectorName) {
    if (object == nil || selectorName.length == 0) {
        return nil;
    }
    SEL selector = NSSelectorFromString(selectorName);
    Method method = class_getInstanceMethod([object class], selector);
    if (method == NULL || method_getNumberOfArguments(method) != 2) {
        return nil;
    }
    char *returnTypeCopy = method_copyReturnType(method);
    const char *returnType = MFLaunchPreparationUnqualifiedType(
        returnTypeCopy);
    BOOL valid = returnType != NULL &&
        (returnType[0] == '@' || returnType[0] == '#');
    free(returnTypeCopy);
    if (!valid) {
        return nil;
    }
    @try {
        id (*getter)(id, SEL) = (void *)objc_msgSend;
        return getter(object, selector);
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

static NSString *MFLaunchPreparationScalarGetter(id object,
                                                  NSString *selectorName) {
    if (object == nil || selectorName.length == 0) {
        return @"-";
    }
    SEL selector = NSSelectorFromString(selectorName);
    Method method = class_getInstanceMethod([object class], selector);
    if (method == NULL || method_getNumberOfArguments(method) != 2) {
        return @"-";
    }
    char *returnTypeCopy = method_copyReturnType(method);
    const char *returnType = MFLaunchPreparationUnqualifiedType(
        returnTypeCopy);
    NSString *value = @"-";
    @try {
        if (returnType != NULL &&
            strchr("cCsSiIlLqQB", returnType[0]) != NULL) {
            long long (*getter)(id, SEL) = (void *)objc_msgSend;
            value = [NSString stringWithFormat:@"%lld",
                getter(object, selector)];
        }
    } @catch (NSException *exception) {
        value = [NSString stringWithFormat:@"exception:%@",
            exception.name ?: @""];
    }
    free(returnTypeCopy);
    return value;
}

static NSUInteger MFLaunchPreparationCollectionCount(id collection) {
    return [collection respondsToSelector:@selector(count)] ?
        [collection count] : 0;
}

static NSString *MFLaunchPreparationEntityBundleIdentifier(id entity) {
    id application = MFLaunchPreparationObjectGetter(entity, @"application");
    id bundleIdentifier = MFLaunchPreparationObjectGetter(
        application, @"bundleIdentifier");
    if (![bundleIdentifier isKindOfClass:NSString.class]) {
        bundleIdentifier = MFLaunchPreparationObjectGetter(
            entity, @"bundleIdentifier");
    }
    return [bundleIdentifier isKindOfClass:NSString.class] ?
        MFLaunchPreparationBoundedString(bundleIdentifier, 160) : @"";
}

static NSString *MFLaunchPreparationEntityBundles(id entities) {
    if (![entities conformsToProtocol:@protocol(NSFastEnumeration)]) {
        return @"";
    }
    NSMutableSet<NSString *> *bundleIdentifiers = [NSMutableSet set];
    NSUInteger visited = 0;
    for (id entity in entities) {
        if (visited >= MFLaunchPreparationMaximumBundleItems) {
            break;
        }
        visited += 1;
        NSString *bundleIdentifier =
            MFLaunchPreparationEntityBundleIdentifier(entity);
        if (bundleIdentifier.length > 0) {
            [bundleIdentifiers addObject:bundleIdentifier];
        }
    }
    NSArray<NSString *> *sorted = [bundleIdentifiers.allObjects
        sortedArrayUsingSelector:@selector(compare:)];
    return [sorted componentsJoinedByString:@","];
}

static NSDictionary<NSString *, id> *MFLaunchPreparationLayoutSnapshot(
    id layoutState
) {
    id elements = MFLaunchPreparationObjectGetter(layoutState, @"elements");
    id orientationMap = MFLaunchPreparationObjectGetter(
        layoutState, @"interfaceOrientationByLayoutElement");
    id layoutAttributes = MFLaunchPreparationObjectGetter(
        layoutState, @"layoutAttributes");
    if (layoutAttributes == nil) {
        layoutAttributes = MFLaunchPreparationObjectGetter(
            layoutState, @"elementIdentifiersToLayoutAttributes");
    }
    if (layoutAttributes == nil) {
        layoutAttributes = MFLaunchPreparationObjectGetter(
            layoutState, @"displayItemLayoutAttributesMap");
    }
    return @{
        @"layoutClass": layoutState == nil ? @"" :
            NSStringFromClass([layoutState class]),
        @"layoutToken": MFLaunchPreparationObjectToken(layoutState),
        @"layoutOrientation": MFLaunchPreparationScalarGetter(
            layoutState, @"interfaceOrientation"),
        @"layoutSpace": MFLaunchPreparationScalarGetter(
            layoutState, @"spaceConfiguration"),
        @"layoutEnvironment": MFLaunchPreparationScalarGetter(
            layoutState, @"unlockedEnvironmentMode"),
        @"layoutElementCount": @(
            MFLaunchPreparationCollectionCount(elements)),
        @"orientationMapCount": @(
            MFLaunchPreparationCollectionCount(orientationMap)),
        @"layoutAttributeCount": @(
            MFLaunchPreparationCollectionCount(layoutAttributes))
    };
}

static NSDictionary<NSString *, id> *MFLaunchPreparationRequestSnapshot(
    id request
) {
    id context = MFLaunchPreparationObjectGetter(
        request, @"applicationContext");
    id entities = MFLaunchPreparationObjectGetter(
        context, @"applicationSceneEntities");
    id fromEntities = MFLaunchPreparationObjectGetter(
        request, @"fromApplicationSceneEntities");
    id toEntities = MFLaunchPreparationObjectGetter(
        request, @"toApplicationSceneEntities");
    id layoutState = MFLaunchPreparationObjectGetter(
        context, @"layoutState");
    NSMutableDictionary<NSString *, id> *snapshot =
        [MFLaunchPreparationLayoutSnapshot(layoutState) mutableCopy];
    snapshot[@"requestClass"] = request == nil ? @"" :
        NSStringFromClass([request class]);
    snapshot[@"requestToken"] = MFLaunchPreparationObjectToken(request);
    snapshot[@"contextClass"] = context == nil ? @"" :
        NSStringFromClass([context class]);
    snapshot[@"contextToken"] = MFLaunchPreparationObjectToken(context);
    snapshot[@"contextOrientation"] = MFLaunchPreparationScalarGetter(
        context, @"interfaceOrientation");
    snapshot[@"preferredOrientation"] = MFLaunchPreparationScalarGetter(
        context, @"preferredInterfaceOrientation");
    snapshot[@"requestedSpace"] = MFLaunchPreparationScalarGetter(
        context, @"requestedSpaceConfiguration");
    snapshot[@"requestedEnvironment"] = MFLaunchPreparationScalarGetter(
        context, @"requestedUnlockedEnvironmentMode");
    snapshot[@"entityCount"] = @(
        MFLaunchPreparationCollectionCount(entities));
    snapshot[@"bundles"] = MFLaunchPreparationEntityBundles(entities);
    snapshot[@"fromEntityCount"] = @(
        MFLaunchPreparationCollectionCount(fromEntities));
    snapshot[@"fromBundles"] =
        MFLaunchPreparationEntityBundles(fromEntities);
    snapshot[@"toEntityCount"] = @(
        MFLaunchPreparationCollectionCount(toEntities));
    snapshot[@"toBundles"] = MFLaunchPreparationEntityBundles(toEntities);
    return [snapshot copy];
}

static NSDictionary<NSString *, id> *MFLaunchPreparationManagerSnapshot(
    id manager
) {
    id layoutState = MFLaunchPreparationObjectGetter(
        manager, @"currentLayoutState");
    return MFLaunchPreparationLayoutSnapshot(layoutState);
}

static NSDictionary<NSString *, id> *MFLaunchPreparationHandleSnapshot(
    id sceneHandle
) {
    id sceneIdentifier = MFLaunchPreparationObjectGetter(
        sceneHandle, @"sceneIdentifier");
    id application = MFLaunchPreparationObjectGetter(
        sceneHandle, @"application");
    id bundleIdentifier = MFLaunchPreparationObjectGetter(
        application, @"bundleIdentifier");
    return @{
        @"handleClass": sceneHandle == nil ? @"" :
            NSStringFromClass([sceneHandle class]),
        @"handleToken": MFLaunchPreparationObjectToken(sceneHandle),
        @"sceneIdentifier": [sceneIdentifier isKindOfClass:NSString.class] ?
            MFLaunchPreparationBoundedString(sceneIdentifier, 200) : @"",
        @"handleBundle": [bundleIdentifier isKindOfClass:NSString.class] ?
            MFLaunchPreparationBoundedString(bundleIdentifier, 160) : @""
    };
}

static BOOL MFLaunchPreparationIsMainWorkspaceRequest(id request) {
    Class requestClass = NSClassFromString(
        @"SBMainWorkspaceTransitionRequest");
    return requestClass != Nil && [request isKindOfClass:requestClass];
}

static BOOL MFLaunchPreparationShouldCapture(id request,
                                             uint64_t *sequenceOut) {
    if (!MFLaunchPreparationIsMainWorkspaceRequest(request) ||
        MFLaunchPreparationObserverInstance == nil) {
        if (sequenceOut != NULL) {
            *sequenceOut = 0;
        }
        return NO;
    }
    uint64_t sequence = atomic_fetch_add_explicit(
        &MFLaunchPreparationBoundarySequence, 1, memory_order_relaxed) + 1;
    if (sequenceOut != NULL) {
        *sequenceOut = sequence;
    }
    return sequence <= MFLaunchPreparationMaximumObservations;
}

static void MFLaunchPreparationLogRequest(
    NSString *stage,
    NSString *boundary,
    uint64_t sequence,
    id receiver,
    NSDictionary<NSString *, id> *snapshot,
    NSString *suffix
) {
    NSLog(@"[MeiFlow] small-window evidence stage=%@ boundary=%@ sequence=%llu mainThread=%d mainWorkspaceRequest=1 receiver=%@ request=%@@%@ context=%@@%@ bundles=%@ entities=%lu fromBundles=%@ fromEntities=%lu toBundles=%@ toEntities=%lu contextOrientation=%@ preferredOrientation=%@ requestedSpace=%@ requestedEnvironment=%@ layout=%@@%@ layoutOrientation=%@ layoutSpace=%@ layoutEnvironment=%@ layoutElements=%lu orientationMap=%lu layoutAttributes=%lu %@ setterInvoked=0 workspaceCommitted=0 businessMutation=0",
          stage,
          boundary,
          sequence,
          NSThread.isMainThread,
          MFLaunchPreparationObjectIdentity(receiver),
          snapshot[@"requestClass"] ?: @"",
          snapshot[@"requestToken"] ?: @"",
          snapshot[@"contextClass"] ?: @"",
          snapshot[@"contextToken"] ?: @"",
          snapshot[@"bundles"] ?: @"",
          (unsigned long)[snapshot[@"entityCount"] unsignedIntegerValue],
          snapshot[@"fromBundles"] ?: @"",
          (unsigned long)[snapshot[@"fromEntityCount"]
              unsignedIntegerValue],
          snapshot[@"toBundles"] ?: @"",
          (unsigned long)[snapshot[@"toEntityCount"]
              unsignedIntegerValue],
          snapshot[@"contextOrientation"] ?: @"-",
          snapshot[@"preferredOrientation"] ?: @"-",
          snapshot[@"requestedSpace"] ?: @"-",
          snapshot[@"requestedEnvironment"] ?: @"-",
          snapshot[@"layoutClass"] ?: @"",
          snapshot[@"layoutToken"] ?: @"",
          snapshot[@"layoutOrientation"] ?: @"-",
          snapshot[@"layoutSpace"] ?: @"-",
          snapshot[@"layoutEnvironment"] ?: @"-",
          (unsigned long)[snapshot[@"layoutElementCount"]
              unsignedIntegerValue],
          (unsigned long)[snapshot[@"orientationMapCount"]
              unsignedIntegerValue],
          (unsigned long)[snapshot[@"layoutAttributeCount"]
              unsignedIntegerValue],
          suffix ?: @"");
}

static NSString *MFLaunchPreparationManagerSuffix(
    NSDictionary<NSString *, id> *managerSnapshot,
    NSString *tail
) {
    return [NSString stringWithFormat:
        @"managerLayout=%@@%@ managerOrientation=%@ managerSpace=%@ managerEnvironment=%@ managerElements=%lu managerOrientationMap=%lu managerLayoutAttributes=%lu %@",
        managerSnapshot[@"layoutClass"] ?: @"",
        managerSnapshot[@"layoutToken"] ?: @"",
        managerSnapshot[@"layoutOrientation"] ?: @"-",
        managerSnapshot[@"layoutSpace"] ?: @"-",
        managerSnapshot[@"layoutEnvironment"] ?: @"-",
        (unsigned long)[managerSnapshot[@"layoutElementCount"]
            unsignedIntegerValue],
        (unsigned long)[managerSnapshot[@"orientationMapCount"]
            unsignedIntegerValue],
        (unsigned long)[managerSnapshot[@"layoutAttributeCount"]
            unsignedIntegerValue],
        tail ?: @""];
}

static id MFLaunchPreparationHandleHook(id manager,
                                        SEL selector,
                                        id request) {
    uint64_t sequence = 0;
    BOOL capture = MFLaunchPreparationShouldCapture(request, &sequence);
    NSDictionary<NSString *, id> *beforeRequest = capture ?
        MFLaunchPreparationRequestSnapshot(request) : @{};
    NSDictionary<NSString *, id> *beforeManager = capture ?
        MFLaunchPreparationManagerSnapshot(manager) : @{};
    if (capture) {
        atomic_fetch_add_explicit(
            &MFLaunchPreparationHandleCount, 1, memory_order_relaxed);
        MFLaunchPreparationLogRequest(
            @"workspace-launch-handle-enter-v179",
            @"scene-handle", sequence, manager, beforeRequest,
            MFLaunchPreparationManagerSuffix(
                beforeManager,
                @"requestForwardedUnchanged=1 originalCallCountBefore=0"));
    }
    id sceneHandle = MFLaunchPreparationHandleOriginal(
        manager, selector, request);
    if (capture) {
        NSDictionary<NSString *, id> *afterRequest =
            MFLaunchPreparationRequestSnapshot(request);
        NSDictionary<NSString *, id> *afterManager =
            MFLaunchPreparationManagerSnapshot(manager);
        NSDictionary<NSString *, id> *handleSnapshot =
            MFLaunchPreparationHandleSnapshot(sceneHandle);
        NSString *tail = [NSString stringWithFormat:
            @"sceneHandle=%@@%@ sceneIdentifier=%@ handleBundle=%@ requestForwardedUnchanged=1 originalCallCount=1 sceneHandleForwardedUnchanged=1",
            handleSnapshot[@"handleClass"] ?: @"",
            handleSnapshot[@"handleToken"] ?: @"",
            handleSnapshot[@"sceneIdentifier"] ?: @"",
            handleSnapshot[@"handleBundle"] ?: @""];
        MFLaunchPreparationLogRequest(
            @"workspace-launch-handle-return-v179",
            @"scene-handle", sequence, manager, afterRequest,
            MFLaunchPreparationManagerSuffix(afterManager, tail));
    }
    return sceneHandle;
}

static BOOL MFLaunchPreparationExecuteHook(id workspace,
                                           SEL selector,
                                           id request,
                                           NSUInteger options,
                                           id validator) {
    uint64_t sequence = 0;
    BOOL capture = MFLaunchPreparationShouldCapture(request, &sequence);
    NSDictionary<NSString *, id> *before = capture ?
        MFLaunchPreparationRequestSnapshot(request) : @{};
    if (capture) {
        atomic_fetch_add_explicit(
            &MFLaunchPreparationExecuteCount, 1, memory_order_relaxed);
        MFLaunchPreparationLogRequest(
            @"workspace-launch-generic-execute-enter-v179",
            @"generic-execute", sequence, workspace, before,
            [NSString stringWithFormat:
                @"options=%lu validator=%@ requestForwardedUnchanged=1 optionsForwardedUnchanged=1 validatorForwardedUnchanged=1 validatorInvokedByObserver=0 originalCallCountBefore=0",
                (unsigned long)options,
                MFLaunchPreparationObjectToken(validator)]);
    }
    BOOL result = MFLaunchPreparationExecuteOriginal(
        workspace, selector, request, options, validator);
    if (capture) {
        NSDictionary<NSString *, id> *after =
            MFLaunchPreparationRequestSnapshot(request);
        MFLaunchPreparationLogRequest(
            @"workspace-launch-generic-execute-return-v179",
            @"generic-execute", sequence, workspace, after,
            [NSString stringWithFormat:
                @"result=%d options=%lu validator=%@ requestForwardedUnchanged=1 optionsForwardedUnchanged=1 validatorForwardedUnchanged=1 validatorInvokedByObserver=0 originalCallCount=1 returnValueForwardedUnchanged=1",
                result,
                (unsigned long)options,
                MFLaunchPreparationObjectToken(validator)]);
    }
    return result;
}

static BOOL MFLaunchPreparationPreflightHook(id workspace,
                                             SEL selector,
                                             id request,
                                             BOOL forExecution) {
    uint64_t sequence = 0;
    BOOL capture = MFLaunchPreparationShouldCapture(request, &sequence);
    NSDictionary<NSString *, id> *before = capture ?
        MFLaunchPreparationRequestSnapshot(request) : @{};
    if (capture) {
        atomic_fetch_add_explicit(
            &MFLaunchPreparationPreflightCount, 1, memory_order_relaxed);
        MFLaunchPreparationLogRequest(
            @"workspace-launch-preflight-enter-v179",
            @"preflight", sequence, workspace, before,
            [NSString stringWithFormat:
                @"forExecution=%d requestForwardedUnchanged=1 forExecutionForwardedUnchanged=1 originalCallCountBefore=0",
                forExecution]);
    }
    BOOL result = MFLaunchPreparationPreflightOriginal(
        workspace, selector, request, forExecution);
    if (capture) {
        NSDictionary<NSString *, id> *after =
            MFLaunchPreparationRequestSnapshot(request);
        MFLaunchPreparationLogRequest(
            @"workspace-launch-preflight-return-v179",
            @"preflight", sequence, workspace, after,
            [NSString stringWithFormat:
                @"result=%d forExecution=%d requestForwardedUnchanged=1 forExecutionForwardedUnchanged=1 originalCallCount=1 returnValueForwardedUnchanged=1",
                result,
                forExecution]);
    }
    return result;
}

@interface MFWorkspaceApplicationLaunchPreparationObserver ()
@property (nonatomic, assign) BOOL started;
@property (nonatomic, assign) BOOL hooksInstalled;
@property (nonatomic, assign) NSUInteger installAttemptCount;

- (void)attemptHookInstallation;
@end

@implementation MFWorkspaceApplicationLaunchPreparationObserver

+ (instancetype)sharedObserver {
    static MFWorkspaceApplicationLaunchPreparationObserver *observer = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        observer = [self new];
    });
    return observer;
}

- (void)start {
    if (self.started) {
        return;
    }
    self.started = YES;
    MFLaunchPreparationObserverInstance = self;
    [self attemptHookInstallation];
}

- (void)attemptHookInstallation {
    if (self.hooksInstalled) {
        return;
    }
    self.installAttemptCount += 1;
    Class managerClass = NSClassFromString(@"SBMainDisplaySceneManager");
    Class workspaceClass = NSClassFromString(@"SBMainWorkspace");
    NSString *handleName =
        @"fetchOrCreateApplicationSceneHandleForRequest:";
    NSString *executeName =
        @"_executeTransitionRequest:options:validator:";
    NSString *preflightName =
        @"_preflightTransitionRequest:forExecution:";
    Method handleMethod = MFLaunchPreparationExactInstanceMethod(
        managerClass, handleName);
    Method executeMethod = MFLaunchPreparationExactInstanceMethod(
        workspaceClass, executeName);
    Method preflightMethod = MFLaunchPreparationExactInstanceMethod(
        workspaceClass, preflightName);
    NSString *handleTypes = MFLaunchPreparationMethodTypes(handleMethod);
    NSString *executeTypes = MFLaunchPreparationMethodTypes(executeMethod);
    NSString *preflightTypes = MFLaunchPreparationMethodTypes(
        preflightMethod);
    BOOL handleContract = handleMethod != NULL &&
        method_getNumberOfArguments(handleMethod) == 3 &&
        [handleTypes isEqualToString:@"@24@0:8@16"];
    BOOL executeContract = executeMethod != NULL &&
        method_getNumberOfArguments(executeMethod) == 5 &&
        [executeTypes isEqualToString:@"B40@0:8@16Q24@?32"];
    BOOL preflightContract = preflightMethod != NULL &&
        method_getNumberOfArguments(preflightMethod) == 4 &&
        [preflightTypes isEqualToString:@"B28@0:8@16B24"];
    BOOL allContractsMatch = handleContract && executeContract &&
        preflightContract;
    if (!allContractsMatch) {
        NSLog(@"[MeiFlow] small-window evidence stage=workspace-launch-preparation-hook-v179 installed=0 attempt=%lu managerClassAvailable=%d workspaceClassAvailable=%d handleSelector=%@ handleTypes=%@ handleExact=%d executeSelector=%@ executeTypes=%@ executeExact=%d preflightSelector=%@ preflightTypes=%@ preflightExact=%d allOrNothing=1 setterInvoked=0 workspaceCommitted=0 businessMutation=0",
              (unsigned long)self.installAttemptCount,
              managerClass != Nil,
              workspaceClass != Nil,
              handleName,
              handleTypes,
              handleContract,
              executeName,
              executeTypes,
              executeContract,
              preflightName,
              preflightTypes,
              preflightContract);
        if (self.installAttemptCount <
            MFLaunchPreparationMaximumInstallAttempts) {
            dispatch_after(dispatch_time(
                DISPATCH_TIME_NOW, (int64_t)(0.50 * NSEC_PER_SEC)),
                dispatch_get_main_queue(), ^{
                    [self attemptHookInstallation];
                });
        }
        return;
    }
    MSHookMessageEx(
        managerClass,
        NSSelectorFromString(handleName),
        (IMP)MFLaunchPreparationHandleHook,
        (IMP *)&MFLaunchPreparationHandleOriginal);
    MSHookMessageEx(
        workspaceClass,
        NSSelectorFromString(executeName),
        (IMP)MFLaunchPreparationExecuteHook,
        (IMP *)&MFLaunchPreparationExecuteOriginal);
    MSHookMessageEx(
        workspaceClass,
        NSSelectorFromString(preflightName),
        (IMP)MFLaunchPreparationPreflightHook,
        (IMP *)&MFLaunchPreparationPreflightOriginal);
    self.hooksInstalled = MFLaunchPreparationHandleOriginal != NULL &&
        MFLaunchPreparationExecuteOriginal != NULL &&
        MFLaunchPreparationPreflightOriginal != NULL;
    NSLog(@"[MeiFlow] small-window evidence stage=workspace-launch-preparation-hook-v179 installed=%d attempt=%lu managerClassAvailable=1 workspaceClassAvailable=1 handleTypes=%@ executeTypes=%@ preflightTypes=%@ exactClassMethods=3 allOrNothing=1 handleOriginalAvailable=%d executeOriginalAvailable=%d preflightOriginalAvailable=%d requestForwardedUnchanged=1 optionsForwardedUnchanged=1 validatorForwardedUnchanged=1 validatorInvokedByObserver=0 forExecutionForwardedUnchanged=1 originalCallCount=1 returnValuesForwardedUnchanged=1 setterInvoked=0 workspaceCommitted=0 businessMutation=0",
          self.hooksInstalled,
          (unsigned long)self.installAttemptCount,
          handleTypes,
          executeTypes,
          preflightTypes,
          MFLaunchPreparationHandleOriginal != NULL,
          MFLaunchPreparationExecuteOriginal != NULL,
          MFLaunchPreparationPreflightOriginal != NULL);
}

- (NSDictionary<NSString *, id> *)diagnosticSnapshot {
    return @{
        @"started": @(self.started),
        @"hooksInstalled": @(self.hooksInstalled),
        @"installAttemptCount": @(self.installAttemptCount),
        @"boundarySequence": @(
            atomic_load_explicit(
                &MFLaunchPreparationBoundarySequence,
                memory_order_relaxed)),
        @"handleCallCount": @(
            atomic_load_explicit(
                &MFLaunchPreparationHandleCount, memory_order_relaxed)),
        @"executeCallCount": @(
            atomic_load_explicit(
                &MFLaunchPreparationExecuteCount, memory_order_relaxed)),
        @"preflightCallCount": @(
            atomic_load_explicit(
                &MFLaunchPreparationPreflightCount, memory_order_relaxed)),
        @"requestForwardedUnchanged": @YES,
        @"optionsForwardedUnchanged": @YES,
        @"validatorForwardedUnchanged": @YES,
        @"validatorInvokedByObserver": @NO,
        @"forExecutionForwardedUnchanged": @YES,
        @"originalCallCount": @1,
        @"returnValuesForwardedUnchanged": @YES,
        @"setterInvoked": @NO,
        @"workspaceCommitted": @NO,
        @"businessMutation": @NO
    };
}

@end
