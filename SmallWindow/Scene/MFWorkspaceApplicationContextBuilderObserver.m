#import "MFWorkspaceApplicationContextBuilderObserver.h"

#import "MFSmallWindowEnvironment.h"
#import "MFSmallWindowInstalledOrientationPolicy.h"
#import "MFSmallWindowOrientationGeometry.h"

#import <objc/message.h>
#import <objc/runtime.h>
#import <substrate.h>
#import <stdatomic.h>
#import <stdlib.h>
#import <string.h>

static const NSUInteger MFWorkspaceBuilderMaximumHookObservations = 64;
static const NSUInteger MFWorkspaceBuilderMaximumFrontDisplaySnapshots = 4;
static const NSUInteger MFWorkspaceBuilderMaximumSummaryItems = 6;
static const NSUInteger MFWorkspaceBuilderMaximumInstallAttempts = 6;

static void (*MFWorkspaceBuilderOriginalModifyApplicationContext)(
    id, SEL, id);
static _Atomic(uint64_t) MFWorkspaceBuilderHookSequence = 0;
static MFWorkspaceApplicationContextBuilderObserver *
    MFWorkspaceBuilderObserverInstance;

static const char *MFWorkspaceBuilderUnqualifiedType(const char *types) {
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

static NSString *MFWorkspaceBuilderBoundedString(NSString *value,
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

static NSString *MFWorkspaceBuilderObjectToken(id object) {
    return object == nil ? @"" : [NSString stringWithFormat:@"%p",
        (__bridge void *)object];
}

static NSString *MFWorkspaceBuilderObjectIdentity(id object) {
    return object == nil ? @"nil" : [NSString stringWithFormat:@"%@@%@",
        NSStringFromClass([object class]) ?: @"",
        MFWorkspaceBuilderObjectToken(object)];
}

static Method MFWorkspaceBuilderExactInstanceMethod(Class objectClass,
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

static NSString *MFWorkspaceBuilderMethodTypes(Method method) {
    const char *types = method == NULL ? NULL : method_getTypeEncoding(method);
    return types == NULL ? @"" : MFWorkspaceBuilderBoundedString(
        [NSString stringWithUTF8String:types], 180);
}

static id MFWorkspaceBuilderObjectGetter(id object,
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
    const char *returnType = MFWorkspaceBuilderUnqualifiedType(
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

static NSString *MFWorkspaceBuilderScalarGetter(id object,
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
    const char *returnType = MFWorkspaceBuilderUnqualifiedType(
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

static NSUInteger MFWorkspaceBuilderCollectionCount(id collection) {
    return [collection respondsToSelector:@selector(count)] ?
        [collection count] : 0;
}

static NSString *MFWorkspaceBuilderEntityBundleIdentifier(id entity) {
    id application = MFWorkspaceBuilderObjectGetter(entity, @"application");
    id bundleIdentifier = MFWorkspaceBuilderObjectGetter(
        application, @"bundleIdentifier");
    if (![bundleIdentifier isKindOfClass:NSString.class]) {
        bundleIdentifier = MFWorkspaceBuilderObjectGetter(
            entity, @"bundleIdentifier");
    }
    return [bundleIdentifier isKindOfClass:NSString.class] ?
        bundleIdentifier : @"";
}

static NSString *MFWorkspaceBuilderEntityBundles(id entities) {
    if (![entities conformsToProtocol:@protocol(NSFastEnumeration)]) {
        return @"";
    }
    NSMutableSet<NSString *> *bundleIdentifiers = [NSMutableSet set];
    for (id entity in entities) {
        NSString *bundleIdentifier =
            MFWorkspaceBuilderEntityBundleIdentifier(entity);
        if (bundleIdentifier.length > 0) {
            [bundleIdentifiers addObject:bundleIdentifier];
        }
    }
    NSArray<NSString *> *sorted = [bundleIdentifiers.allObjects
        sortedArrayUsingSelector:@selector(compare:)];
    return [sorted componentsJoinedByString:@","];
}

static NSString *MFWorkspaceBuilderSafeValue(id value) {
    if ([value isKindOfClass:NSString.class]) {
        return MFWorkspaceBuilderBoundedString(value, 100);
    }
    if ([value isKindOfClass:NSNumber.class]) {
        return [(NSNumber *)value stringValue];
    }
    return MFWorkspaceBuilderObjectIdentity(value);
}

static NSString *MFWorkspaceBuilderCollectionSummary(id collection) {
    if (collection == nil) {
        return @"-";
    }
    NSMutableArray<NSString *> *items = [NSMutableArray array];
    if ([collection isKindOfClass:NSDictionary.class]) {
        NSArray *keys = [(NSDictionary *)collection allKeys];
        keys = [keys sortedArrayUsingComparator:^NSComparisonResult(id left,
                                                                     id right) {
            return [MFWorkspaceBuilderSafeValue(left)
                compare:MFWorkspaceBuilderSafeValue(right)];
        }];
        for (id key in keys) {
            if (items.count >= MFWorkspaceBuilderMaximumSummaryItems) {
                break;
            }
            id item = [(NSDictionary *)collection objectForKey:key];
            NSMutableArray<NSString *> *details = [NSMutableArray array];
            for (NSString *selectorName in @[
                    @"contentOrientation", @"sizingPolicy", @"layoutRole"
                ]) {
                NSString *value = MFWorkspaceBuilderScalarGetter(
                    item, selectorName);
                if (![value isEqualToString:@"-"]) {
                    [details addObject:[NSString stringWithFormat:@"%@=%@",
                        selectorName, value]];
                }
            }
            NSString *itemValue = [item isKindOfClass:NSString.class] ||
                [item isKindOfClass:NSNumber.class] ?
                    MFWorkspaceBuilderSafeValue(item) :
                    [NSString stringWithFormat:@"%@%@%@",
                        MFWorkspaceBuilderObjectIdentity(item),
                        details.count > 0 ? @"," : @"",
                        [details componentsJoinedByString:@","]];
            [items addObject:[NSString stringWithFormat:@"%@=>%@",
                MFWorkspaceBuilderSafeValue(key), itemValue]];
        }
    } else if ([collection conformsToProtocol:@protocol(NSFastEnumeration)]) {
        for (id item in collection) {
            if (items.count >= MFWorkspaceBuilderMaximumSummaryItems) {
                break;
            }
            NSString *bundleIdentifier =
                MFWorkspaceBuilderEntityBundleIdentifier(item);
            [items addObject:[NSString stringWithFormat:@"%@%@%@",
                MFWorkspaceBuilderObjectIdentity(item),
                bundleIdentifier.length > 0 ? @",bundle=" : @"",
                bundleIdentifier]];
        }
    }
    return items.count == 0 ? @"-" : MFWorkspaceBuilderBoundedString(
        [items componentsJoinedByString:@"|"], 640);
}

static NSDictionary<NSString *, id> *MFWorkspaceBuilderRequestSnapshot(
    id request
) {
    id context = MFWorkspaceBuilderObjectGetter(request, @"applicationContext");
    id layoutState = MFWorkspaceBuilderObjectGetter(context, @"layoutState");
    id previousLayoutState = MFWorkspaceBuilderObjectGetter(
        context, @"previousLayoutState");
    id applicationEntities = MFWorkspaceBuilderObjectGetter(
        context, @"applicationSceneEntities");
    id requestedAttributes = MFWorkspaceBuilderObjectGetter(
        context, @"requestedEntityIdentifierToLayoutAttributes");
    id layoutElements = MFWorkspaceBuilderObjectGetter(
        layoutState, @"elements");
    id orientationMap = MFWorkspaceBuilderObjectGetter(
        layoutState, @"interfaceOrientationByLayoutElement");
    id layoutAttributes = MFWorkspaceBuilderObjectGetter(
        layoutState, @"layoutAttributes");
    if (layoutAttributes == nil) {
        layoutAttributes = MFWorkspaceBuilderObjectGetter(
            layoutState, @"elementIdentifiersToLayoutAttributes");
    }
    if (layoutAttributes == nil) {
        layoutAttributes = MFWorkspaceBuilderObjectGetter(
            layoutState, @"displayItemLayoutAttributesMap");
    }
    return @{
        @"requestClass": request == nil ? @"" :
            NSStringFromClass([request class]),
        @"requestToken": MFWorkspaceBuilderObjectToken(request),
        @"contextClass": context == nil ? @"" :
            NSStringFromClass([context class]),
        @"contextToken": MFWorkspaceBuilderObjectToken(context),
        @"contextOrientation": MFWorkspaceBuilderScalarGetter(
            context, @"interfaceOrientation"),
        @"preferredOrientation": MFWorkspaceBuilderScalarGetter(
            context, @"preferredInterfaceOrientation"),
        @"requestedSpace": MFWorkspaceBuilderScalarGetter(
            context, @"requestedSpaceConfiguration"),
        @"requestedEnvironment": MFWorkspaceBuilderScalarGetter(
            context, @"requestedUnlockedEnvironmentMode"),
        @"applicationEntityCount": @(
            MFWorkspaceBuilderCollectionCount(applicationEntities)),
        @"applicationBundles":
            MFWorkspaceBuilderEntityBundles(applicationEntities),
        @"requestedAttributeCount": @(
            MFWorkspaceBuilderCollectionCount(requestedAttributes)),
        @"requestedAttributes":
            MFWorkspaceBuilderCollectionSummary(requestedAttributes),
        @"layoutStateClass": layoutState == nil ? @"" :
            NSStringFromClass([layoutState class]),
        @"layoutStateToken": MFWorkspaceBuilderObjectToken(layoutState),
        @"layoutOrientation": MFWorkspaceBuilderScalarGetter(
            layoutState, @"interfaceOrientation"),
        @"primaryOrientation": MFWorkspaceBuilderScalarGetter(
            layoutState, @"primaryElementInterfaceOrientation"),
        @"layoutSpace": MFWorkspaceBuilderScalarGetter(
            layoutState, @"spaceConfiguration"),
        @"layoutEnvironment": MFWorkspaceBuilderScalarGetter(
            layoutState, @"unlockedEnvironmentMode"),
        @"layoutElementCount": @(
            MFWorkspaceBuilderCollectionCount(layoutElements)),
        @"orientationMapCount": @(
            MFWorkspaceBuilderCollectionCount(orientationMap)),
        @"layoutAttributeCount": @(
            MFWorkspaceBuilderCollectionCount(layoutAttributes)),
        @"orientationMap":
            MFWorkspaceBuilderCollectionSummary(orientationMap),
        @"layoutAttributes":
            MFWorkspaceBuilderCollectionSummary(layoutAttributes),
        @"previousLayoutStateClass": previousLayoutState == nil ? @"" :
            NSStringFromClass([previousLayoutState class]),
        @"previousLayoutStateToken":
            MFWorkspaceBuilderObjectToken(previousLayoutState)
    };
}

@interface MFWorkspaceApplicationContextBuilderObserver ()
@property (nonatomic, assign) BOOL started;
@property (nonatomic, assign) BOOL hookInstalled;
@property (nonatomic, assign) BOOL targetMetadataScheduled;
@property (nonatomic, assign) NSUInteger installAttemptCount;
@property (nonatomic, assign) NSUInteger observedModifyCount;
@property (nonatomic, assign) NSUInteger interestingModifyCount;
@property (nonatomic, assign) NSUInteger frontDisplaySnapshotCount;
@property (nonatomic, assign) NSUInteger targetMethodCount;
@property (nonatomic, assign) NSUInteger targetPropertyCount;
@property (nonatomic, copy) NSDictionary<NSString *, id> *lastModifyEvidence;
@property (nonatomic, copy) NSDictionary<NSString *, id> *lastLayoutEvidence;

- (void)attemptHookInstallation;
- (void)emitTargetedContextMetadata;
- (void)recordModifyRequest:(id)request
                   sequence:(uint64_t)sequence
                      block:(id)block
                     before:(NSDictionary<NSString *, id> *)before;
@end

static void MFWorkspaceBuilderModifyApplicationContext(id request,
                                                        SEL selector,
                                                        id block) {
    MFWorkspaceApplicationContextBuilderObserver *observer =
        MFWorkspaceBuilderObserverInstance;
    Class mainRequestClass = NSClassFromString(
        @"SBMainWorkspaceTransitionRequest");
    BOOL mainWorkspaceRequest = mainRequestClass != Nil &&
        [request isKindOfClass:mainRequestClass];
    uint64_t sequence = mainWorkspaceRequest ? atomic_fetch_add_explicit(
        &MFWorkspaceBuilderHookSequence, 1, memory_order_relaxed) + 1 : 0;
    BOOL capture = observer != nil && mainWorkspaceRequest &&
        sequence <= MFWorkspaceBuilderMaximumHookObservations;
    NSDictionary<NSString *, id> *before = capture ?
        MFWorkspaceBuilderRequestSnapshot(request) : @{};
    MFWorkspaceBuilderOriginalModifyApplicationContext(
        request, selector, block);
    if (capture) {
        [observer recordModifyRequest:request
                             sequence:sequence
                                block:block
                               before:before];
    }
}

@implementation MFWorkspaceApplicationContextBuilderObserver

+ (instancetype)sharedObserver {
    static MFWorkspaceApplicationContextBuilderObserver *observer = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        observer = [self new];
        observer.lastModifyEvidence = @{};
        observer.lastLayoutEvidence = @{};
    });
    return observer;
}

- (void)start {
    if (self.started) {
        return;
    }
    self.started = YES;
    MFWorkspaceBuilderObserverInstance = self;
    [self attemptHookInstallation];
    if (!self.targetMetadataScheduled) {
        self.targetMetadataScheduled = YES;
        dispatch_after(dispatch_time(
            DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)),
            dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
                [self emitTargetedContextMetadata];
            });
    }
}

- (void)attemptHookInstallation {
    if (self.hookInstalled) {
        return;
    }
    self.installAttemptCount += 1;
    Class requestClass = NSClassFromString(@"SBWorkspaceTransitionRequest");
    NSString *selectorName = @"modifyApplicationContext:";
    Method method = MFWorkspaceBuilderExactInstanceMethod(
        requestClass, selectorName);
    NSString *types = MFWorkspaceBuilderMethodTypes(method);
    BOOL exactContract = method != NULL &&
        method_getNumberOfArguments(method) == 3 &&
        [types isEqualToString:@"v24@0:8@?16"];
    if (!exactContract) {
        NSLog(@"[MeiFlow] small-window evidence stage=layout-builder-hook-v175 installed=0 attempt=%lu classAvailable=%d selector=%@ types=%@ expectedTypes=v24@0:8@?16 exactClassMethod=%d argumentsForwardedUnchanged=1 originalCallCount=1 businessMutation=0",
              (unsigned long)self.installAttemptCount,
              requestClass != Nil,
              selectorName,
              types,
              method != NULL);
        if (self.installAttemptCount <
            MFWorkspaceBuilderMaximumInstallAttempts) {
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
        (IMP)MFWorkspaceBuilderModifyApplicationContext,
        (IMP *)&MFWorkspaceBuilderOriginalModifyApplicationContext);
    self.hookInstalled =
        MFWorkspaceBuilderOriginalModifyApplicationContext != NULL;
    NSLog(@"[MeiFlow] small-window evidence stage=layout-builder-hook-v175 installed=%d attempt=%lu classAvailable=1 selector=%@ types=%@ expectedTypes=v24@0:8@?16 exactClassMethod=1 originalAvailable=%d argumentsForwardedUnchanged=1 originalCallCount=1 setterInvoked=0 builderArgumentsMutated=0 businessMutation=0",
          self.hookInstalled,
          (unsigned long)self.installAttemptCount,
          selectorName,
          types,
          MFWorkspaceBuilderOriginalModifyApplicationContext != NULL);
}

- (void)recordModifyRequest:(id)request
                   sequence:(uint64_t)sequence
                      block:(id)block
                     before:(NSDictionary<NSString *, id> *)before {
    self.observedModifyCount += 1;
    NSDictionary<NSString *, id> *after =
        MFWorkspaceBuilderRequestSnapshot(request);
    NSString *bundleIdentifiers = [after[@"applicationBundles"]
        isKindOfClass:NSString.class] ? after[@"applicationBundles"] : @"";
    NSInteger orientation = [after[@"contextOrientation"] integerValue];
    NSInteger layoutOrientation = [after[@"layoutOrientation"] integerValue];
    BOOL interesting = bundleIdentifiers.length > 0 ||
        UIInterfaceOrientationIsLandscape(
            (UIInterfaceOrientation)orientation) ||
        UIInterfaceOrientationIsLandscape(
            (UIInterfaceOrientation)layoutOrientation) ||
        [after[@"applicationEntityCount"] unsignedIntegerValue] > 0;
    if (interesting) {
        self.interestingModifyCount += 1;
    }
    NSLog(@"[MeiFlow] small-window evidence stage=layout-builder-modify-v175 sequence=%llu mainThread=%d mainWorkspaceRequest=1 requestClass=%@ requestToken=%@ blockToken=%@ originalCallCount=1 argumentsForwardedUnchanged=1 beforeContextOrientation=%@ afterContextOrientation=%@ beforeLayoutOrientation=%@ afterLayoutOrientation=%@ beforeEntities=%lu afterEntities=%lu bundles=%@ interesting=%d setterInvoked=0 builderArgumentsMutated=0 workspaceCommitted=0 businessMutation=0",
          sequence,
          NSThread.isMainThread,
          after[@"requestClass"] ?: @"",
          after[@"requestToken"] ?: @"",
          MFWorkspaceBuilderObjectToken(block),
          before[@"contextOrientation"] ?: @"-",
          after[@"contextOrientation"] ?: @"-",
          before[@"layoutOrientation"] ?: @"-",
          after[@"layoutOrientation"] ?: @"-",
          (unsigned long)[before[@"applicationEntityCount"]
              unsignedIntegerValue],
          (unsigned long)[after[@"applicationEntityCount"]
              unsignedIntegerValue],
          bundleIdentifiers,
          interesting);
    if (interesting) {
        NSLog(@"[MeiFlow] small-window evidence stage=layout-builder-requested-v175 sequence=%llu requestToken=%@ preferredOrientation=%@ requestedSpace=%@ requestedEnvironment=%@ requestedAttributeCount=%lu layoutState=%@@%@ layoutOrientation=%@ primaryOrientation=%@ layoutSpace=%@ layoutEnvironment=%@ layoutElements=%lu orientationMap=%lu layoutAttributes=%lu previousLayoutState=%@@%@ setterInvoked=0 workspaceCommitted=0 businessMutation=0",
              sequence,
              after[@"requestToken"] ?: @"",
              after[@"preferredOrientation"] ?: @"-",
              after[@"requestedSpace"] ?: @"-",
              after[@"requestedEnvironment"] ?: @"-",
              (unsigned long)[after[@"requestedAttributeCount"]
                  unsignedIntegerValue],
              after[@"layoutStateClass"] ?: @"",
              after[@"layoutStateToken"] ?: @"",
              after[@"layoutOrientation"] ?: @"-",
              after[@"primaryOrientation"] ?: @"-",
              after[@"layoutSpace"] ?: @"-",
              after[@"layoutEnvironment"] ?: @"-",
              (unsigned long)[after[@"layoutElementCount"]
                  unsignedIntegerValue],
              (unsigned long)[after[@"orientationMapCount"]
                  unsignedIntegerValue],
              (unsigned long)[after[@"layoutAttributeCount"]
                  unsignedIntegerValue],
              after[@"previousLayoutStateClass"] ?: @"",
              after[@"previousLayoutStateToken"] ?: @"");
        NSLog(@"[MeiFlow] small-window evidence stage=layout-builder-mappings-v175 sequence=%llu requestToken=%@ requestedAttributes=%@ orientationMap=%@ layoutAttributes=%@ getterOnly=1 setterInvoked=0 workspaceCommitted=0 businessMutation=0",
              sequence,
              after[@"requestToken"] ?: @"",
              after[@"requestedAttributes"] ?: @"-",
              after[@"orientationMap"] ?: @"-",
              after[@"layoutAttributes"] ?: @"-");
    }
    self.lastModifyEvidence = @{
        @"sequence": @(sequence),
        @"interesting": @(interesting),
        @"before": before ?: @{},
        @"after": after ?: @{},
        @"argumentsForwardedUnchanged": @YES,
        @"originalCallCount": @1,
        @"businessMutation": @NO
    };
}

- (void)emitTargetedContextMetadata {
    Class contextClass = NSClassFromString(
        @"SBWorkspaceApplicationSceneTransitionContext");
    unsigned int methodCount = 0;
    Method *methods = contextClass == Nil ? NULL :
        class_copyMethodList(contextClass, &methodCount);
    NSMutableArray<NSDictionary<NSString *, id> *> *entries =
        [NSMutableArray array];
    for (unsigned int index = 0; index < methodCount; index += 1) {
        SEL selector = method_getName(methods[index]);
        const char *name = selector == NULL ? NULL : sel_getName(selector);
        NSString *selectorName = name == NULL ? @"" :
            [NSString stringWithUTF8String:name];
        BOOL relevant = NO;
        for (NSString *token in @[
                @"requested", @"populate", @"layoutState",
                @"interfaceOrientation", @"preferredOrientation",
                @"activating", @"frontmost", @"spaceConfiguration",
                @"unlockedEnvironment", @"layoutAttributes"
            ]) {
            if ([selectorName rangeOfString:token
                                    options:NSCaseInsensitiveSearch].location !=
                    NSNotFound) {
                relevant = YES;
                break;
            }
        }
        if (!relevant) {
            continue;
        }
        [entries addObject:@{
            @"selector": selectorName,
            @"types": MFWorkspaceBuilderMethodTypes(methods[index]),
            @"arguments": @(method_getNumberOfArguments(methods[index]))
        }];
    }
    free(methods);
    [entries sortUsingComparator:^NSComparisonResult(
        NSDictionary<NSString *, id> *left,
        NSDictionary<NSString *, id> *right) {
        return [left[@"selector"] compare:right[@"selector"]];
    }];
    for (NSDictionary<NSString *, id> *entry in entries) {
        NSLog(@"[MeiFlow] small-window evidence stage=layout-builder-target-method-v175 class=SBWorkspaceApplicationSceneTransitionContext selector=%@ types=%@ arguments=%lu metadataOnly=1 methodInvoked=0 setterInvoked=0 businessMutation=0",
              entry[@"selector"],
              entry[@"types"],
              (unsigned long)[entry[@"arguments"] unsignedIntegerValue]);
    }

    unsigned int propertyCount = 0;
    objc_property_t *properties = contextClass == Nil ? NULL :
        class_copyPropertyList(contextClass, &propertyCount);
    NSUInteger emittedProperties = 0;
    for (unsigned int index = 0; index < propertyCount; index += 1) {
        const char *name = property_getName(properties[index]);
        NSString *propertyName = name == NULL ? @"" :
            [NSString stringWithUTF8String:name];
        if ([propertyName rangeOfString:@"requested"
                                options:NSCaseInsensitiveSearch].location ==
                NSNotFound &&
            [propertyName rangeOfString:@"orientation"
                                options:NSCaseInsensitiveSearch].location ==
                NSNotFound &&
            [propertyName rangeOfString:@"layoutState"
                                options:NSCaseInsensitiveSearch].location ==
                NSNotFound) {
            continue;
        }
        const char *attributes = property_getAttributes(properties[index]);
        emittedProperties += 1;
        NSLog(@"[MeiFlow] small-window evidence stage=layout-builder-target-property-v175 class=SBWorkspaceApplicationSceneTransitionContext name=%@ attributes=%@ metadataOnly=1 getterInvoked=0 setterInvoked=0 businessMutation=0",
              propertyName,
              attributes == NULL ? @"" : MFWorkspaceBuilderBoundedString(
                  [NSString stringWithUTF8String:attributes], 200));
    }
    free(properties);
    self.targetMethodCount = entries.count;
    self.targetPropertyCount = emittedProperties;
    NSLog(@"[MeiFlow] small-window evidence stage=layout-builder-target-metadata-complete-v175 classAvailable=%d methods=%lu properties=%lu metadataOnly=1 methodInvoked=0 setterInvoked=0 businessMutation=0",
          contextClass != Nil,
          (unsigned long)entries.count,
          (unsigned long)emittedProperties);
}

- (void)observeFrontDisplayForBundleIdentifier:(NSString *)bundleIdentifier
                           frontmostApplication:(BOOL)frontmostApplication {
    if (!NSThread.isMainThread || !frontmostApplication ||
        bundleIdentifier.length == 0 ||
        self.frontDisplaySnapshotCount >=
            MFWorkspaceBuilderMaximumFrontDisplaySnapshots) {
        return;
    }
    NSInteger displayOrientation = UIInterfaceOrientationUnknown;
    MFResolveMainDisplayInterfaceOrientation(&displayOrientation, NULL);
    NSDictionary<NSString *, id> *policy =
        MFSmallWindowInstalledOrientationPolicy(
            bundleIdentifier, displayOrientation) ?: @{};
    MFSmallWindowOrientationAspect aspect =
        (MFSmallWindowOrientationAspect)[policy[@"aspectValue"] integerValue];
    if (![policy[@"constrained"] boolValue] ||
        aspect != MFSmallWindowOrientationAspectLandscape) {
        return;
    }
    Class coordinatorClass = NSClassFromString(@"SBSceneManagerCoordinator");
    Method managerMethod = class_getClassMethod(
        coordinatorClass, NSSelectorFromString(@"mainDisplaySceneManager"));
    NSString *managerTypes = MFWorkspaceBuilderMethodTypes(managerMethod);
    if (![managerTypes isEqualToString:@"@16@0:8"]) {
        return;
    }
    id (*classGetter)(id, SEL) = (void *)objc_msgSend;
    id manager = classGetter(
        coordinatorClass, NSSelectorFromString(@"mainDisplaySceneManager"));
    id layoutState = MFWorkspaceBuilderObjectGetter(
        manager, @"currentLayoutState");
    if (layoutState == nil) {
        return;
    }
    self.frontDisplaySnapshotCount += 1;
    id elements = MFWorkspaceBuilderObjectGetter(layoutState, @"elements");
    id orientationMap = MFWorkspaceBuilderObjectGetter(
        layoutState, @"interfaceOrientationByLayoutElement");
    id layoutAttributes = MFWorkspaceBuilderObjectGetter(
        layoutState, @"layoutAttributes");
    if (layoutAttributes == nil) {
        layoutAttributes = MFWorkspaceBuilderObjectGetter(
            layoutState, @"elementIdentifiersToLayoutAttributes");
    }
    if (layoutAttributes == nil) {
        layoutAttributes = MFWorkspaceBuilderObjectGetter(
            layoutState, @"displayItemLayoutAttributesMap");
    }
    NSUInteger snapshot = self.frontDisplaySnapshotCount;
    NSLog(@"[MeiFlow] small-window evidence stage=layout-authority-current-state-v175 snapshot=%lu bundle=%@ manager=%@ layoutState=%@ displayOrientation=%ld layoutOrientation=%@ primaryOrientation=%@ spaceConfiguration=%@ unlockedEnvironmentMode=%@ elements=%lu orientationMap=%lu layoutAttributes=%lu getterOnly=1 setterInvoked=0 businessMutation=0",
          (unsigned long)snapshot,
          bundleIdentifier,
          MFWorkspaceBuilderObjectIdentity(manager),
          MFWorkspaceBuilderObjectIdentity(layoutState),
          (long)displayOrientation,
          MFWorkspaceBuilderScalarGetter(
              layoutState, @"interfaceOrientation"),
          MFWorkspaceBuilderScalarGetter(
              layoutState, @"primaryElementInterfaceOrientation"),
          MFWorkspaceBuilderScalarGetter(
              layoutState, @"spaceConfiguration"),
          MFWorkspaceBuilderScalarGetter(
              layoutState, @"unlockedEnvironmentMode"),
          (unsigned long)MFWorkspaceBuilderCollectionCount(elements),
          (unsigned long)MFWorkspaceBuilderCollectionCount(orientationMap),
          (unsigned long)MFWorkspaceBuilderCollectionCount(layoutAttributes));
    NSLog(@"[MeiFlow] small-window evidence stage=layout-authority-current-mappings-v175 snapshot=%lu bundle=%@ elements=%@ orientationMap=%@ layoutAttributes=%@ getterOnly=1 setterInvoked=0 businessMutation=0",
          (unsigned long)snapshot,
          bundleIdentifier,
          MFWorkspaceBuilderCollectionSummary(elements),
          MFWorkspaceBuilderCollectionSummary(orientationMap),
          MFWorkspaceBuilderCollectionSummary(layoutAttributes));
    self.lastLayoutEvidence = @{
        @"snapshot": @(snapshot),
        @"bundleIdentifier": bundleIdentifier,
        @"layoutStateClass": NSStringFromClass([layoutState class]) ?: @"",
        @"layoutStateToken": MFWorkspaceBuilderObjectToken(layoutState),
        @"elementsCount": @(MFWorkspaceBuilderCollectionCount(elements)),
        @"orientationMapCount": @(
            MFWorkspaceBuilderCollectionCount(orientationMap)),
        @"layoutAttributesCount": @(
            MFWorkspaceBuilderCollectionCount(layoutAttributes)),
        @"getterOnly": @YES,
        @"businessMutation": @NO
    };
}

- (NSDictionary<NSString *, id> *)diagnosticSnapshot {
    return @{
        @"started": @(self.started),
        @"hookInstalled": @(self.hookInstalled),
        @"installAttemptCount": @(self.installAttemptCount),
        @"observedModifyCount": @(self.observedModifyCount),
        @"interestingModifyCount": @(self.interestingModifyCount),
        @"frontDisplaySnapshotCount": @(self.frontDisplaySnapshotCount),
        @"targetMethodCount": @(self.targetMethodCount),
        @"targetPropertyCount": @(self.targetPropertyCount),
        @"lastModifyEvidence": self.lastModifyEvidence ?: @{},
        @"lastLayoutEvidence": self.lastLayoutEvidence ?: @{},
        @"argumentsForwardedUnchanged": @YES,
        @"originalCallCount": @1,
        @"setterInvoked": @NO,
        @"builderArgumentsMutated": @NO,
        @"workspaceCommitted": @NO,
        @"businessMutation": @NO
    };
}

@end
