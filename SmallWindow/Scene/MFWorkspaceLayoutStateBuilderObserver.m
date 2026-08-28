#import "MFWorkspaceLayoutStateBuilderObserver.h"

#import <UIKit/UIKit.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import <substrate.h>
#import <stdatomic.h>
#import <stdlib.h>
#import <string.h>

static const NSUInteger MFLayoutStateBuilderMaximumObservations = 128;
static const NSUInteger MFLayoutStateBuilderMaximumSummaryItems = 6;
static const NSUInteger MFLayoutStateBuilderMaximumInstallAttempts = 6;

static id (*MFLayoutStateBuilderOriginal)(id, SEL, id);
static _Atomic(uint64_t) MFLayoutStateBuilderSequence = 0;
static MFWorkspaceLayoutStateBuilderObserver *MFLayoutStateBuilderObserver;

static const char *MFLayoutStateBuilderUnqualifiedType(const char *types) {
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

static NSString *MFLayoutStateBuilderBoundedString(NSString *value,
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

static NSString *MFLayoutStateBuilderObjectToken(id object) {
    return object == nil ? @"" : [NSString stringWithFormat:@"%p",
        (__bridge void *)object];
}

static NSString *MFLayoutStateBuilderObjectIdentity(id object) {
    return object == nil ? @"nil" : [NSString stringWithFormat:@"%@@%@",
        NSStringFromClass([object class]) ?: @"",
        MFLayoutStateBuilderObjectToken(object)];
}

static Method MFLayoutStateBuilderExactInstanceMethod(Class objectClass,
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

static NSString *MFLayoutStateBuilderMethodTypes(Method method) {
    const char *types = method == NULL ? NULL : method_getTypeEncoding(method);
    return types == NULL ? @"" : MFLayoutStateBuilderBoundedString(
        [NSString stringWithUTF8String:types], 180);
}

static id MFLayoutStateBuilderObjectGetter(id object,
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
    const char *returnType = MFLayoutStateBuilderUnqualifiedType(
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

static NSString *MFLayoutStateBuilderScalarGetter(id object,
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
    const char *returnType = MFLayoutStateBuilderUnqualifiedType(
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

static NSUInteger MFLayoutStateBuilderCollectionCount(id collection) {
    return [collection respondsToSelector:@selector(count)] ?
        [collection count] : 0;
}

static NSString *MFLayoutStateBuilderEntityBundleIdentifier(id entity) {
    id application = MFLayoutStateBuilderObjectGetter(entity, @"application");
    id bundleIdentifier = MFLayoutStateBuilderObjectGetter(
        application, @"bundleIdentifier");
    if (![bundleIdentifier isKindOfClass:NSString.class]) {
        bundleIdentifier = MFLayoutStateBuilderObjectGetter(
            entity, @"bundleIdentifier");
    }
    return [bundleIdentifier isKindOfClass:NSString.class] ?
        bundleIdentifier : @"";
}

static NSString *MFLayoutStateBuilderEntityBundles(id entities) {
    if (![entities conformsToProtocol:@protocol(NSFastEnumeration)]) {
        return @"";
    }
    NSMutableSet<NSString *> *bundleIdentifiers = [NSMutableSet set];
    for (id entity in entities) {
        NSString *bundleIdentifier =
            MFLayoutStateBuilderEntityBundleIdentifier(entity);
        if (bundleIdentifier.length > 0) {
            [bundleIdentifiers addObject:bundleIdentifier];
        }
    }
    NSArray<NSString *> *sorted = [bundleIdentifiers.allObjects
        sortedArrayUsingSelector:@selector(compare:)];
    return [sorted componentsJoinedByString:@","];
}

static NSString *MFLayoutStateBuilderSafeValue(id value) {
    if ([value isKindOfClass:NSString.class]) {
        return MFLayoutStateBuilderBoundedString(value, 100);
    }
    if ([value isKindOfClass:NSNumber.class]) {
        return [(NSNumber *)value stringValue];
    }
    return MFLayoutStateBuilderObjectIdentity(value);
}

static NSString *MFLayoutStateBuilderCollectionSummary(id collection) {
    if (collection == nil) {
        return @"-";
    }
    NSMutableArray<NSString *> *items = [NSMutableArray array];
    if ([collection isKindOfClass:NSDictionary.class]) {
        NSArray *keys = [(NSDictionary *)collection allKeys];
        keys = [keys sortedArrayUsingComparator:^NSComparisonResult(id left,
                                                                     id right) {
            return [MFLayoutStateBuilderSafeValue(left)
                compare:MFLayoutStateBuilderSafeValue(right)];
        }];
        for (id key in keys) {
            if (items.count >= MFLayoutStateBuilderMaximumSummaryItems) {
                break;
            }
            id item = [(NSDictionary *)collection objectForKey:key];
            NSMutableArray<NSString *> *details = [NSMutableArray array];
            for (NSString *selectorName in @[
                    @"contentOrientation", @"sizingPolicy", @"layoutRole"
                ]) {
                NSString *value = MFLayoutStateBuilderScalarGetter(
                    item, selectorName);
                if (![value isEqualToString:@"-"]) {
                    [details addObject:[NSString stringWithFormat:@"%@=%@",
                        selectorName, value]];
                }
            }
            NSString *itemValue = [item isKindOfClass:NSString.class] ||
                [item isKindOfClass:NSNumber.class] ?
                    MFLayoutStateBuilderSafeValue(item) :
                    [NSString stringWithFormat:@"%@%@%@",
                        MFLayoutStateBuilderObjectIdentity(item),
                        details.count > 0 ? @"," : @"",
                        [details componentsJoinedByString:@","]];
            [items addObject:[NSString stringWithFormat:@"%@=>%@",
                MFLayoutStateBuilderSafeValue(key), itemValue]];
        }
    } else if ([collection conformsToProtocol:@protocol(NSFastEnumeration)]) {
        for (id item in collection) {
            if (items.count >= MFLayoutStateBuilderMaximumSummaryItems) {
                break;
            }
            id workspaceEntity = MFLayoutStateBuilderObjectGetter(
                item, @"workspaceEntity");
            NSString *bundleIdentifier =
                MFLayoutStateBuilderEntityBundleIdentifier(
                    workspaceEntity ?: item);
            [items addObject:[NSString stringWithFormat:@"%@%@%@",
                MFLayoutStateBuilderObjectIdentity(item),
                bundleIdentifier.length > 0 ? @",bundle=" : @"",
                bundleIdentifier]];
        }
    }
    return items.count == 0 ? @"-" : MFLayoutStateBuilderBoundedString(
        [items componentsJoinedByString:@"|"], 640);
}

static NSDictionary<NSString *, id> *MFLayoutStateBuilderStateSnapshot(
    id layoutState
) {
    id elements = MFLayoutStateBuilderObjectGetter(layoutState, @"elements");
    id orientationMap = MFLayoutStateBuilderObjectGetter(
        layoutState, @"interfaceOrientationByLayoutElement");
    id layoutAttributes = MFLayoutStateBuilderObjectGetter(
        layoutState, @"layoutAttributes");
    if (layoutAttributes == nil) {
        layoutAttributes = MFLayoutStateBuilderObjectGetter(
            layoutState, @"elementIdentifiersToLayoutAttributes");
    }
    if (layoutAttributes == nil) {
        layoutAttributes = MFLayoutStateBuilderObjectGetter(
            layoutState, @"displayItemLayoutAttributesMap");
    }
    return @{
        @"class": layoutState == nil ? @"" :
            NSStringFromClass([layoutState class]),
        @"token": MFLayoutStateBuilderObjectToken(layoutState),
        @"orientation": MFLayoutStateBuilderScalarGetter(
            layoutState, @"interfaceOrientation"),
        @"primaryOrientation": MFLayoutStateBuilderScalarGetter(
            layoutState, @"primaryElementInterfaceOrientation"),
        @"space": MFLayoutStateBuilderScalarGetter(
            layoutState, @"spaceConfiguration"),
        @"environment": MFLayoutStateBuilderScalarGetter(
            layoutState, @"unlockedEnvironmentMode"),
        @"elementsCount": @(
            MFLayoutStateBuilderCollectionCount(elements)),
        @"orientationMapCount": @(
            MFLayoutStateBuilderCollectionCount(orientationMap)),
        @"layoutAttributesCount": @(
            MFLayoutStateBuilderCollectionCount(layoutAttributes)),
        @"elements": MFLayoutStateBuilderCollectionSummary(elements),
        @"orientationMap":
            MFLayoutStateBuilderCollectionSummary(orientationMap),
        @"layoutAttributes":
            MFLayoutStateBuilderCollectionSummary(layoutAttributes)
    };
}

static NSDictionary<NSString *, id> *MFLayoutStateBuilderContextSnapshot(
    id context
) {
    id entities = MFLayoutStateBuilderObjectGetter(
        context, @"applicationSceneEntities");
    id requestedAttributes = MFLayoutStateBuilderObjectGetter(
        context, @"requestedEntityIdentifierToLayoutAttributes");
    id layoutState = MFLayoutStateBuilderObjectGetter(context, @"layoutState");
    return @{
        @"class": context == nil ? @"" : NSStringFromClass([context class]),
        @"token": MFLayoutStateBuilderObjectToken(context),
        @"orientation": MFLayoutStateBuilderScalarGetter(
            context, @"interfaceOrientation"),
        @"preferredOrientation": MFLayoutStateBuilderScalarGetter(
            context, @"preferredInterfaceOrientation"),
        @"requestedSpace": MFLayoutStateBuilderScalarGetter(
            context, @"requestedSpaceConfiguration"),
        @"requestedEnvironment": MFLayoutStateBuilderScalarGetter(
            context, @"requestedUnlockedEnvironmentMode"),
        @"entityCount": @(MFLayoutStateBuilderCollectionCount(entities)),
        @"bundles": MFLayoutStateBuilderEntityBundles(entities),
        @"requestedAttributesCount": @(
            MFLayoutStateBuilderCollectionCount(requestedAttributes)),
        @"layoutState": MFLayoutStateBuilderStateSnapshot(layoutState)
    };
}

@interface MFWorkspaceLayoutStateBuilderObserver ()
@property (nonatomic, assign) BOOL started;
@property (nonatomic, assign) BOOL hookInstalled;
@property (nonatomic, assign) NSUInteger installAttemptCount;
@property (nonatomic, assign) NSUInteger observedCallCount;
@property (nonatomic, assign) NSUInteger interestingCallCount;
@property (nonatomic, copy) NSDictionary<NSString *, id> *lastEvidence;

- (void)attemptHookInstallation;
- (void)recordRequest:(id)request
               context:(id)context
              sequence:(uint64_t)sequence
                before:(NSDictionary<NSString *, id> *)before
              returned:(id)returnedState;
@end

static id MFLayoutStateBuilderHook(id request, SEL selector, id context) {
    Class mainRequestClass = NSClassFromString(
        @"SBMainWorkspaceTransitionRequest");
    BOOL mainWorkspaceRequest = mainRequestClass != Nil &&
        [request isKindOfClass:mainRequestClass];
    uint64_t sequence = mainWorkspaceRequest ? atomic_fetch_add_explicit(
        &MFLayoutStateBuilderSequence, 1, memory_order_relaxed) + 1 : 0;
    MFWorkspaceLayoutStateBuilderObserver *observer =
        MFLayoutStateBuilderObserver;
    BOOL capture = observer != nil && mainWorkspaceRequest &&
        sequence <= MFLayoutStateBuilderMaximumObservations;
    NSDictionary<NSString *, id> *before = capture ?
        MFLayoutStateBuilderContextSnapshot(context) : @{};
    id returnedState = MFLayoutStateBuilderOriginal(request, selector, context);
    if (capture) {
        [observer recordRequest:request
                        context:context
                       sequence:sequence
                         before:before
                       returned:returnedState];
    }
    return returnedState;
}

@implementation MFWorkspaceLayoutStateBuilderObserver

+ (instancetype)sharedObserver {
    static MFWorkspaceLayoutStateBuilderObserver *observer = nil;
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
    MFLayoutStateBuilderObserver = self;
    [self attemptHookInstallation];
}

- (void)attemptHookInstallation {
    if (self.hookInstalled) {
        return;
    }
    self.installAttemptCount += 1;
    Class requestClass = NSClassFromString(@"SBWorkspaceTransitionRequest");
    NSString *selectorName =
        @"layoutStateForApplicationTransitionContext:";
    Method method = MFLayoutStateBuilderExactInstanceMethod(
        requestClass, selectorName);
    NSString *types = MFLayoutStateBuilderMethodTypes(method);
    BOOL exactContract = method != NULL &&
        method_getNumberOfArguments(method) == 3 &&
        [types isEqualToString:@"@24@0:8@16"];
    if (!exactContract) {
        NSLog(@"[MeiFlow] small-window evidence stage=layout-state-builder-hook-v176 installed=0 attempt=%lu classAvailable=%d selector=%@ types=%@ expectedTypes=@24@0:8@16 exactClassMethod=%d argumentForwardedUnchanged=1 originalCallCount=1 returnForwardedUnchanged=1 businessMutation=0",
              (unsigned long)self.installAttemptCount,
              requestClass != Nil,
              selectorName,
              types,
              method != NULL);
        if (self.installAttemptCount <
            MFLayoutStateBuilderMaximumInstallAttempts) {
            dispatch_after(dispatch_time(
                DISPATCH_TIME_NOW, (int64_t)(0.50 * NSEC_PER_SEC)),
                dispatch_get_main_queue(), ^{
                    [self attemptHookInstallation];
                });
        }
        return;
    }
    MSHookMessageEx(
        requestClass,
        NSSelectorFromString(selectorName),
        (IMP)MFLayoutStateBuilderHook,
        (IMP *)&MFLayoutStateBuilderOriginal);
    self.hookInstalled = MFLayoutStateBuilderOriginal != NULL;
    NSLog(@"[MeiFlow] small-window evidence stage=layout-state-builder-hook-v176 installed=%d attempt=%lu classAvailable=1 selector=%@ types=%@ expectedTypes=@24@0:8@16 exactClassMethod=1 originalAvailable=%d argumentForwardedUnchanged=1 originalCallCount=1 returnForwardedUnchanged=1 setterInvoked=0 workspaceCommitted=0 businessMutation=0",
          self.hookInstalled,
          (unsigned long)self.installAttemptCount,
          selectorName,
          types,
          MFLayoutStateBuilderOriginal != NULL);
}

- (void)recordRequest:(id)request
               context:(id)context
              sequence:(uint64_t)sequence
                before:(NSDictionary<NSString *, id> *)before
              returned:(id)returnedState {
    self.observedCallCount += 1;
    NSDictionary<NSString *, id> *after =
        MFLayoutStateBuilderContextSnapshot(context);
    NSDictionary<NSString *, id> *beforeState = [before[@"layoutState"]
        isKindOfClass:NSDictionary.class] ? before[@"layoutState"] : @{};
    NSDictionary<NSString *, id> *afterState = [after[@"layoutState"]
        isKindOfClass:NSDictionary.class] ? after[@"layoutState"] : @{};
    NSDictionary<NSString *, id> *returned =
        MFLayoutStateBuilderStateSnapshot(returnedState);
    NSString *bundles = [after[@"bundles"] isKindOfClass:NSString.class] ?
        after[@"bundles"] : @"";
    NSInteger returnedOrientation = [returned[@"orientation"] integerValue];
    BOOL interesting = bundles.length > 0 ||
        UIInterfaceOrientationIsLandscape(
            (UIInterfaceOrientation)returnedOrientation) ||
        [returned[@"elementsCount"] unsignedIntegerValue] > 0;
    if (interesting) {
        self.interestingCallCount += 1;
    }
    BOOL returnedMatchesAfter = returnedState != nil &&
        [returned[@"token"] isEqualToString:afterState[@"token"]];
    NSLog(@"[MeiFlow] small-window evidence stage=layout-state-builder-call-v176 sequence=%llu mainThread=%d mainWorkspaceRequest=1 request=%@ context=%@ bundles=%@ originalCallCount=1 argumentForwardedUnchanged=1 returnForwardedUnchanged=1 beforeState=%@@%@ returnedState=%@@%@ afterState=%@@%@ returnedMatchesAfter=%d beforeMatchesReturned=%d interesting=%d setterInvoked=0 workspaceCommitted=0 businessMutation=0",
          sequence,
          NSThread.isMainThread,
          MFLayoutStateBuilderObjectIdentity(request),
          MFLayoutStateBuilderObjectIdentity(context),
          bundles,
          beforeState[@"class"] ?: @"",
          beforeState[@"token"] ?: @"",
          returned[@"class"] ?: @"",
          returned[@"token"] ?: @"",
          afterState[@"class"] ?: @"",
          afterState[@"token"] ?: @"",
          returnedMatchesAfter,
          [beforeState[@"token"] isEqualToString:returned[@"token"]],
          interesting);
    if (interesting) {
        NSLog(@"[MeiFlow] small-window evidence stage=layout-state-builder-output-v176 sequence=%llu requestToken=%@ contextOrientation=%@ preferredOrientation=%@ requestedSpace=%@ requestedEnvironment=%@ requestedAttributes=%lu beforeOrientation=%@ returnedOrientation=%@ returnedPrimary=%@ returnedSpace=%@ returnedEnvironment=%@ returnedElements=%lu returnedOrientationMap=%lu returnedLayoutAttributes=%lu afterOrientation=%@ returnedMatchesAfter=%d setterInvoked=0 workspaceCommitted=0 businessMutation=0",
              sequence,
              MFLayoutStateBuilderObjectToken(request),
              after[@"orientation"] ?: @"-",
              after[@"preferredOrientation"] ?: @"-",
              after[@"requestedSpace"] ?: @"-",
              after[@"requestedEnvironment"] ?: @"-",
              (unsigned long)[after[@"requestedAttributesCount"]
                  unsignedIntegerValue],
              beforeState[@"orientation"] ?: @"-",
              returned[@"orientation"] ?: @"-",
              returned[@"primaryOrientation"] ?: @"-",
              returned[@"space"] ?: @"-",
              returned[@"environment"] ?: @"-",
              (unsigned long)[returned[@"elementsCount"]
                  unsignedIntegerValue],
              (unsigned long)[returned[@"orientationMapCount"]
                  unsignedIntegerValue],
              (unsigned long)[returned[@"layoutAttributesCount"]
                  unsignedIntegerValue],
              afterState[@"orientation"] ?: @"-",
              returnedMatchesAfter);
        NSLog(@"[MeiFlow] small-window evidence stage=layout-state-builder-mappings-v176 sequence=%llu requestToken=%@ elements=%@ orientationMap=%@ layoutAttributes=%@ getterOnly=1 setterInvoked=0 workspaceCommitted=0 businessMutation=0",
              sequence,
              MFLayoutStateBuilderObjectToken(request),
              returned[@"elements"] ?: @"-",
              returned[@"orientationMap"] ?: @"-",
              returned[@"layoutAttributes"] ?: @"-");
    }
    self.lastEvidence = @{
        @"sequence": @(sequence),
        @"interesting": @(interesting),
        @"before": before ?: @{},
        @"returned": returned ?: @{},
        @"after": after ?: @{},
        @"returnedMatchesAfter": @(returnedMatchesAfter),
        @"argumentForwardedUnchanged": @YES,
        @"originalCallCount": @1,
        @"returnForwardedUnchanged": @YES,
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
        @"argumentForwardedUnchanged": @YES,
        @"originalCallCount": @1,
        @"returnForwardedUnchanged": @YES,
        @"setterInvoked": @NO,
        @"workspaceCommitted": @NO,
        @"businessMutation": @NO
    };
}

@end
