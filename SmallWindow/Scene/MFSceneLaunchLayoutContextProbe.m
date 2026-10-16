#import "MFSceneLaunchLayoutContextProbe.h"

#import "MFSmallWindowEnvironment.h"
#import "Runtime/MFVerboseLogging.h"

#import <objc/message.h>
#import <objc/runtime.h>
#import <stdlib.h>
#import <string.h>

static const NSUInteger MFSceneLaunchLayoutMaximumMethodsPerSide = 40;
static const NSUInteger MFSceneLaunchLayoutMaximumMetadataFieldsPerClass = 24;
static const NSUInteger MFSceneLaunchLayoutMaximumCollectionItems = 6;
static const NSUInteger MFSceneLaunchLayoutMaximumProviderSnapshots = 8;

static const char *MFSceneLaunchLayoutUnqualifiedType(const char *types) {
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

static NSString *MFSceneLaunchLayoutBoundedString(NSString *value,
                                                   NSUInteger maximumLength) {
    value = [value isKindOfClass:NSString.class] ? value : @"";
    NSArray<NSString *> *parts = [value
        componentsSeparatedByCharactersInSet:
            NSCharacterSet.whitespaceAndNewlineCharacterSet];
    value = [parts componentsJoinedByString:@""];
    if (value.length <= maximumLength) {
        return value;
    }
    return [[value substringToIndex:maximumLength]
        stringByAppendingString:@"~"];
}

static NSString *MFSceneLaunchLayoutObjectToken(id object) {
    return object == nil ? @"" : [NSString stringWithFormat:@"%p",
        (__bridge void *)object];
}

static NSString *MFSceneLaunchLayoutObjectIdentity(id object) {
    return object == nil ? @"nil" : [NSString stringWithFormat:@"%@@%@",
        NSStringFromClass([object class]) ?: @"",
        MFSceneLaunchLayoutObjectToken(object)];
}

static NSString *MFSceneLaunchLayoutMethodTypes(Method method) {
    const char *types = method == NULL ? NULL : method_getTypeEncoding(method);
    return types == NULL ? @"" : MFSceneLaunchLayoutBoundedString(
        [NSString stringWithUTF8String:types], 180);
}

static BOOL MFSceneLaunchLayoutNameRelevant(NSString *name) {
    if (name.length == 0) {
        return NO;
    }
    for (NSString *token in @[
            @"init", @"copy", @"mutable", @"create", @"prepare",
            @"execute", @"request", @"transition", @"application",
            @"context", @"layout", @"orientation", @"element",
            @"attribute", @"entity", @"space", @"display"
        ]) {
        if ([name rangeOfString:token
                        options:NSCaseInsensitiveSearch].location !=
                NSNotFound) {
            return YES;
        }
    }
    return NO;
}

static id MFSceneLaunchLayoutObjectGetter(id object,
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
    const char *returnType = MFSceneLaunchLayoutUnqualifiedType(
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

static NSString *MFSceneLaunchLayoutGetterValue(id object,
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
    const char *returnType = MFSceneLaunchLayoutUnqualifiedType(
        returnTypeCopy);
    NSString *value = @"-";
    @try {
        if (returnType != NULL &&
            (returnType[0] == '@' || returnType[0] == '#')) {
            value = MFSceneLaunchLayoutObjectIdentity(
                MFSceneLaunchLayoutObjectGetter(object, selectorName));
        } else if (returnType != NULL &&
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
    return MFSceneLaunchLayoutBoundedString(value, 180);
}

static NSUInteger MFSceneLaunchLayoutCollectionCount(id collection) {
    return [collection respondsToSelector:@selector(count)] ?
        [collection count] : 0;
}

static NSString *MFSceneLaunchLayoutSafeValue(id value) {
    if ([value isKindOfClass:NSString.class]) {
        return MFSceneLaunchLayoutBoundedString(value, 100);
    }
    if ([value isKindOfClass:NSNumber.class]) {
        return MFSceneLaunchLayoutBoundedString(
            [(NSNumber *)value stringValue], 100);
    }
    return MFSceneLaunchLayoutObjectIdentity(value);
}

static NSString *MFSceneLaunchLayoutItemSummary(id item) {
    if (item == nil) {
        return @"nil";
    }
    NSMutableArray<NSString *> *parts = [NSMutableArray arrayWithObject:
        MFSceneLaunchLayoutObjectIdentity(item)];
    for (NSString *selectorName in @[
            @"uniqueIdentifier", @"sceneIdentifier", @"layoutRole",
            @"contentOrientation", @"sizingPolicy"
        ]) {
        NSString *value = MFSceneLaunchLayoutGetterValue(
            item, selectorName);
        if (![value isEqualToString:@"-"]) {
            [parts addObject:[NSString stringWithFormat:@"%@=%@",
                selectorName, value]];
        }
    }
    return MFSceneLaunchLayoutBoundedString(
        [parts componentsJoinedByString:@","], 320);
}

static NSString *MFSceneLaunchLayoutCollectionSummary(id collection) {
    if (collection == nil) {
        return @"-";
    }
    NSMutableArray<NSString *> *items = [NSMutableArray array];
    if ([collection isKindOfClass:NSDictionary.class]) {
        NSArray *keys = [(NSDictionary *)collection allKeys];
        keys = [keys sortedArrayUsingComparator:^NSComparisonResult(id left,
                                                                     id right) {
            return [MFSceneLaunchLayoutSafeValue(left)
                compare:MFSceneLaunchLayoutSafeValue(right)];
        }];
        for (id key in keys) {
            if (items.count >= MFSceneLaunchLayoutMaximumCollectionItems) {
                break;
            }
            id item = [(NSDictionary *)collection objectForKey:key];
            NSString *itemValue = [item isKindOfClass:NSString.class] ||
                [item isKindOfClass:NSNumber.class] ?
                    MFSceneLaunchLayoutSafeValue(item) :
                    MFSceneLaunchLayoutItemSummary(item);
            [items addObject:[NSString stringWithFormat:@"%@=>%@",
                MFSceneLaunchLayoutSafeValue(key), itemValue]];
        }
    } else if ([collection conformsToProtocol:@protocol(NSFastEnumeration)]) {
        for (id item in collection) {
            if (items.count >= MFSceneLaunchLayoutMaximumCollectionItems) {
                break;
            }
            [items addObject:MFSceneLaunchLayoutItemSummary(item)];
        }
    }
    return items.count == 0 ? @"-" : MFSceneLaunchLayoutBoundedString(
        [items componentsJoinedByString:@"|"], 640);
}

@interface MFSceneLaunchLayoutContextProbe ()
@property (nonatomic, assign) BOOL started;
@property (nonatomic, assign) BOOL metadataInventoryScheduled;
@property (nonatomic, assign) NSUInteger generation;
@property (nonatomic, assign) NSUInteger eligibleTransitionCount;
@property (nonatomic, assign) NSUInteger providerSnapshotCount;
@property (nonatomic, assign) NSUInteger metadataMethodCount;
@property (nonatomic, assign) NSUInteger metadataIvarCount;
@property (nonatomic, assign) NSUInteger metadataPropertyCount;
@property (nonatomic, copy) NSDictionary<NSString *, id> *lastTransition;
@property (nonatomic, copy) NSDictionary<NSString *, id> *lastProviderSnapshot;

- (void)handleMainTransitionPrepare:(NSNotification *)notification;
- (void)emitBuilderMetadataInventoryForGeneration:(NSUInteger)generation;
- (void)emitProviderSnapshotWithWorkspaceRequest:(id)workspaceRequest
                               applicationContext:(id)applicationContext
                                      sceneEntity:(id)sceneEntity
                                 bundleIdentifier:(NSString *)bundleIdentifier
                                            stage:(NSString *)stage;
@end

@implementation MFSceneLaunchLayoutContextProbe

+ (instancetype)sharedProbe {
    static MFSceneLaunchLayoutContextProbe *probe = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        probe = [self new];
        probe.lastTransition = @{};
        probe.lastProviderSnapshot = @{};
    });
    return probe;
}

- (void)start {
    if (self.started) {
        return;
    }
    self.started = YES;
    [NSNotificationCenter.defaultCenter
        addObserver:self
           selector:@selector(handleMainTransitionPrepare:)
               name:MFSystemMainTransitionPrepareDidObserveNotification
             object:nil];
}

- (void)handleMainTransitionPrepare:(NSNotification *)notification {
    if (!MFVerboseLoggingEnabled()) {
        return;
    }
    NSDictionary<NSString *, id> *info = notification.userInfo ?: @{};
    NSString *targetOrientation = [info[@"targetInterfaceOrientation"]
        isKindOfClass:NSString.class] ?
            info[@"targetInterfaceOrientation"] : @"";
    NSString *transitionIdentifier = [info[@"transitionIdentifier"]
        isKindOfClass:NSString.class] ? info[@"transitionIdentifier"] : @"";
    BOOL eligible = NSThread.isMainThread &&
        [info[@"observerInstalled"] boolValue] &&
        [info[@"exactEventClass"] boolValue] &&
        ![info[@"duplicateFields"] boolValue] &&
        [info[@"sourceMainThread"] boolValue] &&
        [info[@"type"] isEqualToString:@"MainTransition"] &&
        [info[@"phase"] isEqualToString:@"Prepare"] &&
        [info[@"fromEnvironmentMode"] isEqualToString:@"home-screen"] &&
        [info[@"targetEnvironmentMode"] isEqualToString:@"application"] &&
        [targetOrientation rangeOfString:@"Landscape"].location != NSNotFound &&
        transitionIdentifier.length > 0;
    if (!eligible) {
        return;
    }
    self.generation += 1;
    self.eligibleTransitionCount += 1;
    NSUInteger generation = self.generation;
    self.lastTransition = @{
        @"generation": @(generation),
        @"transitionIdentifier": transitionIdentifier,
        @"fromInterfaceOrientation":
            info[@"fromInterfaceOrientation"] ?: @"",
        @"targetInterfaceOrientation": targetOrientation,
        @"metadataOnly": @YES,
        @"methodInvoked": @NO,
        @"businessMutation": @NO
    };
    MFVerboseLog(@"[MeiFlow] small-window evidence stage=layout-builder-admitted-v174 generation=%lu transitionID=%@ from=%@ to=%@ metadataOnly=1 zeroArgumentGetterOnly=1 setterInvoked=0 builderInvoked=0 workspaceCommitted=0 businessMutation=0",
          (unsigned long)generation,
          transitionIdentifier,
          info[@"fromInterfaceOrientation"] ?: @"",
          targetOrientation);
    if (self.metadataInventoryScheduled) {
        MFVerboseLog(@"[MeiFlow] small-window evidence stage=layout-builder-inventory-reused-v174 generation=%lu previousInventory=1 metadataOnly=1 methodInvoked=0 businessMutation=0",
              (unsigned long)generation);
        return;
    }
    self.metadataInventoryScheduled = YES;
    MFVerboseLog(@"[MeiFlow] small-window evidence stage=layout-builder-inventory-plan-v174 generation=%lu delay=1.50 classCount=12 metadataOnly=1 methodInvoked=0 businessMutation=0",
          (unsigned long)generation);
    dispatch_after(dispatch_time(
        DISPATCH_TIME_NOW, (int64_t)(1.50 * NSEC_PER_SEC)),
        dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
            [self emitBuilderMetadataInventoryForGeneration:generation];
        });
}

- (void)emitBuilderMetadataInventoryForGeneration:(NSUInteger)generation {
    NSArray<NSString *> *classNames = @[
        @"SBMainWorkspace",
        @"SBWorkspaceTransitionRequest",
        @"SBMainWorkspaceTransitionRequest",
        @"SBWorkspaceApplicationSceneTransitionContext",
        @"SBMainDisplayLayoutState",
        @"SBLayoutElement",
        @"SBDisplayItemLayoutAttributes",
        @"SBDeviceApplicationSceneEntity",
        @"SBAppLayout",
        @"SBTransitionSwitcherModifierEvent",
        @"SBMainDisplaySceneManager",
        @"SBSceneLayoutWorkspaceTransaction"
    ];
    __block NSUInteger emittedMethods = 0;
    __block NSUInteger emittedIvars = 0;
    __block NSUInteger emittedProperties = 0;
    for (NSString *className in classNames) {
        Class objectClass = NSClassFromString(className);
        NSUInteger classMethodEmitted = 0;
        NSUInteger classMethodRelevant = 0;
        NSUInteger classMethodTotal = 0;
        for (NSNumber *classSideValue in @[@NO, @YES]) {
            BOOL classSide = classSideValue.boolValue;
            NSUInteger sideMethodEmitted = 0;
            Class inventoryClass = classSide ? object_getClass(objectClass) :
                objectClass;
            unsigned int count = 0;
            Method *methods = inventoryClass == Nil ? NULL :
                class_copyMethodList(inventoryClass, &count);
            classMethodTotal += count;
            NSMutableArray<NSDictionary<NSString *, id> *> *entries =
                [NSMutableArray array];
            for (unsigned int index = 0; index < count; index += 1) {
                SEL selector = method_getName(methods[index]);
                const char *name = selector == NULL ? NULL :
                    sel_getName(selector);
                NSString *selectorName = name == NULL ? @"" :
                    [NSString stringWithUTF8String:name];
                if (!MFSceneLaunchLayoutNameRelevant(selectorName)) {
                    continue;
                }
                classMethodRelevant += 1;
                [entries addObject:@{
                    @"selector": selectorName,
                    @"types": MFSceneLaunchLayoutMethodTypes(methods[index]),
                    @"arguments": @(method_getNumberOfArguments(
                        methods[index]))
                }];
            }
            free(methods);
            [entries sortUsingComparator:^NSComparisonResult(
                NSDictionary<NSString *, id> *left,
                NSDictionary<NSString *, id> *right) {
                return [left[@"selector"] compare:right[@"selector"]];
            }];
            for (NSDictionary<NSString *, id> *entry in entries) {
                if (sideMethodEmitted >=
                    MFSceneLaunchLayoutMaximumMethodsPerSide) {
                    break;
                }
                sideMethodEmitted += 1;
                classMethodEmitted += 1;
                emittedMethods += 1;
                MFVerboseLog(@"[MeiFlow] small-window evidence stage=layout-builder-method-v174 generation=%lu class=%@ side=%@ selector=%@ types=%@ arguments=%lu metadataOnly=1 methodInvoked=0 setterInvoked=0 builderInvoked=0 businessMutation=0",
                      (unsigned long)generation,
                      className,
                      classSide ? @"class" : @"instance",
                      entry[@"selector"],
                      entry[@"types"],
                      (unsigned long)[entry[@"arguments"]
                          unsignedIntegerValue]);
            }
        }

        unsigned int ivarCount = 0;
        Ivar *ivars = objectClass == Nil ? NULL :
            class_copyIvarList(objectClass, &ivarCount);
        NSUInteger relevantIvars = 0;
        NSUInteger emittedClassIvars = 0;
        for (unsigned int index = 0; index < ivarCount; index += 1) {
            const char *name = ivar_getName(ivars[index]);
            NSString *ivarName = name == NULL ? @"" :
                [NSString stringWithUTF8String:name];
            if (!MFSceneLaunchLayoutNameRelevant(ivarName)) {
                continue;
            }
            relevantIvars += 1;
            if (emittedClassIvars >=
                MFSceneLaunchLayoutMaximumMetadataFieldsPerClass) {
                continue;
            }
            const char *types = ivar_getTypeEncoding(ivars[index]);
            emittedClassIvars += 1;
            emittedIvars += 1;
            MFVerboseLog(@"[MeiFlow] small-window evidence stage=layout-builder-ivar-v174 generation=%lu class=%@ name=%@ types=%@ offset=%td metadataOnly=1 valueRead=0 businessMutation=0",
                  (unsigned long)generation,
                  className,
                  ivarName,
                  types == NULL ? @"" : MFSceneLaunchLayoutBoundedString(
                      [NSString stringWithUTF8String:types], 180),
                  ivar_getOffset(ivars[index]));
        }
        free(ivars);

        unsigned int propertyCount = 0;
        objc_property_t *properties = objectClass == Nil ? NULL :
            class_copyPropertyList(objectClass, &propertyCount);
        NSUInteger relevantProperties = 0;
        NSUInteger emittedClassProperties = 0;
        for (unsigned int index = 0; index < propertyCount; index += 1) {
            const char *name = property_getName(properties[index]);
            NSString *propertyName = name == NULL ? @"" :
                [NSString stringWithUTF8String:name];
            if (!MFSceneLaunchLayoutNameRelevant(propertyName)) {
                continue;
            }
            relevantProperties += 1;
            if (emittedClassProperties >=
                MFSceneLaunchLayoutMaximumMetadataFieldsPerClass) {
                continue;
            }
            const char *attributes = property_getAttributes(properties[index]);
            emittedClassProperties += 1;
            emittedProperties += 1;
            MFVerboseLog(@"[MeiFlow] small-window evidence stage=layout-builder-property-v174 generation=%lu class=%@ name=%@ attributes=%@ metadataOnly=1 getterInvoked=0 setterInvoked=0 businessMutation=0",
                  (unsigned long)generation,
                  className,
                  propertyName,
                  attributes == NULL ? @"" :
                      MFSceneLaunchLayoutBoundedString(
                          [NSString stringWithUTF8String:attributes], 200));
        }
        free(properties);
        MFVerboseLog(@"[MeiFlow] small-window evidence stage=layout-builder-class-v174 generation=%lu class=%@ available=%d methodTotal=%lu methodRelevant=%lu methodEmitted=%lu methodCap=%lu ivarTotal=%u ivarRelevant=%lu ivarEmitted=%lu propertyTotal=%u propertyRelevant=%lu propertyEmitted=%lu metadataOnly=1 methodInvoked=0 businessMutation=0",
              (unsigned long)generation,
              className,
              objectClass != Nil,
              (unsigned long)classMethodTotal,
              (unsigned long)classMethodRelevant,
              (unsigned long)classMethodEmitted,
              (unsigned long)(
                  MFSceneLaunchLayoutMaximumMethodsPerSide * 2),
              ivarCount,
              (unsigned long)relevantIvars,
              (unsigned long)emittedClassIvars,
              propertyCount,
              (unsigned long)relevantProperties,
              (unsigned long)emittedClassProperties);
    }
    MFVerboseLog(@"[MeiFlow] small-window evidence stage=layout-builder-inventory-complete-v174 generation=%lu classCount=%lu methods=%lu ivars=%lu properties=%lu metadataOnly=1 methodInvoked=0 setterInvoked=0 builderInvoked=0 workspaceCommitted=0 businessMutation=0",
          (unsigned long)generation,
          (unsigned long)classNames.count,
          (unsigned long)emittedMethods,
          (unsigned long)emittedIvars,
          (unsigned long)emittedProperties);
    dispatch_async(dispatch_get_main_queue(), ^{
        self.metadataMethodCount = emittedMethods;
        self.metadataIvarCount = emittedIvars;
        self.metadataPropertyCount = emittedProperties;
    });
}

- (void)observeProviderWorkspaceRequest:(id)workspaceRequest
                      applicationContext:(id)applicationContext
                             sceneEntity:(id)sceneEntity
                        bundleIdentifier:(NSString *)bundleIdentifier
                                   stage:(NSString *)stage {
    // Development evidence, only with verbose diagnostics (431).
    if (!MFVerboseLoggingEnabled() ||
        !NSThread.isMainThread || applicationContext == nil ||
        bundleIdentifier.length == 0 || stage.length == 0 ||
        self.providerSnapshotCount >=
            MFSceneLaunchLayoutMaximumProviderSnapshots) {
        return;
    }
    self.providerSnapshotCount += 1;
    [self emitProviderSnapshotWithWorkspaceRequest:workspaceRequest
                                applicationContext:applicationContext
                                       sceneEntity:sceneEntity
                                  bundleIdentifier:bundleIdentifier
                                             stage:stage];
}

- (void)emitProviderSnapshotWithWorkspaceRequest:(id)workspaceRequest
                               applicationContext:(id)applicationContext
                                      sceneEntity:(id)sceneEntity
                                 bundleIdentifier:(NSString *)bundleIdentifier
                                            stage:(NSString *)stage {
    id layoutState = MFSceneLaunchLayoutObjectGetter(
        applicationContext, @"layoutState");
    id previousLayoutState = MFSceneLaunchLayoutObjectGetter(
        applicationContext, @"previousLayoutState");
    id elements = MFSceneLaunchLayoutObjectGetter(layoutState, @"elements");
    id orientationMap = MFSceneLaunchLayoutObjectGetter(
        layoutState, @"interfaceOrientationByLayoutElement");
    id layoutAttributes = MFSceneLaunchLayoutObjectGetter(
        layoutState, @"layoutAttributes");
    id entityLayoutAttributes = MFSceneLaunchLayoutObjectGetter(
        sceneEntity, @"layoutAttributes");
    NSUInteger snapshot = self.providerSnapshotCount;
    MFVerboseLog(@"[MeiFlow] small-window evidence stage=layout-provider-context-v174 snapshot=%lu source=direct-provider point=%@ bundle=%@ request=%@ context=%@ contextOrientation=%@ background=%@ waitForScenes=%@ display=%@ layoutState=%@ previousLayoutState=%@ zeroArgumentGetterOnly=1 setterInvoked=0 builderInvoked=0 workspaceCommitted=0 businessMutation=0",
          (unsigned long)snapshot,
          stage,
          bundleIdentifier,
          MFSceneLaunchLayoutObjectIdentity(workspaceRequest),
          MFSceneLaunchLayoutObjectIdentity(applicationContext),
          MFSceneLaunchLayoutGetterValue(
              applicationContext, @"interfaceOrientation"),
          MFSceneLaunchLayoutGetterValue(applicationContext, @"background"),
          MFSceneLaunchLayoutGetterValue(
              applicationContext, @"waitForScenes"),
          MFSceneLaunchLayoutGetterValue(applicationContext, @"display"),
          MFSceneLaunchLayoutObjectIdentity(layoutState),
          MFSceneLaunchLayoutObjectIdentity(previousLayoutState));
    MFVerboseLog(@"[MeiFlow] small-window evidence stage=layout-provider-state-v174 snapshot=%lu source=direct-provider point=%@ bundle=%@ layoutOrientation=%@ primaryOrientation=%@ spaceConfiguration=%@ unlockedEnvironmentMode=%@ elementsClass=%@ elementsCount=%lu orientationMapClass=%@ orientationMapCount=%lu layoutAttributesClass=%@ layoutAttributesCount=%lu zeroArgumentGetterOnly=1 setterInvoked=0 businessMutation=0",
          (unsigned long)snapshot,
          stage,
          bundleIdentifier,
          MFSceneLaunchLayoutGetterValue(
              layoutState, @"interfaceOrientation"),
          MFSceneLaunchLayoutGetterValue(
              layoutState, @"primaryElementInterfaceOrientation"),
          MFSceneLaunchLayoutGetterValue(
              layoutState, @"spaceConfiguration"),
          MFSceneLaunchLayoutGetterValue(
              layoutState, @"unlockedEnvironmentMode"),
          elements == nil ? @"-" : NSStringFromClass([elements class]),
          (unsigned long)MFSceneLaunchLayoutCollectionCount(elements),
          orientationMap == nil ? @"-" :
              NSStringFromClass([orientationMap class]),
          (unsigned long)MFSceneLaunchLayoutCollectionCount(orientationMap),
          layoutAttributes == nil ? @"-" :
              NSStringFromClass([layoutAttributes class]),
          (unsigned long)MFSceneLaunchLayoutCollectionCount(layoutAttributes));
    MFVerboseLog(@"[MeiFlow] small-window evidence stage=layout-provider-elements-v174 snapshot=%lu source=direct-provider point=%@ bundle=%@ items=%@ zeroArgumentGetterOnly=1 setterInvoked=0 businessMutation=0",
          (unsigned long)snapshot,
          stage,
          bundleIdentifier,
          MFSceneLaunchLayoutCollectionSummary(elements));
    MFVerboseLog(@"[MeiFlow] small-window evidence stage=layout-provider-orientation-map-v174 snapshot=%lu source=direct-provider point=%@ bundle=%@ items=%@ zeroArgumentGetterOnly=1 setterInvoked=0 businessMutation=0",
          (unsigned long)snapshot,
          stage,
          bundleIdentifier,
          MFSceneLaunchLayoutCollectionSummary(orientationMap));
    MFVerboseLog(@"[MeiFlow] small-window evidence stage=layout-provider-attributes-v174 snapshot=%lu source=direct-provider point=%@ bundle=%@ items=%@ zeroArgumentGetterOnly=1 setterInvoked=0 businessMutation=0",
          (unsigned long)snapshot,
          stage,
          bundleIdentifier,
          MFSceneLaunchLayoutCollectionSummary(layoutAttributes));
    MFVerboseLog(@"[MeiFlow] small-window evidence stage=layout-provider-entity-v174 snapshot=%lu source=direct-provider point=%@ bundle=%@ entity=%@ layoutRole=%@ contentOrientation=%@ layoutAttributes=%@ layoutAttributesCount=%lu zeroArgumentGetterOnly=1 setterInvoked=0 businessMutation=0",
          (unsigned long)snapshot,
          stage,
          bundleIdentifier,
          MFSceneLaunchLayoutObjectIdentity(sceneEntity),
          MFSceneLaunchLayoutGetterValue(sceneEntity, @"layoutRole"),
          MFSceneLaunchLayoutGetterValue(
              sceneEntity, @"contentOrientation"),
          MFSceneLaunchLayoutObjectIdentity(entityLayoutAttributes),
          (unsigned long)MFSceneLaunchLayoutCollectionCount(
              entityLayoutAttributes));
    self.lastProviderSnapshot = @{
        @"snapshot": @(snapshot),
        @"stage": stage,
        @"bundleIdentifier": bundleIdentifier,
        @"requestClass": workspaceRequest == nil ? @"" :
            NSStringFromClass([workspaceRequest class]),
        @"contextClass": NSStringFromClass([applicationContext class]) ?: @"",
        @"layoutStateClass": layoutState == nil ? @"" :
            NSStringFromClass([layoutState class]),
        @"elementsCount": @(MFSceneLaunchLayoutCollectionCount(elements)),
        @"orientationMapCount": @(
            MFSceneLaunchLayoutCollectionCount(orientationMap)),
        @"layoutAttributesCount": @(
            MFSceneLaunchLayoutCollectionCount(layoutAttributes)),
        @"zeroArgumentGetterOnly": @YES,
        @"businessMutation": @NO
    };
}

- (NSDictionary<NSString *, id> *)diagnosticSnapshot {
    return @{
        @"started": @(self.started),
        @"metadataInventoryScheduled": @(self.metadataInventoryScheduled),
        @"generation": @(self.generation),
        @"eligibleTransitionCount": @(self.eligibleTransitionCount),
        @"providerSnapshotCount": @(self.providerSnapshotCount),
        @"metadataMethodCount": @(self.metadataMethodCount),
        @"metadataIvarCount": @(self.metadataIvarCount),
        @"metadataPropertyCount": @(self.metadataPropertyCount),
        @"lastTransition": self.lastTransition ?: @{},
        @"lastProviderSnapshot": self.lastProviderSnapshot ?: @{},
        @"metadataOnly": @YES,
        @"setterInvoked": @NO,
        @"builderInvoked": @NO,
        @"workspaceCommitted": @NO,
        @"businessMutation": @NO
    };
}

@end
