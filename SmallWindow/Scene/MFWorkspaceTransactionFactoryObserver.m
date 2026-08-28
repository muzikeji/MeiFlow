#import "MFWorkspaceTransactionFactoryObserver.h"

#import <UIKit/UIKit.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import <substrate.h>
#import <stdatomic.h>
#import <stdlib.h>
#import <string.h>

static const NSUInteger MFTransactionFactoryMaximumObservations = 128;
static const NSUInteger MFTransactionFactoryMaximumSummaryItems = 6;
static const NSUInteger MFTransactionFactoryMaximumInstallAttempts = 6;

static id (*MFTransactionFactoryOriginal)(id, SEL, id);
static _Atomic(uint64_t) MFTransactionFactorySequence = 0;
static MFWorkspaceTransactionFactoryObserver *MFTransactionFactoryObserver;

static const char *MFTransactionFactoryUnqualifiedType(const char *types) {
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

static NSString *MFTransactionFactoryBoundedString(NSString *value,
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

static NSString *MFTransactionFactoryObjectToken(id object) {
    return object == nil ? @"" : [NSString stringWithFormat:@"%p",
        (__bridge void *)object];
}

static NSString *MFTransactionFactoryObjectIdentity(id object) {
    return object == nil ? @"nil" : [NSString stringWithFormat:@"%@@%@",
        NSStringFromClass([object class]) ?: @"",
        MFTransactionFactoryObjectToken(object)];
}

static Method MFTransactionFactoryExactInstanceMethod(Class objectClass,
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

static NSString *MFTransactionFactoryMethodTypes(Method method) {
    const char *types = method == NULL ? NULL : method_getTypeEncoding(method);
    return types == NULL ? @"" : MFTransactionFactoryBoundedString(
        [NSString stringWithUTF8String:types], 180);
}

static id MFTransactionFactoryObjectGetter(id object,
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
    const char *returnType = MFTransactionFactoryUnqualifiedType(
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

static NSString *MFTransactionFactoryScalarGetter(id object,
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
    const char *returnType = MFTransactionFactoryUnqualifiedType(
        returnTypeCopy);
    NSString *value = @"-";
    @try {
        if (returnType != NULL &&
            strchr("cCsSiIlLqQB", returnType[0]) != NULL) {
            long long (*getter)(id, SEL) = (void *)objc_msgSend;
            value = [NSString stringWithFormat:@"%lld",
                getter(object, selector)];
        } else if (returnType != NULL && returnType[0] == 'd') {
            double (*getter)(id, SEL) = (void *)objc_msgSend;
            value = [NSString stringWithFormat:@"%.6f",
                getter(object, selector)];
        } else if (returnType != NULL && returnType[0] == 'f') {
            float (*getter)(id, SEL) = (void *)objc_msgSend;
            value = [NSString stringWithFormat:@"%.6f",
                getter(object, selector)];
        }
    } @catch (NSException *exception) {
        value = [NSString stringWithFormat:@"exception:%@",
            exception.name ?: @""];
    }
    free(returnTypeCopy);
    return value;
}

static NSUInteger MFTransactionFactoryCollectionCount(id collection) {
    return [collection respondsToSelector:@selector(count)] ?
        [collection count] : 0;
}

static NSString *MFTransactionFactoryEntityBundleIdentifier(id entity) {
    id application = MFTransactionFactoryObjectGetter(entity, @"application");
    id bundleIdentifier = MFTransactionFactoryObjectGetter(
        application, @"bundleIdentifier");
    if (![bundleIdentifier isKindOfClass:NSString.class]) {
        bundleIdentifier = MFTransactionFactoryObjectGetter(
            entity, @"bundleIdentifier");
    }
    return [bundleIdentifier isKindOfClass:NSString.class] ?
        bundleIdentifier : @"";
}

static NSString *MFTransactionFactoryEntityBundles(id entities) {
    if (![entities conformsToProtocol:@protocol(NSFastEnumeration)]) {
        return @"";
    }
    NSMutableSet<NSString *> *bundleIdentifiers = [NSMutableSet set];
    for (id entity in entities) {
        NSString *bundleIdentifier =
            MFTransactionFactoryEntityBundleIdentifier(entity);
        if (bundleIdentifier.length > 0) {
            [bundleIdentifiers addObject:bundleIdentifier];
        }
    }
    NSArray<NSString *> *sorted = [bundleIdentifiers.allObjects
        sortedArrayUsingSelector:@selector(compare:)];
    return [sorted componentsJoinedByString:@","];
}

static NSString *MFTransactionFactorySafeValue(id value) {
    if ([value isKindOfClass:NSString.class]) {
        return MFTransactionFactoryBoundedString(value, 100);
    }
    if ([value isKindOfClass:NSNumber.class]) {
        return [(NSNumber *)value stringValue];
    }
    return MFTransactionFactoryObjectIdentity(value);
}

static NSString *MFTransactionFactoryCollectionSummary(id collection) {
    if (collection == nil) {
        return @"-";
    }
    NSMutableArray<NSString *> *items = [NSMutableArray array];
    if ([collection isKindOfClass:NSDictionary.class]) {
        NSArray *keys = [(NSDictionary *)collection allKeys];
        keys = [keys sortedArrayUsingComparator:^NSComparisonResult(id left,
                                                                     id right) {
            return [MFTransactionFactorySafeValue(left)
                compare:MFTransactionFactorySafeValue(right)];
        }];
        for (id key in keys) {
            if (items.count >= MFTransactionFactoryMaximumSummaryItems) {
                break;
            }
            id item = [(NSDictionary *)collection objectForKey:key];
            NSMutableArray<NSString *> *details = [NSMutableArray array];
            for (NSString *selectorName in @[
                    @"contentOrientation", @"sizingPolicy", @"layoutRole"
                ]) {
                NSString *value = MFTransactionFactoryScalarGetter(
                    item, selectorName);
                if (![value isEqualToString:@"-"]) {
                    [details addObject:[NSString stringWithFormat:@"%@=%@",
                        selectorName, value]];
                }
            }
            NSString *itemValue = [item isKindOfClass:NSString.class] ||
                [item isKindOfClass:NSNumber.class] ?
                    MFTransactionFactorySafeValue(item) :
                    [NSString stringWithFormat:@"%@%@%@",
                        MFTransactionFactoryObjectIdentity(item),
                        details.count > 0 ? @"," : @"",
                        [details componentsJoinedByString:@","]];
            [items addObject:[NSString stringWithFormat:@"%@=>%@",
                MFTransactionFactorySafeValue(key), itemValue]];
        }
    } else if ([collection conformsToProtocol:@protocol(NSFastEnumeration)]) {
        for (id item in collection) {
            if (items.count >= MFTransactionFactoryMaximumSummaryItems) {
                break;
            }
            id workspaceEntity = MFTransactionFactoryObjectGetter(
                item, @"workspaceEntity");
            NSString *bundleIdentifier =
                MFTransactionFactoryEntityBundleIdentifier(
                    workspaceEntity ?: item);
            [items addObject:[NSString stringWithFormat:@"%@%@%@",
                MFTransactionFactoryObjectIdentity(item),
                bundleIdentifier.length > 0 ? @",bundle=" : @"",
                bundleIdentifier]];
        }
    }
    return items.count == 0 ? @"-" : MFTransactionFactoryBoundedString(
        [items componentsJoinedByString:@"|"], 640);
}

static NSDictionary<NSString *, id> *MFTransactionFactoryStateSnapshot(
    id layoutState
) {
    id elements = MFTransactionFactoryObjectGetter(layoutState, @"elements");
    id orientationMap = MFTransactionFactoryObjectGetter(
        layoutState, @"interfaceOrientationByLayoutElement");
    id layoutAttributes = MFTransactionFactoryObjectGetter(
        layoutState, @"layoutAttributes");
    if (layoutAttributes == nil) {
        layoutAttributes = MFTransactionFactoryObjectGetter(
            layoutState, @"elementIdentifiersToLayoutAttributes");
    }
    if (layoutAttributes == nil) {
        layoutAttributes = MFTransactionFactoryObjectGetter(
            layoutState, @"displayItemLayoutAttributesMap");
    }
    return @{
        @"class": layoutState == nil ? @"" :
            NSStringFromClass([layoutState class]),
        @"token": MFTransactionFactoryObjectToken(layoutState),
        @"orientation": MFTransactionFactoryScalarGetter(
            layoutState, @"interfaceOrientation"),
        @"primaryOrientation": MFTransactionFactoryScalarGetter(
            layoutState, @"primaryElementInterfaceOrientation"),
        @"space": MFTransactionFactoryScalarGetter(
            layoutState, @"spaceConfiguration"),
        @"environment": MFTransactionFactoryScalarGetter(
            layoutState, @"unlockedEnvironmentMode"),
        @"elementsCount": @(MFTransactionFactoryCollectionCount(elements)),
        @"orientationMapCount": @(
            MFTransactionFactoryCollectionCount(orientationMap)),
        @"layoutAttributesCount": @(
            MFTransactionFactoryCollectionCount(layoutAttributes)),
        @"elements": MFTransactionFactoryCollectionSummary(elements),
        @"orientationMap":
            MFTransactionFactoryCollectionSummary(orientationMap),
        @"layoutAttributes":
            MFTransactionFactoryCollectionSummary(layoutAttributes)
    };
}

static NSDictionary<NSString *, id> *MFTransactionFactoryContextSnapshot(
    id context
) {
    id entities = MFTransactionFactoryObjectGetter(
        context, @"applicationSceneEntities");
    id layoutState = MFTransactionFactoryObjectGetter(context, @"layoutState");
    return @{
        @"class": context == nil ? @"" : NSStringFromClass([context class]),
        @"token": MFTransactionFactoryObjectToken(context),
        @"orientation": MFTransactionFactoryScalarGetter(
            context, @"interfaceOrientation"),
        @"preferredOrientation": MFTransactionFactoryScalarGetter(
            context, @"preferredInterfaceOrientation"),
        @"requestedSpace": MFTransactionFactoryScalarGetter(
            context, @"requestedSpaceConfiguration"),
        @"requestedEnvironment": MFTransactionFactoryScalarGetter(
            context, @"requestedUnlockedEnvironmentMode"),
        @"entityCount": @(MFTransactionFactoryCollectionCount(entities)),
        @"bundles": MFTransactionFactoryEntityBundles(entities),
        @"layoutState": MFTransactionFactoryStateSnapshot(layoutState)
    };
}

static NSDictionary<NSString *, id> *MFTransactionFactoryRequestSnapshot(
    id request
) {
    id context = MFTransactionFactoryObjectGetter(
        request, @"applicationContext");
    NSMutableDictionary<NSString *, id> *snapshot =
        [MFTransactionFactoryContextSnapshot(context) mutableCopy];
    snapshot[@"requestClass"] = request == nil ? @"" :
        NSStringFromClass([request class]);
    snapshot[@"requestToken"] = MFTransactionFactoryObjectToken(request);
    return [snapshot copy];
}

@interface MFWorkspaceTransactionFactoryObserver ()
@property (nonatomic, assign) BOOL started;
@property (nonatomic, assign) BOOL hookInstalled;
@property (nonatomic, assign) NSUInteger installAttemptCount;
@property (nonatomic, assign) NSUInteger observedCallCount;
@property (nonatomic, assign) NSUInteger interestingCallCount;
@property (nonatomic, copy) NSDictionary<NSString *, id> *lastEvidence;

- (void)attemptHookInstallation;
- (void)recordWorkspace:(id)workspace
                 request:(id)request
                sequence:(uint64_t)sequence
                  before:(NSDictionary<NSString *, id> *)before
             transaction:(id)transaction;
@end

static id MFTransactionFactoryHook(id workspace,
                                   SEL selector,
                                   id request) {
    Class mainRequestClass = NSClassFromString(
        @"SBMainWorkspaceTransitionRequest");
    BOOL mainWorkspaceRequest = mainRequestClass != Nil &&
        [request isKindOfClass:mainRequestClass];
    uint64_t sequence = mainWorkspaceRequest ? atomic_fetch_add_explicit(
        &MFTransactionFactorySequence, 1, memory_order_relaxed) + 1 : 0;
    MFWorkspaceTransactionFactoryObserver *observer =
        MFTransactionFactoryObserver;
    BOOL capture = observer != nil && mainWorkspaceRequest &&
        sequence <= MFTransactionFactoryMaximumObservations;
    NSDictionary<NSString *, id> *before = capture ?
        MFTransactionFactoryRequestSnapshot(request) : @{};
    id transaction = MFTransactionFactoryOriginal(workspace, selector, request);
    if (capture) {
        [observer recordWorkspace:workspace
                          request:request
                         sequence:sequence
                           before:before
                      transaction:transaction];
    }
    return transaction;
}

@implementation MFWorkspaceTransactionFactoryObserver

+ (instancetype)sharedObserver {
    static MFWorkspaceTransactionFactoryObserver *observer = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        observer = [self new];
        observer.lastEvidence = @{};
    });
    return observer;
}

- (void)start {
    if (self.started) {
        return;
    }
    self.started = YES;
    MFTransactionFactoryObserver = self;
    [self attemptHookInstallation];
}

- (void)attemptHookInstallation {
    if (self.hookInstalled) {
        return;
    }
    self.installAttemptCount += 1;
    Class workspaceClass = NSClassFromString(@"SBMainWorkspace");
    NSString *selectorName = @"_transactionForTransitionRequest:";
    Method method = MFTransactionFactoryExactInstanceMethod(
        workspaceClass, selectorName);
    NSString *types = MFTransactionFactoryMethodTypes(method);
    BOOL exactContract = method != NULL &&
        method_getNumberOfArguments(method) == 3 &&
        [types isEqualToString:@"@24@0:8@16"];
    if (!exactContract) {
        NSLog(@"[MeiFlow] small-window evidence stage=workspace-transaction-factory-hook-v177 installed=0 attempt=%lu classAvailable=%d selector=%@ types=%@ expectedTypes=@24@0:8@16 exactClassMethod=%d requestForwardedUnchanged=1 originalCallCount=1 transactionForwardedUnchanged=1 businessMutation=0",
              (unsigned long)self.installAttemptCount,
              workspaceClass != Nil,
              selectorName,
              types,
              method != NULL);
        if (self.installAttemptCount <
            MFTransactionFactoryMaximumInstallAttempts) {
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
        NSSelectorFromString(selectorName),
        (IMP)MFTransactionFactoryHook,
        (IMP *)&MFTransactionFactoryOriginal);
    self.hookInstalled = MFTransactionFactoryOriginal != NULL;
    NSLog(@"[MeiFlow] small-window evidence stage=workspace-transaction-factory-hook-v177 installed=%d attempt=%lu classAvailable=1 selector=%@ types=%@ expectedTypes=@24@0:8@16 exactClassMethod=1 originalAvailable=%d requestForwardedUnchanged=1 originalCallCount=1 transactionForwardedUnchanged=1 setterInvoked=0 workspaceCommitted=0 businessMutation=0",
          self.hookInstalled,
          (unsigned long)self.installAttemptCount,
          selectorName,
          types,
          MFTransactionFactoryOriginal != NULL);
}

- (void)recordWorkspace:(id)workspace
                 request:(id)request
                sequence:(uint64_t)sequence
                  before:(NSDictionary<NSString *, id> *)before
             transaction:(id)transaction {
    self.observedCallCount += 1;
    NSDictionary<NSString *, id> *after =
        MFTransactionFactoryRequestSnapshot(request);
    id transactionContextObject = MFTransactionFactoryObjectGetter(
        transaction, @"transitionContext");
    NSDictionary<NSString *, id> *transactionContext =
        MFTransactionFactoryContextSnapshot(transactionContextObject);
    NSDictionary<NSString *, id> *beforeState = [before[@"layoutState"]
        isKindOfClass:NSDictionary.class] ? before[@"layoutState"] : @{};
    NSDictionary<NSString *, id> *afterState = [after[@"layoutState"]
        isKindOfClass:NSDictionary.class] ? after[@"layoutState"] : @{};
    NSDictionary<NSString *, id> *transactionState =
        [transactionContext[@"layoutState"] isKindOfClass:NSDictionary.class] ?
            transactionContext[@"layoutState"] : @{};
    NSString *bundles = [after[@"bundles"] isKindOfClass:NSString.class] ?
        after[@"bundles"] : @"";
    NSInteger afterOrientation = [afterState[@"orientation"] integerValue];
    NSInteger transactionOrientation =
        [transactionState[@"orientation"] integerValue];
    BOOL interesting = bundles.length > 0 ||
        UIInterfaceOrientationIsLandscape(
            (UIInterfaceOrientation)afterOrientation) ||
        UIInterfaceOrientationIsLandscape(
            (UIInterfaceOrientation)transactionOrientation) ||
        [afterState[@"elementsCount"] unsignedIntegerValue] > 0 ||
        [transactionState[@"elementsCount"] unsignedIntegerValue] > 0;
    if (interesting) {
        self.interestingCallCount += 1;
    }
    BOOL contextMatchesTransaction = transactionContextObject != nil &&
        [after[@"token"] isEqualToString:transactionContext[@"token"]];
    NSLog(@"[MeiFlow] small-window evidence stage=workspace-transaction-factory-call-v177 sequence=%llu mainThread=%d mainWorkspaceRequest=1 workspace=%@ request=%@ bundles=%@ originalCallCount=1 requestForwardedUnchanged=1 transactionForwardedUnchanged=1 beforeContext=%@@%@ afterContext=%@@%@ transaction=%@ transactionContext=%@@%@ contextMatchesTransaction=%d interesting=%d setterInvoked=0 workspaceCommitted=0 businessMutation=0",
          sequence,
          NSThread.isMainThread,
          MFTransactionFactoryObjectIdentity(workspace),
          MFTransactionFactoryObjectIdentity(request),
          bundles,
          before[@"class"] ?: @"",
          before[@"token"] ?: @"",
          after[@"class"] ?: @"",
          after[@"token"] ?: @"",
          MFTransactionFactoryObjectIdentity(transaction),
          transactionContext[@"class"] ?: @"",
          transactionContext[@"token"] ?: @"",
          contextMatchesTransaction,
          interesting);
    if (interesting) {
        NSLog(@"[MeiFlow] small-window evidence stage=workspace-transaction-factory-output-v177 sequence=%llu requestToken=%@ transactionClass=%@ beforeOrientation=%@ beforeSpace=%@ beforeEnvironment=%@ beforeElements=%lu afterOrientation=%@ afterSpace=%@ afterEnvironment=%@ afterElements=%lu afterLayoutAttributes=%lu transactionOrientation=%@ transactionSpace=%@ transactionEnvironment=%@ transactionElements=%lu transactionLayoutAttributes=%lu contextMatchesTransaction=%d setterInvoked=0 workspaceCommitted=0 businessMutation=0",
              sequence,
              after[@"requestToken"] ?: @"",
              transaction == nil ? @"" :
                  NSStringFromClass([transaction class]),
              beforeState[@"orientation"] ?: @"-",
              beforeState[@"space"] ?: @"-",
              beforeState[@"environment"] ?: @"-",
              (unsigned long)[beforeState[@"elementsCount"]
                  unsignedIntegerValue],
              afterState[@"orientation"] ?: @"-",
              afterState[@"space"] ?: @"-",
              afterState[@"environment"] ?: @"-",
              (unsigned long)[afterState[@"elementsCount"]
                  unsignedIntegerValue],
              (unsigned long)[afterState[@"layoutAttributesCount"]
                  unsignedIntegerValue],
              transactionState[@"orientation"] ?: @"-",
              transactionState[@"space"] ?: @"-",
              transactionState[@"environment"] ?: @"-",
              (unsigned long)[transactionState[@"elementsCount"]
                  unsignedIntegerValue],
              (unsigned long)[transactionState[@"layoutAttributesCount"]
                  unsignedIntegerValue],
              contextMatchesTransaction);
        NSLog(@"[MeiFlow] small-window evidence stage=workspace-transaction-factory-mappings-v177 sequence=%llu requestToken=%@ afterElements=%@ afterOrientationMap=%@ afterLayoutAttributes=%@ transactionElements=%@ transactionOrientationMap=%@ transactionLayoutAttributes=%@ getterOnly=1 setterInvoked=0 workspaceCommitted=0 businessMutation=0",
              sequence,
              after[@"requestToken"] ?: @"",
              afterState[@"elements"] ?: @"-",
              afterState[@"orientationMap"] ?: @"-",
              afterState[@"layoutAttributes"] ?: @"-",
              transactionState[@"elements"] ?: @"-",
              transactionState[@"orientationMap"] ?: @"-",
              transactionState[@"layoutAttributes"] ?: @"-");
    }
    self.lastEvidence = @{
        @"sequence": @(sequence),
        @"interesting": @(interesting),
        @"before": before ?: @{},
        @"after": after ?: @{},
        @"transactionClass": transaction == nil ? @"" :
            NSStringFromClass([transaction class]),
        @"transactionToken": MFTransactionFactoryObjectToken(transaction),
        @"transactionContext": transactionContext ?: @{},
        @"contextMatchesTransaction": @(contextMatchesTransaction),
        @"requestForwardedUnchanged": @YES,
        @"originalCallCount": @1,
        @"transactionForwardedUnchanged": @YES,
        @"businessMutation": @NO
    };
}

- (NSDictionary<NSString *, id> *)diagnosticSnapshot {
    return @{
        @"started": @(self.started),
        @"hookInstalled": @(self.hookInstalled),
        @"installAttemptCount": @(self.installAttemptCount),
        @"observedCallCount": @(self.observedCallCount),
        @"interestingCallCount": @(self.interestingCallCount),
        @"lastEvidence": self.lastEvidence ?: @{},
        @"requestForwardedUnchanged": @YES,
        @"originalCallCount": @1,
        @"transactionForwardedUnchanged": @YES,
        @"setterInvoked": @NO,
        @"workspaceCommitted": @NO,
        @"businessMutation": @NO
    };
}

@end
