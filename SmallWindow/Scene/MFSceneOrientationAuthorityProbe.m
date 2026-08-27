#import "MFSceneOrientationAuthorityProbe.h"

#import "Runtime/MFSceneStateBridge.h"
#import "MFSmallWindowEnvironment.h"
#import "MFSmallWindowInstalledOrientationPolicy.h"
#import "MFSmallWindowOrientationGeometry.h"

#import <UIKit/UIKit.h>
#import <math.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import <stdlib.h>
#import <string.h>

static const NSUInteger MFSceneOrientationProbeMaximumSamples = 32;

static const char *MFSceneOrientationProbeUnqualifiedType(const char *types) {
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

static NSString *MFSceneOrientationProbeObjectToken(id object) {
    return object == nil ? @"" : [NSString stringWithFormat:@"%p",
        (__bridge void *)object];
}

static NSString *MFSceneOrientationProbeMethodTypes(Class objectClass,
                                                     NSString *selectorName) {
    if (objectClass == Nil || selectorName.length == 0) {
        return @"";
    }
    Method method = class_getInstanceMethod(
        objectClass, NSSelectorFromString(selectorName));
    const char *types = method == NULL ? NULL : method_getTypeEncoding(method);
    return types == NULL ? @"" : [NSString stringWithUTF8String:types];
}

static id MFSceneOrientationProbeObjectGetter(id object,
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
    const char *returnType = MFSceneOrientationProbeUnqualifiedType(
        returnTypeCopy);
    BOOL returnsObject = returnType != NULL &&
        (returnType[0] == '@' || returnType[0] == '#');
    free(returnTypeCopy);
    if (!returnsObject) {
        return nil;
    }
    @try {
        id (*getter)(id, SEL) = (void *)objc_msgSend;
        return getter(object, selector);
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

static NSDictionary<NSString *, id> *MFSceneOrientationProbeGetterEntry(
    id object,
    NSString *selectorName,
    BOOL includeObjectChild
) {
    if (object == nil || selectorName.length == 0) {
        return @{};
    }
    SEL selector = NSSelectorFromString(selectorName);
    Method method = class_getInstanceMethod([object class], selector);
    if (method == NULL || method_getNumberOfArguments(method) != 2) {
        return @{};
    }
    const char *types = method_getTypeEncoding(method);
    char *returnTypeCopy = method_copyReturnType(method);
    const char *returnType = MFSceneOrientationProbeUnqualifiedType(
        returnTypeCopy);
    NSMutableDictionary<NSString *, id> *entry = [@{
        @"types": types == NULL ? @"" :
            [NSString stringWithUTF8String:types],
        @"invoked": @NO
    } mutableCopy];
    @try {
        if (returnType != NULL &&
            (returnType[0] == '@' || returnType[0] == '#')) {
            id value = MFSceneOrientationProbeObjectGetter(
                object, selectorName);
            NSMutableDictionary<NSString *, id> *objectValue = [@{
                @"class": value == nil ? @"" :
                    NSStringFromClass([value class]),
                @"token": MFSceneOrientationProbeObjectToken(value)
            } mutableCopy];
            if (includeObjectChild && value != nil && value != object) {
                NSMutableDictionary<NSString *, id> *childValues =
                    [NSMutableDictionary dictionary];
                for (NSString *childSelector in @[
                        @"interfaceOrientation", @"contentOrientation",
                        @"primaryElementInterfaceOrientation", @"layoutRole",
                        @"angleFromHostReferenceUprightDirection", @"frame"
                    ]) {
                    NSDictionary *childEntry =
                        MFSceneOrientationProbeGetterEntry(
                            value, childSelector, NO);
                    if (childEntry.count > 0) {
                        childValues[childSelector] = childEntry;
                    }
                }
                objectValue[@"values"] = [childValues copy];
            }
            entry[@"value"] = [objectValue copy];
            entry[@"invoked"] = @YES;
        } else if (returnType != NULL &&
                   strchr("cCsSiIlLqQB", returnType[0]) != NULL) {
            long long (*getter)(id, SEL) = (void *)objc_msgSend;
            entry[@"value"] = @(getter(object, selector));
            entry[@"invoked"] = @YES;
        } else if (returnType != NULL && returnType[0] == 'd') {
            double (*getter)(id, SEL) = (void *)objc_msgSend;
            double value = getter(object, selector);
            entry[@"value"] = isfinite(value) ? @(value) : @0;
            entry[@"invoked"] = @YES;
        } else if (returnType != NULL && returnType[0] == 'f') {
            float (*getter)(id, SEL) = (void *)objc_msgSend;
            float value = getter(object, selector);
            entry[@"value"] = isfinite(value) ? @(value) : @0;
            entry[@"invoked"] = @YES;
        } else if (returnType != NULL &&
                   strncmp(returnType, @encode(CGRect),
                           strlen(@encode(CGRect))) == 0) {
            CGRect (*getter)(id, SEL) = (void *)method_getImplementation(method);
            CGRect value = getter(object, selector);
            entry[@"value"] = NSStringFromCGRect(value);
            entry[@"invoked"] = @YES;
        } else {
            entry[@"reason"] = @"unsupported-return-type";
        }
    } @catch (NSException *exception) {
        entry[@"exceptionName"] = exception.name ?: @"";
        entry[@"exceptionReason"] = exception.reason ?: @"";
    }
    free(returnTypeCopy);
    return [entry copy];
}

static NSDictionary<NSString *, id> *MFSceneOrientationProbeObjectSnapshot(
    id object,
    BOOL includeObjectChildren
) {
    if (object == nil) {
        return @{ @"class": @"", @"token": @"", @"values": @{} };
    }
    NSMutableDictionary<NSString *, id> *values =
        [NSMutableDictionary dictionary];
    for (NSString *selectorName in @[
            @"interfaceOrientation", @"contentOrientation",
            @"primaryElementInterfaceOrientation", @"layoutRole",
            @"angleFromHostReferenceUprightDirection", @"frame", @"bounds",
            @"layoutState", @"previousLayoutState", @"applicationContext",
            @"transitionContext", @"scene", @"sceneEntity", @"entity",
            @"settings", @"clientSettings", @"displayConfiguration",
            @"interfaceOrientationMapResolver", @"spaceConfiguration",
            @"layoutAttributes"
        ]) {
        NSDictionary *entry = MFSceneOrientationProbeGetterEntry(
            object, selectorName, includeObjectChildren);
        if (entry.count > 0) {
            values[selectorName] = entry;
        }
    }
    return @{
        @"class": NSStringFromClass([object class]) ?: @"",
        @"token": MFSceneOrientationProbeObjectToken(object),
        @"values": [values copy]
    };
}

static NSDictionary<NSString *, id> *MFSceneOrientationProbeClassContracts(void) {
    NSArray<NSString *> *classNames = @[
        @"SBWorkspaceApplicationSceneTransitionContext",
        @"SBMainDisplayLayoutState",
        @"SBDeviceApplicationSceneEntity",
        @"UIApplicationSceneTransitionContext",
        @"UIScenePresentationContext",
        @"UIMutableScenePresentationContext",
        @"UIScenePresentationManager"
    ];
    NSArray<NSString *> *selectorNames = @[
        @"layoutState", @"setLayoutState:", @"previousLayoutState",
        @"interfaceOrientation", @"setInterfaceOrientation:",
        @"contentOrientation", @"setContentOrientation:",
        @"primaryElementInterfaceOrientation",
        @"interfaceOrientationByLayoutElement", @"layoutAttributes",
        @"spaceConfiguration", @"resizesHostedContext",
        @"setResizesHostedContext:", @"hostTransformer",
        @"setHostTransformer:", @"layerPresentationOverrides",
        @"modifyLayerPresentationOverrideContextForLayerTarget:block:",
        @"defaultPresentationContext", @"modifyDefaultPresentationContext:"
    ];
    NSMutableDictionary<NSString *, id> *contracts =
        [NSMutableDictionary dictionary];
    for (NSString *className in classNames) {
        Class objectClass = NSClassFromString(className);
        NSMutableDictionary<NSString *, id> *methods =
            [NSMutableDictionary dictionary];
        for (NSString *selectorName in selectorNames) {
            NSString *types = MFSceneOrientationProbeMethodTypes(
                objectClass, selectorName);
            if (types.length > 0) {
                methods[selectorName] = types;
            }
        }
        contracts[className] = @{
            @"available": @(objectClass != Nil),
            @"methods": [methods copy]
        };
    }
    return [contracts copy];
}

static NSString *MFSceneOrientationProbeJSONString(id object) {
    if (object == nil || ![NSJSONSerialization isValidJSONObject:object]) {
        return @"{}";
    }
    NSData *data = [NSJSONSerialization dataWithJSONObject:object
                                                   options:0
                                                     error:nil];
    return data == nil ? @"{}" :
        [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] ?: @"{}";
}

static NSDictionary<NSString *, id> *MFSceneOrientationProbeCompactLifecycle(
    NSDictionary<NSString *, id> *lifecycle
) {
    lifecycle = [lifecycle isKindOfClass:NSDictionary.class] ? lifecycle : @{};
    NSMutableDictionary<NSString *, id> *result =
        [NSMutableDictionary dictionary];
    for (NSString *key in @[
            @"evidenceComplete", @"foreground", @"backgrounded",
            @"contentState", @"sceneFrame", @"workspaceFullReleased"
        ]) {
        id value = lifecycle[key];
        if (value != nil) {
            result[key] = value;
        }
    }
    return [result copy];
}

static NSDictionary<NSString *, id> *MFSceneOrientationProbeCompactClient(
    NSDictionary<NSString *, id> *client
) {
    client = [client isKindOfClass:NSDictionary.class] ? client : @{};
    NSMutableDictionary<NSString *, id> *result =
        [NSMutableDictionary dictionary];
    for (NSString *key in @[
            @"bundleIdentifier", @"sceneIdentifier", @"active",
            @"landscape", @"interfaceOrientation", @"width", @"height",
            @"geometryGeneration", @"receivedAt"
        ]) {
        id value = client[key];
        if (value != nil) {
            result[key] = [value isKindOfClass:NSDate.class] ?
                @([(NSDate *)value timeIntervalSince1970]) : value;
        }
    }
    return [result copy];
}

@interface MFSceneOrientationAuthorityProbe ()
@property (nonatomic, assign) NSUInteger generation;
@property (nonatomic, assign) NSUInteger eligibleRouteCount;
@property (nonatomic, assign) NSUInteger sampleCount;
@property (nonatomic, assign) NSUInteger skippedRouteCount;
@property (nonatomic, copy) NSString *activeBundleIdentifier;
@property (nonatomic, copy) NSDictionary<NSString *, id> *lastRouteEvidence;
@property (nonatomic, copy) NSDictionary<NSString *, id> *lastSampleEvidence;
@property (nonatomic, copy) NSDictionary<NSString *, id> *classContracts;
@end

@implementation MFSceneOrientationAuthorityProbe

+ (instancetype)sharedProbe {
    static MFSceneOrientationAuthorityProbe *probe = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        probe = [self new];
        probe.activeBundleIdentifier = @"";
        probe.lastRouteEvidence = @{};
        probe.lastSampleEvidence = @{};
        probe.classContracts = MFSceneOrientationProbeClassContracts();
    });
    return probe;
}

- (BOOL)eligibleTargetBundleIdentifier:(NSString *)bundleIdentifier
                                  policy:(NSDictionary<NSString *, id> **)policyOut
                       displayOrientation:(NSInteger *)orientationOut {
    NSInteger orientation = UIInterfaceOrientationUnknown;
    MFResolveMainDisplayInterfaceOrientation(&orientation, NULL);
    NSDictionary<NSString *, id> *policy =
        MFSmallWindowInstalledOrientationPolicy(
            bundleIdentifier, orientation) ?: @{};
    MFSmallWindowOrientationAspect targetAspect =
        (MFSmallWindowOrientationAspect)[policy[@"aspectValue"] integerValue];
    UIWindowScene *mainScene = MFMainSpringBoardWindowScene();
    CGSize displaySize = mainScene.coordinateSpace.bounds.size;
    BOOL displayPortrait = UIInterfaceOrientationIsPortrait(
            (UIInterfaceOrientation)orientation) ||
        (orientation == UIInterfaceOrientationUnknown &&
         displaySize.height > displaySize.width);
    BOOL eligible = bundleIdentifier.length > 0 && displayPortrait &&
        [policy[@"constrained"] boolValue] &&
        targetAspect == MFSmallWindowOrientationAspectLandscape;
    if (policyOut != NULL) {
        *policyOut = policy;
    }
    if (orientationOut != NULL) {
        *orientationOut = orientation;
    }
    return eligible;
}

- (void)sampleBundleIdentifier:(NSString *)bundleIdentifier
                     generation:(NSUInteger)generation
                          phase:(NSString *)phase {
    if (generation != self.generation ||
        ![self.activeBundleIdentifier isEqualToString:bundleIdentifier] ||
        self.sampleCount >= MFSceneOrientationProbeMaximumSamples) {
        return;
    }
    id scene = nil;
    id handle = nil;
    id clientProcess = nil;
    NSDictionary<NSString *, id> *identity = nil;
    BOOL unique = MFResolveUniqueApplicationSceneIdentity(
        bundleIdentifier, &scene, &handle, &clientProcess, &identity);
    identity = identity ?: @{};
    NSInteger displayOrientation = UIInterfaceOrientationUnknown;
    NSDictionary<NSString *, id> *orientationDetails = nil;
    MFResolveMainDisplayInterfaceOrientation(
        &displayOrientation, &orientationDetails);
    UIWindowScene *mainScene = MFMainSpringBoardWindowScene();
    id settingsObject = MFSceneOrientationProbeObjectGetter(
        scene, @"settings");
    NSDictionary<NSString *, id> *evidence = @{
        @"phase": phase ?: @"",
        @"generation": @(generation),
        @"bundleIdentifier": bundleIdentifier,
        @"frontmostBundleIdentifier":
            MFFrontmostApplicationBundleIdentifier() ?: @"",
        @"displayOrientation": @(displayOrientation),
        @"displayOrientationDetails": orientationDetails ?: @{},
        @"displayBounds": mainScene == nil ? @"" :
            NSStringFromCGRect(mainScene.coordinateSpace.bounds),
        @"uniqueIdentity": @(unique),
        @"sceneIdentifier": [identity[@"sceneIdentifier"]
            isKindOfClass:NSString.class] ? identity[@"sceneIdentifier"] : @"",
        @"scene": MFSceneOrientationProbeObjectSnapshot(scene, YES),
        @"sceneSettings": MFSceneOrientationProbeObjectSnapshot(
            settingsObject, YES),
        @"handle": MFSceneOrientationProbeObjectSnapshot(handle, YES),
        @"clientProcess": MFSceneOrientationProbeObjectSnapshot(
            clientProcess, NO),
        @"lifecycle": MFSceneOrientationProbeCompactLifecycle(
            MFApplicationSceneLifecycleSnapshot(scene)),
        @"clientBridge": MFSceneOrientationProbeCompactClient(
            [MFSceneStateBridge latestForegroundState]),
        @"observerOnly": @YES,
        @"getterArguments": @0,
        @"setterInvoked": @NO,
        @"sceneMutationInvoked": @NO,
        @"layoutMutationInvoked": @NO,
        @"presentationMutationInvoked": @NO,
        @"businessMutation": @NO
    };
    self.sampleCount += 1;
    self.lastSampleEvidence = evidence;
    NSLog(@"[MeiFlow] small-window evidence stage=workspace-orientation-control-sample-v171 json=%@",
          MFSceneOrientationProbeJSONString(evidence));
}

- (void)scheduleSamplesForBundleIdentifier:(NSString *)bundleIdentifier
                                  generation:(NSUInteger)generation {
    NSArray<NSNumber *> *delays = @[@0.0, @0.05, @0.25, @0.50,
                                    @1.0, @2.0, @4.0];
    for (NSNumber *delayValue in delays) {
        NSTimeInterval delay = delayValue.doubleValue;
        NSString *phase = delay <= 0.0 ? @"returned-next-turn" :
            [NSString stringWithFormat:@"returned+%.2f", delay];
        dispatch_after(dispatch_time(
            DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)),
            dispatch_get_main_queue(), ^{
                [self sampleBundleIdentifier:bundleIdentifier
                                   generation:generation
                                        phase:phase];
            });
    }
}

- (void)observeWorkspaceRoute:(NSString *)route
                        stage:(NSString *)stage
       targetBundleIdentifier:(NSString *)targetBundleIdentifier
                      request:(id)request
                      options:(id)options
                   activation:(id)activation
                       origin:(id)origin
                       result:(id)result {
    if (!NSThread.isMainThread) {
        self.skippedRouteCount += 1;
        return;
    }
    NSDictionary<NSString *, id> *policy = nil;
    NSInteger displayOrientation = UIInterfaceOrientationUnknown;
    if (![self eligibleTargetBundleIdentifier:targetBundleIdentifier
                                        policy:&policy
                             displayOrientation:&displayOrientation]) {
        self.skippedRouteCount += 1;
        return;
    }
    if ([stage isEqualToString:@"will-handle"] ||
        ![self.activeBundleIdentifier
            isEqualToString:targetBundleIdentifier]) {
        self.generation += 1;
        self.activeBundleIdentifier = [targetBundleIdentifier copy];
        self.eligibleRouteCount += 1;
    }
    NSUInteger generation = self.generation;
    NSDictionary<NSString *, id> *evidence = @{
        @"route": route ?: @"",
        @"stage": stage ?: @"",
        @"generation": @(generation),
        @"targetBundleIdentifier": targetBundleIdentifier,
        @"displayOrientation": @(displayOrientation),
        @"targetOrientationPolicy": policy ?: @{},
        @"request": MFSceneOrientationProbeObjectSnapshot(request, YES),
        @"options": MFSceneOrientationProbeObjectSnapshot(options, YES),
        @"activation": MFSceneOrientationProbeObjectSnapshot(
            activation, YES),
        @"origin": MFSceneOrientationProbeObjectSnapshot(origin, YES),
        @"result": MFSceneOrientationProbeObjectSnapshot(result, YES),
        @"observerOnly": @YES,
        @"argumentsMutated": @NO,
        @"setterInvoked": @NO,
        @"opensApplication": @NO,
        @"businessMutation": @NO
    };
    self.lastRouteEvidence = evidence;
    NSLog(@"[MeiFlow] small-window evidence stage=workspace-orientation-control-route-v171 json=%@",
          MFSceneOrientationProbeJSONString(evidence));
    if ([stage isEqualToString:@"will-handle"] &&
        self.eligibleRouteCount == 1) {
        NSLog(@"[MeiFlow] small-window evidence stage=workspace-orientation-class-contracts-v171 json=%@ getterOnly=1 setterInvoked=0 businessMutation=0",
              MFSceneOrientationProbeJSONString(self.classContracts));
    }
    if ([stage isEqualToString:@"returned"]) {
        [self scheduleSamplesForBundleIdentifier:targetBundleIdentifier
                                      generation:generation];
    }
}

- (NSDictionary<NSString *, id> *)diagnosticSnapshot {
    return @{
        @"generation": @(self.generation),
        @"eligibleRouteCount": @(self.eligibleRouteCount),
        @"sampleCount": @(self.sampleCount),
        @"skippedRouteCount": @(self.skippedRouteCount),
        @"activeBundleIdentifier": self.activeBundleIdentifier ?: @"",
        @"lastRouteEvidence": self.lastRouteEvidence ?: @{},
        @"lastSampleEvidence": self.lastSampleEvidence ?: @{},
        @"classContracts": self.classContracts ?: @{},
        @"observerOnly": @YES,
        @"setterInvoked": @NO,
        @"businessMutation": @NO
    };
}

@end
