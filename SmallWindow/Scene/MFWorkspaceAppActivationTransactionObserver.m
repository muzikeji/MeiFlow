#import "MFWorkspaceAppActivationTransactionObserver.h"

#import <objc/message.h>
#import <objc/runtime.h>
#import <substrate.h>
#import <stdatomic.h>
#import <stdlib.h>
#import <string.h>

static const NSUInteger MFActivationMaximumObservations = 128;
static const NSUInteger MFActivationMaximumInstallAttempts = 6;
static const NSUInteger MFActivationMaximumBundleItems = 8;

static BOOL (*MFActivationExecuteOriginal)(id, SEL, id);
static id (*MFActivationSelectOriginal)(id, SEL, id);
static BOOL (*MFActivationSetCurrentOriginal)(id, SEL, id, id);

static _Atomic(uint64_t) MFActivationBoundarySequence = 0;
static _Atomic(uint64_t) MFActivationExecuteCount = 0;
static _Atomic(uint64_t) MFActivationSelectCount = 0;
static _Atomic(uint64_t) MFActivationSetCurrentCount = 0;

static MFWorkspaceAppActivationTransactionObserver *
    MFActivationObserverInstance;

static const char *MFActivationUnqualifiedType(const char *types) {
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

static NSString *MFActivationBoundedString(NSString *value,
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

static NSString *MFActivationObjectToken(id object) {
    return object == nil ? @"" : [NSString stringWithFormat:@"%p",
        (__bridge void *)object];
}

static NSString *MFActivationObjectIdentity(id object) {
    return object == nil ? @"nil" : [NSString stringWithFormat:@"%@@%@",
        NSStringFromClass([object class]) ?: @"",
        MFActivationObjectToken(object)];
}

static Method MFActivationExactInstanceMethod(Class objectClass,
                                               NSString *selectorName) {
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

static NSString *MFActivationMethodTypes(Method method) {
    const char *types = method == NULL ? NULL : method_getTypeEncoding(method);
    return types == NULL ? @"" : MFActivationBoundedString(
        [NSString stringWithUTF8String:types], 180);
}

static id MFActivationObjectGetter(id object, NSString *selectorName) {
    if (object == nil || selectorName.length == 0) {
        return nil;
    }
    SEL selector = NSSelectorFromString(selectorName);
    Method method = class_getInstanceMethod([object class], selector);
    if (method == NULL || method_getNumberOfArguments(method) != 2) {
        return nil;
    }
    char *returnTypeCopy = method_copyReturnType(method);
    const char *returnType = MFActivationUnqualifiedType(returnTypeCopy);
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

static NSString *MFActivationScalarGetter(id object,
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
    const char *returnType = MFActivationUnqualifiedType(returnTypeCopy);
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

static NSUInteger MFActivationCollectionCount(id collection) {
    return [collection respondsToSelector:@selector(count)] ?
        [collection count] : 0;
}

static NSString *MFActivationEntityBundleIdentifier(id entity) {
    id application = MFActivationObjectGetter(entity, @"application");
    id bundleIdentifier = MFActivationObjectGetter(
        application, @"bundleIdentifier");
    if (![bundleIdentifier isKindOfClass:NSString.class]) {
        bundleIdentifier = MFActivationObjectGetter(
            entity, @"bundleIdentifier");
    }
    return [bundleIdentifier isKindOfClass:NSString.class] ?
        MFActivationBoundedString(bundleIdentifier, 160) : @"";
}

static NSString *MFActivationEntityBundles(id entities) {
    if (![entities conformsToProtocol:@protocol(NSFastEnumeration)]) {
        return @"";
    }
    NSMutableSet<NSString *> *bundleIdentifiers = [NSMutableSet set];
    NSUInteger visited = 0;
    for (id entity in entities) {
        if (visited >= MFActivationMaximumBundleItems) {
            break;
        }
        visited += 1;
        NSString *bundleIdentifier =
            MFActivationEntityBundleIdentifier(entity);
        if (bundleIdentifier.length > 0) {
            [bundleIdentifiers addObject:bundleIdentifier];
        }
    }
    NSArray<NSString *> *sorted = [bundleIdentifiers.allObjects
        sortedArrayUsingSelector:@selector(compare:)];
    return [sorted componentsJoinedByString:@","];
}

static NSDictionary<NSString *, id> *MFActivationContextSnapshot(id context) {
    id entities = MFActivationObjectGetter(
        context, @"applicationSceneEntities");
    id layoutState = MFActivationObjectGetter(context, @"layoutState");
    id elements = MFActivationObjectGetter(layoutState, @"elements");
    id orientationMap = MFActivationObjectGetter(
        layoutState, @"interfaceOrientationByLayoutElement");
    id layoutAttributes = MFActivationObjectGetter(
        layoutState, @"layoutAttributes");
    if (layoutAttributes == nil) {
        layoutAttributes = MFActivationObjectGetter(
            layoutState, @"elementIdentifiersToLayoutAttributes");
    }
    if (layoutAttributes == nil) {
        layoutAttributes = MFActivationObjectGetter(
            layoutState, @"displayItemLayoutAttributesMap");
    }
    return @{
        @"class": context == nil ? @"" :
            NSStringFromClass([context class]),
        @"token": MFActivationObjectToken(context),
        @"orientation": MFActivationScalarGetter(
            context, @"interfaceOrientation"),
        @"preferredOrientation": MFActivationScalarGetter(
            context, @"preferredInterfaceOrientation"),
        @"requestedSpace": MFActivationScalarGetter(
            context, @"requestedSpaceConfiguration"),
        @"requestedEnvironment": MFActivationScalarGetter(
            context, @"requestedUnlockedEnvironmentMode"),
        @"entityCount": @(MFActivationCollectionCount(entities)),
        @"bundles": MFActivationEntityBundles(entities),
        @"layoutClass": layoutState == nil ? @"" :
            NSStringFromClass([layoutState class]),
        @"layoutToken": MFActivationObjectToken(layoutState),
        @"layoutOrientation": MFActivationScalarGetter(
            layoutState, @"interfaceOrientation"),
        @"layoutSpace": MFActivationScalarGetter(
            layoutState, @"spaceConfiguration"),
        @"layoutEnvironment": MFActivationScalarGetter(
            layoutState, @"unlockedEnvironmentMode"),
        @"layoutElementCount": @(MFActivationCollectionCount(elements)),
        @"orientationMapCount": @(
            MFActivationCollectionCount(orientationMap)),
        @"layoutAttributeCount": @(
            MFActivationCollectionCount(layoutAttributes))
    };
}

static NSDictionary<NSString *, id> *MFActivationRequestSnapshot(id request) {
    id context = MFActivationObjectGetter(request, @"applicationContext");
    NSMutableDictionary<NSString *, id> *snapshot =
        [MFActivationContextSnapshot(context) mutableCopy];
    snapshot[@"requestClass"] = request == nil ? @"" :
        NSStringFromClass([request class]);
    snapshot[@"requestToken"] = MFActivationObjectToken(request);
    return [snapshot copy];
}

static BOOL MFActivationIsMainWorkspaceRequest(id request) {
    Class requestClass = NSClassFromString(
        @"SBMainWorkspaceTransitionRequest");
    return requestClass != Nil && [request isKindOfClass:requestClass];
}

static void MFActivationLogRequest(NSString *stage,
                                   NSString *boundary,
                                   uint64_t sequence,
                                   id workspace,
                                   NSDictionary<NSString *, id> *snapshot,
                                   NSString *suffix) {
    NSLog(@"[MeiFlow] small-window evidence stage=%@ boundary=%@ sequence=%llu mainThread=%d mainWorkspaceRequest=1 workspace=%@ request=%@@%@ context=%@@%@ bundles=%@ contextOrientation=%@ preferredOrientation=%@ requestedSpace=%@ requestedEnvironment=%@ entities=%lu layout=%@@%@ layoutOrientation=%@ layoutSpace=%@ layoutEnvironment=%@ layoutElements=%lu orientationMap=%lu layoutAttributes=%lu %@ setterInvoked=0 workspaceCommitted=0 businessMutation=0",
          stage,
          boundary,
          sequence,
          NSThread.isMainThread,
          MFActivationObjectIdentity(workspace),
          snapshot[@"requestClass"] ?: @"",
          snapshot[@"requestToken"] ?: @"",
          snapshot[@"class"] ?: @"",
          snapshot[@"token"] ?: @"",
          snapshot[@"bundles"] ?: @"",
          snapshot[@"orientation"] ?: @"-",
          snapshot[@"preferredOrientation"] ?: @"-",
          snapshot[@"requestedSpace"] ?: @"-",
          snapshot[@"requestedEnvironment"] ?: @"-",
          (unsigned long)[snapshot[@"entityCount"] unsignedIntegerValue],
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

static BOOL MFActivationShouldCapture(id request, uint64_t *sequenceOut) {
    if (!MFActivationIsMainWorkspaceRequest(request) ||
        MFActivationObserverInstance == nil) {
        if (sequenceOut != NULL) {
            *sequenceOut = 0;
        }
        return NO;
    }
    uint64_t sequence = atomic_fetch_add_explicit(
        &MFActivationBoundarySequence, 1, memory_order_relaxed) + 1;
    if (sequenceOut != NULL) {
        *sequenceOut = sequence;
    }
    return sequence <= MFActivationMaximumObservations;
}

static BOOL MFActivationExecuteHook(id workspace,
                                    SEL selector,
                                    id request) {
    uint64_t sequence = 0;
    BOOL capture = MFActivationShouldCapture(request, &sequence);
    NSDictionary<NSString *, id> *before = capture ?
        MFActivationRequestSnapshot(request) : @{};
    if (capture) {
        atomic_fetch_add_explicit(
            &MFActivationExecuteCount, 1, memory_order_relaxed);
        MFActivationLogRequest(
            @"workspace-app-activation-execute-enter-v178",
            @"execute", sequence, workspace, before,
            @"requestForwardedUnchanged=1 originalCallCountBefore=0");
    }
    BOOL result = MFActivationExecuteOriginal(workspace, selector, request);
    if (capture) {
        NSDictionary<NSString *, id> *after =
            MFActivationRequestSnapshot(request);
        MFActivationLogRequest(
            @"workspace-app-activation-execute-return-v178",
            @"execute", sequence, workspace, after,
            [NSString stringWithFormat:
                @"result=%d requestForwardedUnchanged=1 originalCallCount=1 returnValueForwardedUnchanged=1",
                result]);
    }
    return result;
}

static id MFActivationSelectHook(id workspace,
                                 SEL selector,
                                 id request) {
    uint64_t sequence = 0;
    BOOL capture = MFActivationShouldCapture(request, &sequence);
    NSDictionary<NSString *, id> *before = capture ?
        MFActivationRequestSnapshot(request) : @{};
    if (capture) {
        atomic_fetch_add_explicit(
            &MFActivationSelectCount, 1, memory_order_relaxed);
        MFActivationLogRequest(
            @"workspace-app-activation-select-enter-v178",
            @"select", sequence, workspace, before,
            @"requestForwardedUnchanged=1 originalCallCountBefore=0");
    }
    id transaction = MFActivationSelectOriginal(workspace, selector, request);
    if (capture) {
        NSDictionary<NSString *, id> *after =
            MFActivationRequestSnapshot(request);
        id transactionContext = MFActivationObjectGetter(
            transaction, @"transitionContext");
        NSDictionary<NSString *, id> *transactionSnapshot =
            MFActivationContextSnapshot(transactionContext);
        BOOL contextMatchesRequest = transactionContext != nil &&
            [after[@"token"] isEqualToString:
                transactionSnapshot[@"token"]];
        MFActivationLogRequest(
            @"workspace-app-activation-select-return-v178",
            @"select", sequence, workspace, after,
            [NSString stringWithFormat:
                @"transaction=%@ transactionContext=%@@%@ transactionContextOrientation=%@ transactionLayoutOrientation=%@ transactionLayoutElements=%lu transactionLayoutAttributes=%lu contextMatchesRequest=%d requestForwardedUnchanged=1 originalCallCount=1 transactionForwardedUnchanged=1",
                MFActivationObjectIdentity(transaction),
                transactionSnapshot[@"class"] ?: @"",
                transactionSnapshot[@"token"] ?: @"",
                transactionSnapshot[@"orientation"] ?: @"-",
                transactionSnapshot[@"layoutOrientation"] ?: @"-",
                (unsigned long)[transactionSnapshot[@"layoutElementCount"]
                    unsignedIntegerValue],
                (unsigned long)[transactionSnapshot[@"layoutAttributeCount"]
                    unsignedIntegerValue],
                contextMatchesRequest]);
    }
    return transaction;
}

static BOOL MFActivationSetCurrentHook(id workspace,
                                       SEL selector,
                                       id request,
                                       id fallbackProvider) {
    uint64_t sequence = 0;
    BOOL capture = MFActivationShouldCapture(request, &sequence);
    NSDictionary<NSString *, id> *before = capture ?
        MFActivationRequestSnapshot(request) : @{};
    if (capture) {
        atomic_fetch_add_explicit(
            &MFActivationSetCurrentCount, 1, memory_order_relaxed);
        MFActivationLogRequest(
            @"workspace-app-activation-set-current-enter-v178",
            @"set-current", sequence, workspace, before,
            [NSString stringWithFormat:
                @"fallbackProvider=%@ requestForwardedUnchanged=1 fallbackProviderForwardedUnchanged=1 fallbackProviderInvokedByObserver=0 originalCallCountBefore=0",
                MFActivationObjectToken(fallbackProvider)]);
    }
    BOOL result = MFActivationSetCurrentOriginal(
        workspace, selector, request, fallbackProvider);
    if (capture) {
        NSDictionary<NSString *, id> *after =
            MFActivationRequestSnapshot(request);
        MFActivationLogRequest(
            @"workspace-app-activation-set-current-return-v178",
            @"set-current", sequence, workspace, after,
            [NSString stringWithFormat:
                @"result=%d fallbackProvider=%@ requestForwardedUnchanged=1 fallbackProviderForwardedUnchanged=1 fallbackProviderInvokedByObserver=0 originalCallCount=1 returnValueForwardedUnchanged=1",
                result,
                MFActivationObjectToken(fallbackProvider)]);
    }
    return result;
}

@interface MFWorkspaceAppActivationTransactionObserver ()
@property (nonatomic, assign) BOOL started;
@property (nonatomic, assign) BOOL hooksInstalled;
@property (nonatomic, assign) NSUInteger installAttemptCount;

- (void)attemptHookInstallation;
@end

@implementation MFWorkspaceAppActivationTransactionObserver

+ (instancetype)sharedObserver {
    static MFWorkspaceAppActivationTransactionObserver *observer = nil;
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
    MFActivationObserverInstance = self;
    [self attemptHookInstallation];
}

- (void)attemptHookInstallation {
    if (self.hooksInstalled) {
        return;
    }
    self.installAttemptCount += 1;
    Class workspaceClass = NSClassFromString(@"SBMainWorkspace");
    NSString *executeName = @"_executeApplicationTransitionRequest:";
    NSString *selectName = @"_selectTransactionForAppActivationRequest:";
    NSString *setCurrentName =
        @"_setCurrentTransactionForRequest:fallbackProvider:";
    Method executeMethod = MFActivationExactInstanceMethod(
        workspaceClass, executeName);
    Method selectMethod = MFActivationExactInstanceMethod(
        workspaceClass, selectName);
    Method setCurrentMethod = MFActivationExactInstanceMethod(
        workspaceClass, setCurrentName);
    NSString *executeTypes = MFActivationMethodTypes(executeMethod);
    NSString *selectTypes = MFActivationMethodTypes(selectMethod);
    NSString *setCurrentTypes = MFActivationMethodTypes(setCurrentMethod);
    BOOL executeContract = executeMethod != NULL &&
        method_getNumberOfArguments(executeMethod) == 3 &&
        [executeTypes isEqualToString:@"B24@0:8@16"];
    BOOL selectContract = selectMethod != NULL &&
        method_getNumberOfArguments(selectMethod) == 3 &&
        [selectTypes isEqualToString:@"@24@0:8@16"];
    BOOL setCurrentContract = setCurrentMethod != NULL &&
        method_getNumberOfArguments(setCurrentMethod) == 4 &&
        [setCurrentTypes isEqualToString:@"B32@0:8@16@?24"];
    BOOL allContractsMatch = executeContract && selectContract &&
        setCurrentContract;
    if (!allContractsMatch) {
        NSLog(@"[MeiFlow] small-window evidence stage=workspace-app-activation-transaction-hook-v178 installed=0 attempt=%lu classAvailable=%d executeSelector=%@ executeTypes=%@ executeExact=%d selectSelector=%@ selectTypes=%@ selectExact=%d setCurrentSelector=%@ setCurrentTypes=%@ setCurrentExact=%d allOrNothing=1 setterInvoked=0 workspaceCommitted=0 businessMutation=0",
              (unsigned long)self.installAttemptCount,
              workspaceClass != Nil,
              executeName,
              executeTypes,
              executeContract,
              selectName,
              selectTypes,
              selectContract,
              setCurrentName,
              setCurrentTypes,
              setCurrentContract);
        if (self.installAttemptCount <
            MFActivationMaximumInstallAttempts) {
            dispatch_after(dispatch_time(
                DISPATCH_TIME_NOW, (int64_t)(0.50 * NSEC_PER_SEC)),
                dispatch_get_main_queue(), ^{
                    [self attemptHookInstallation];
                });
        }
        return;
    }
    MSHookMessageEx(
        workspaceClass,
        NSSelectorFromString(executeName),
        (IMP)MFActivationExecuteHook,
        (IMP *)&MFActivationExecuteOriginal);
    MSHookMessageEx(
        workspaceClass,
        NSSelectorFromString(selectName),
        (IMP)MFActivationSelectHook,
        (IMP *)&MFActivationSelectOriginal);
    MSHookMessageEx(
        workspaceClass,
        NSSelectorFromString(setCurrentName),
        (IMP)MFActivationSetCurrentHook,
        (IMP *)&MFActivationSetCurrentOriginal);
    self.hooksInstalled = MFActivationExecuteOriginal != NULL &&
        MFActivationSelectOriginal != NULL &&
        MFActivationSetCurrentOriginal != NULL;
    NSLog(@"[MeiFlow] small-window evidence stage=workspace-app-activation-transaction-hook-v178 installed=%d attempt=%lu classAvailable=1 executeTypes=%@ selectTypes=%@ setCurrentTypes=%@ exactClassMethods=3 allOrNothing=1 executeOriginalAvailable=%d selectOriginalAvailable=%d setCurrentOriginalAvailable=%d requestForwardedUnchanged=1 fallbackProviderForwardedUnchanged=1 fallbackProviderInvokedByObserver=0 originalCallCount=1 returnValuesForwardedUnchanged=1 setterInvoked=0 workspaceCommitted=0 businessMutation=0",
          self.hooksInstalled,
          (unsigned long)self.installAttemptCount,
          executeTypes,
          selectTypes,
          setCurrentTypes,
          MFActivationExecuteOriginal != NULL,
          MFActivationSelectOriginal != NULL,
          MFActivationSetCurrentOriginal != NULL);
}

- (NSDictionary<NSString *, id> *)diagnosticSnapshot {
    return @{
        @"started": @(self.started),
        @"hooksInstalled": @(self.hooksInstalled),
        @"installAttemptCount": @(self.installAttemptCount),
        @"boundarySequence": @(
            atomic_load_explicit(
                &MFActivationBoundarySequence, memory_order_relaxed)),
        @"executeCallCount": @(
            atomic_load_explicit(
                &MFActivationExecuteCount, memory_order_relaxed)),
        @"selectCallCount": @(
            atomic_load_explicit(
                &MFActivationSelectCount, memory_order_relaxed)),
        @"setCurrentCallCount": @(
            atomic_load_explicit(
                &MFActivationSetCurrentCount, memory_order_relaxed)),
        @"requestForwardedUnchanged": @YES,
        @"fallbackProviderForwardedUnchanged": @YES,
        @"fallbackProviderInvokedByObserver": @NO,
        @"originalCallCount": @1,
        @"returnValuesForwardedUnchanged": @YES,
        @"setterInvoked": @NO,
        @"workspaceCommitted": @NO,
        @"businessMutation": @NO
    };
}

@end
