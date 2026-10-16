#import "MFSceneOrientationAuthorityProbe.h"

#import "Runtime/MFSceneStateBridge.h"
#import "Runtime/MFVerboseLogging.h"
#import "MFSceneOrientationEvidencePolicy.h"
#import "MFSceneOrientationSystemObserver.h"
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
static const NSUInteger MFSceneOrientationProbeMaximumRejectedLogs = 8;
static const NSTimeInterval MFSceneOrientationProbeRendezvousWindow = 2.0;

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
            @"layoutAttributes", @"uiPresentationManager",
            @"defaultPresentationContext", @"resizesHostedContext",
            @"stopsHitTestTransformAccumulation", @"presentedLayerTypes",
            @"hostTransformer", @"layerPresentationOverrides"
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

static NSString *MFSceneOrientationProbeBoundedDescription(id value,
                                                            NSUInteger limit) {
    if (value == nil) {
        return @"-";
    }
    NSString *description = [value isKindOfClass:NSString.class] ?
        value : [value description];
    NSArray<NSString *> *parts = [description
        componentsSeparatedByCharactersInSet:
            NSCharacterSet.whitespaceAndNewlineCharacterSet];
    description = [parts componentsJoinedByString:@""];
    if (description.length <= limit) {
        return description;
    }
    return [[description substringToIndex:limit]
        stringByAppendingString:@"~"];
}

static NSString *MFSceneOrientationProbeCompactGetterDescription(
    id object,
    NSString *selectorName,
    BOOL includeCollectionCount
) {
    NSDictionary<NSString *, id> *entry =
        MFSceneOrientationProbeGetterEntry(object, selectorName, NO);
    if (entry.count == 0) {
        return @"-";
    }
    NSString *exceptionName = [entry[@"exceptionName"]
        isKindOfClass:NSString.class] ? entry[@"exceptionName"] : @"";
    if (exceptionName.length > 0) {
        return [NSString stringWithFormat:@"exception:%@", exceptionName];
    }
    id value = entry[@"value"];
    if ([value isKindOfClass:NSDictionary.class]) {
        NSDictionary<NSString *, id> *objectValue = value;
        NSString *className = [objectValue[@"class"]
            isKindOfClass:NSString.class] ? objectValue[@"class"] : @"";
        NSString *token = [objectValue[@"token"]
            isKindOfClass:NSString.class] ? objectValue[@"token"] : @"";
        NSString *identity = className.length > 0 ?
            [NSString stringWithFormat:@"%@@%@", className,
                token.length > 0 ? token : @"nil"] : @"nil";
        if (!includeCollectionCount || className.length == 0) {
            return identity;
        }
        id collectionValue =
            MFSceneOrientationProbeObjectGetter(object, selectorName);
        if ([collectionValue isKindOfClass:NSArray.class] ||
            [collectionValue isKindOfClass:NSSet.class] ||
            [collectionValue isKindOfClass:NSDictionary.class]) {
            return [NSString stringWithFormat:@"%@#count=%lu", identity,
                (unsigned long)[collectionValue count]];
        }
        return identity;
    }
    return MFSceneOrientationProbeBoundedDescription(value, 160);
}

static NSString *MFSceneOrientationProbeContractType(
    NSDictionary<NSString *, id> *methods,
    NSString *selectorName
) {
    NSString *types = [methods[selectorName] isKindOfClass:NSString.class] ?
        methods[selectorName] : @"";
    return types.length > 0 ?
        MFSceneOrientationProbeBoundedDescription(types, 120) : @"-";
}

static NSString *MFSceneOrientationProbeDictionaryValue(
    NSDictionary<NSString *, id> *dictionary,
    NSString *key
) {
    id value = [dictionary isKindOfClass:NSDictionary.class] ?
        dictionary[key] : nil;
    if ([value isKindOfClass:NSDate.class]) {
        return [NSString stringWithFormat:@"%.3f",
            [(NSDate *)value timeIntervalSince1970]];
    }
    return MFSceneOrientationProbeBoundedDescription(value, 120);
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
@property (nonatomic, assign) BOOL started;
@property (nonatomic, assign) NSUInteger generation;
@property (nonatomic, assign) NSUInteger eligibleRouteCount;
@property (nonatomic, assign) NSUInteger frontDisplayRendezvousCount;
@property (nonatomic, assign) NSUInteger sampleCount;
@property (nonatomic, assign) NSUInteger generationSampleCount;
@property (nonatomic, assign) NSUInteger scheduledSampleCount;
@property (nonatomic, assign) NSUInteger cancelledSampleCount;
@property (nonatomic, assign) NSUInteger generationScheduledSampleCount;
@property (nonatomic, assign) NSUInteger generationCancelledSampleCount;
@property (nonatomic, assign) NSUInteger samplePlanCount;
@property (nonatomic, assign) NSUInteger skippedRouteCount;
@property (nonatomic, assign) NSUInteger rejectedRendezvousCount;
@property (nonatomic, copy) NSString *activeBundleIdentifier;
@property (nonatomic, copy) NSString *pendingTransitionIdentifier;
@property (nonatomic, strong, nullable) NSDate *pendingPrepareAt;
@property (nonatomic, assign) NSInteger pendingPrepareDisplayOrientation;
@property (nonatomic, assign) BOOL pendingPrepareDisplayPortrait;
@property (nonatomic, copy) NSDictionary<NSString *, id> *pendingPrepareEvidence;
@property (nonatomic, copy) NSString *pendingFrontBundleIdentifier;
@property (nonatomic, strong, nullable) NSDate *pendingFrontAt;
@property (nonatomic, assign) BOOL pendingFrontmostApplication;
@property (nonatomic, copy) NSDictionary<NSString *, id> *pendingFrontEvidence;
@property (nonatomic, copy) NSString *lastAcceptedRendezvousKey;
@property (nonatomic, copy) NSDictionary<NSString *, id> *lastRouteEvidence;
@property (nonatomic, copy) NSDictionary<NSString *, id> *lastSampleEvidence;
@property (nonatomic, copy) NSDictionary<NSString *, id> *classContracts;

- (void)handleMainTransitionPrepare:(NSNotification *)notification;
- (void)attemptFrontDisplayRendezvous;
- (void)emitCompactClassContractsForSource:(NSString *)source
                                generation:(NSUInteger)generation;
- (NSString *)sampleBundleIdentifier:(NSString *)bundleIdentifier
                           generation:(NSUInteger)generation
                               source:(NSString *)source
                               planID:(NSUInteger)planID
                          sampleIndex:(NSUInteger)sampleIndex
                          sampleTotal:(NSUInteger)sampleTotal
                                phase:(NSString *)phase;
- (void)scheduleSamplesForBundleIdentifier:(NSString *)bundleIdentifier
                                 generation:(NSUInteger)generation
                                     source:(NSString *)source;
@end

@implementation MFSceneOrientationAuthorityProbe

+ (instancetype)sharedProbe {
    static MFSceneOrientationAuthorityProbe *probe = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        probe = [self new];
        probe.activeBundleIdentifier = @"";
        probe.pendingTransitionIdentifier = @"";
        probe.pendingPrepareEvidence = @{};
        probe.pendingFrontBundleIdentifier = @"";
        probe.pendingFrontEvidence = @{};
        probe.lastAcceptedRendezvousKey = @"";
        probe.lastRouteEvidence = @{};
        probe.lastSampleEvidence = @{};
        probe.classContracts = MFSceneOrientationProbeClassContracts();
    });
    return probe;
}

- (void)start {
    if (self.started) {
        return;
    }
    self.started = YES;
    MFSceneOrientationSystemObserverStart();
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
    NSString *transitionIdentifier = [info[@"transitionIdentifier"]
        isKindOfClass:NSString.class] ? info[@"transitionIdentifier"] : @"";
    BOOL exactPrepare = NSThread.isMainThread &&
        [info[@"observerInstalled"] boolValue] &&
        [info[@"exactEventClass"] boolValue] &&
        ![info[@"duplicateFields"] boolValue] &&
        [info[@"sourceMainThread"] boolValue] &&
        [info[@"type"] isEqualToString:@"MainTransition"] &&
        [info[@"phase"] isEqualToString:@"Prepare"] &&
        [info[@"fromEnvironmentMode"] isEqualToString:@"home-screen"] &&
        [info[@"targetEnvironmentMode"] isEqualToString:@"application"] &&
        transitionIdentifier.length > 0;
    if (!exactPrepare) {
        return;
    }
    NSInteger displayOrientation = UIInterfaceOrientationUnknown;
    NSDictionary<NSString *, id> *orientationDetails = nil;
    MFResolveMainDisplayInterfaceOrientation(
        &displayOrientation, &orientationDetails);
    UIWindowScene *mainScene = MFMainSpringBoardWindowScene();
    CGSize displaySize = mainScene.coordinateSpace.bounds.size;
    NSString *sourceOrientation = [info[@"fromInterfaceOrientation"]
        isKindOfClass:NSString.class] ?
            info[@"fromInterfaceOrientation"] : @"";
    BOOL transitionFromPortrait =
        [sourceOrientation isEqualToString:@"UIInterfaceOrientationPortrait"] ||
        [sourceOrientation isEqualToString:
            @"UIInterfaceOrientationPortraitUpsideDown"];
    BOOL displayPortrait = UIInterfaceOrientationIsPortrait(
            (UIInterfaceOrientation)displayOrientation) ||
        (displayOrientation == UIInterfaceOrientationUnknown &&
         displaySize.height > displaySize.width) || transitionFromPortrait;
    self.pendingTransitionIdentifier = transitionIdentifier;
    self.pendingPrepareAt = [NSDate date];
    self.pendingPrepareDisplayOrientation = displayOrientation;
    self.pendingPrepareDisplayPortrait = displayPortrait;
    self.pendingPrepareEvidence = @{
        @"transitionIdentifier": transitionIdentifier,
        @"fromEnvironmentMode": info[@"fromEnvironmentMode"] ?: @"",
        @"targetEnvironmentMode":
            info[@"targetEnvironmentMode"] ?: @"",
        @"fromInterfaceOrientation": sourceOrientation,
        @"targetInterfaceOrientation":
            info[@"targetInterfaceOrientation"] ?: @"",
        @"displayOrientation": @(displayOrientation),
        @"displayOrientationDetails": orientationDetails ?: @{},
        @"displayBounds": mainScene == nil ? @"" :
            NSStringFromCGRect(mainScene.coordinateSpace.bounds),
        @"displayPortrait": @(displayPortrait),
        @"exactPrepare": @YES,
        @"observerOnly": @YES,
        @"businessMutation": @NO
    };
    MFVerboseLog(@"[MeiFlow] small-window evidence stage=orientation-main-transition-prepare-v173 source=main-transition transitionID=%@ from=%@ to=%@ displayOrientation=%ld displayBounds=%@ displayPortrait=%d observerOnly=1 businessMutation=0",
          transitionIdentifier,
          sourceOrientation,
          self.pendingPrepareEvidence[@"targetInterfaceOrientation"],
          (long)displayOrientation,
          self.pendingPrepareEvidence[@"displayBounds"],
          displayPortrait);
    [self attemptFrontDisplayRendezvous];
}

- (void)observeFrontDisplay:(id)frontDisplay
           bundleIdentifier:(NSString *)bundleIdentifier
       frontmostApplication:(BOOL)frontmostApplication {
    // Development evidence: nothing before start, nothing without verbose
    // diagnostics (431).
    if (!self.started || !MFVerboseLoggingEnabled()) {
        return;
    }
    if (!NSThread.isMainThread) {
        self.rejectedRendezvousCount += 1;
        return;
    }
    self.pendingFrontBundleIdentifier = [bundleIdentifier copy] ?: @"";
    self.pendingFrontAt = [NSDate date];
    self.pendingFrontmostApplication = frontmostApplication;
    self.pendingFrontEvidence = @{
        @"bundleIdentifier": self.pendingFrontBundleIdentifier,
        @"frontmostApplication": @(frontmostApplication),
        @"frontDisplay": MFSceneOrientationProbeObjectSnapshot(
            frontDisplay, YES),
        @"observerOnly": @YES,
        @"businessMutation": @NO
    };
    [self attemptFrontDisplayRendezvous];
}

- (void)attemptFrontDisplayRendezvous {
    if (self.pendingPrepareAt == nil || self.pendingFrontAt == nil) {
        return;
    }
    NSTimeInterval interval = [self.pendingFrontAt
        timeIntervalSinceDate:self.pendingPrepareAt];
    NSDictionary<NSString *, id> *policy =
        MFSmallWindowInstalledOrientationPolicy(
            self.pendingFrontBundleIdentifier,
            self.pendingPrepareDisplayOrientation) ?: @{};
    MFSmallWindowOrientationAspect targetAspect =
        (MFSmallWindowOrientationAspect)[policy[@"aspectValue"] integerValue];
    NSString *rendezvousKey = [NSString stringWithFormat:@"%@#%@",
        self.pendingTransitionIdentifier,
        self.pendingFrontBundleIdentifier];
    BOOL duplicate = rendezvousKey.length > 1 &&
        [self.lastAcceptedRendezvousKey isEqualToString:rendezvousKey];
    MFSceneOrientationEvidenceRendezvousInputs inputs = {
        .exactPrepare = self.pendingTransitionIdentifier.length > 0,
        .prepareOnMainThread = YES,
        .transitionIdentifierPresent =
            self.pendingTransitionIdentifier.length > 0,
        .fromHomeScreen = [self.pendingPrepareEvidence[
            @"fromEnvironmentMode"] isEqualToString:@"home-screen"],
        .toApplication = [self.pendingPrepareEvidence[
            @"targetEnvironmentMode"] isEqualToString:@"application"],
        .frontmostApplication = self.pendingFrontmostApplication,
        .targetBundlePresent = self.pendingFrontBundleIdentifier.length > 0,
        .targetLandscapeConstrained =
            [policy[@"constrained"] boolValue] &&
            targetAspect == MFSmallWindowOrientationAspectLandscape,
        .displayPortraitAtPrepare = self.pendingPrepareDisplayPortrait,
        .duplicateRendezvous = duplicate,
        .intervalSeconds = interval
    };
    BOOL admitted = MFSceneOrientationEvidenceRendezvousAllowed(
        inputs, MFSceneOrientationProbeRendezvousWindow);
    if (!admitted) {
        self.rejectedRendezvousCount += 1;
        if (self.rejectedRendezvousCount <=
            MFSceneOrientationProbeMaximumRejectedLogs) {
            NSLog(@"[MeiFlow] small-window evidence stage=orientation-rendezvous-rejected-v173 source=front-display-rendezvous transitionID=%@ bundle=%@ interval=%.3f exactPrepare=%d fromHome=%d toApplication=%d frontmost=%d targetPresent=%d targetLandscape=%d displayPortrait=%d duplicate=%d rejected=%lu rejectedLogLimit=%lu observerOnly=1 businessMutation=0",
                  self.pendingTransitionIdentifier,
                  self.pendingFrontBundleIdentifier,
                  interval,
                  inputs.exactPrepare,
                  inputs.fromHomeScreen,
                  inputs.toApplication,
                  inputs.frontmostApplication,
                  inputs.targetBundlePresent,
                  inputs.targetLandscapeConstrained,
                  inputs.displayPortraitAtPrepare,
                  inputs.duplicateRendezvous,
                  (unsigned long)self.rejectedRendezvousCount,
                  (unsigned long)MFSceneOrientationProbeMaximumRejectedLogs);
        }
        return;
    }
    self.lastAcceptedRendezvousKey = rendezvousKey;
    self.frontDisplayRendezvousCount += 1;
    self.eligibleRouteCount += 1;
    self.generation += 1;
    self.generationSampleCount = 0;
    self.generationScheduledSampleCount = 0;
    self.generationCancelledSampleCount = 0;
    self.activeBundleIdentifier = self.pendingFrontBundleIdentifier;
    NSUInteger generation = self.generation;
    NSDictionary<NSString *, id> *evidence = @{
        @"generation": @(generation),
        @"transitionIdentifier": self.pendingTransitionIdentifier,
        @"bundleIdentifier": self.activeBundleIdentifier,
        @"intervalSeconds": @(interval),
        @"targetOrientationPolicy": policy,
        @"prepare": self.pendingPrepareEvidence ?: @{},
        @"frontDisplay": self.pendingFrontEvidence ?: @{},
        @"observerOnly": @YES,
        @"setterInvoked": @NO,
        @"businessMutation": @NO
    };
    self.lastRouteEvidence = evidence;
    MFVerboseLog(@"[MeiFlow] small-window evidence stage=orientation-rendezvous-admitted-v173 source=front-display-rendezvous generation=%lu transitionID=%@ bundle=%@ interval=%.3f from=%@ to=%@ displayOrientation=%ld displayBounds=%@ targetAspect=%ld constrained=%d observerOnly=1 setterInvoked=0 businessMutation=0",
          (unsigned long)generation,
          self.pendingTransitionIdentifier,
          self.activeBundleIdentifier,
          interval,
          self.pendingPrepareEvidence[@"fromInterfaceOrientation"],
          self.pendingPrepareEvidence[@"targetInterfaceOrientation"],
          (long)self.pendingPrepareDisplayOrientation,
          self.pendingPrepareEvidence[@"displayBounds"],
          (long)targetAspect,
          [policy[@"constrained"] boolValue]);
    [self emitCompactClassContractsForSource:@"front-display-rendezvous"
                                  generation:generation];
    [self scheduleSamplesForBundleIdentifier:self.activeBundleIdentifier
                                  generation:generation
                                      source:@"front-display-rendezvous"];
}

- (void)emitCompactClassContractsForSource:(NSString *)source
                                generation:(NSUInteger)generation {
    NSArray<NSString *> *classNames = @[
        @"SBWorkspaceApplicationSceneTransitionContext",
        @"SBMainDisplayLayoutState",
        @"SBDeviceApplicationSceneEntity",
        @"UIApplicationSceneTransitionContext",
        @"UIScenePresentationContext",
        @"UIMutableScenePresentationContext",
        @"UIScenePresentationManager"
    ];
    for (NSString *className in classNames) {
        NSDictionary<NSString *, id> *contract =
            [self.classContracts[className] isKindOfClass:NSDictionary.class] ?
                self.classContracts[className] : @{};
        NSDictionary<NSString *, id> *methods =
            [contract[@"methods"] isKindOfClass:NSDictionary.class] ?
                contract[@"methods"] : @{};
        MFVerboseLog(@"[MeiFlow] small-window evidence stage=orientation-class-contract-v173 source=%@ generation=%lu class=%@ available=%d methodCount=%lu layoutState=%@ orientation=%@ setOrientation=%@ resizes=%@ setResizes=%@ hostTransformer=%@ setHostTransformer=%@ layerOverrides=%@ defaultContext=%@ modifyDefaultContext=%@ getterOnly=1 setterInvoked=0 businessMutation=0",
              source,
              (unsigned long)generation,
              className,
              [contract[@"available"] boolValue],
              (unsigned long)methods.count,
              MFSceneOrientationProbeContractType(methods, @"layoutState"),
              MFSceneOrientationProbeContractType(
                  methods, @"interfaceOrientation"),
              MFSceneOrientationProbeContractType(
                  methods, @"setInterfaceOrientation:"),
              MFSceneOrientationProbeContractType(
                  methods, @"resizesHostedContext"),
              MFSceneOrientationProbeContractType(
                  methods, @"setResizesHostedContext:"),
              MFSceneOrientationProbeContractType(
                  methods, @"hostTransformer"),
              MFSceneOrientationProbeContractType(
                  methods, @"setHostTransformer:"),
              MFSceneOrientationProbeContractType(
                  methods, @"layerPresentationOverrides"),
              MFSceneOrientationProbeContractType(
                  methods, @"defaultPresentationContext"),
              MFSceneOrientationProbeContractType(
                  methods, @"modifyDefaultPresentationContext:"));
    }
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

- (NSString *)sampleBundleIdentifier:(NSString *)bundleIdentifier
                           generation:(NSUInteger)generation
                               source:(NSString *)source
                               planID:(NSUInteger)planID
                          sampleIndex:(NSUInteger)sampleIndex
                          sampleTotal:(NSUInteger)sampleTotal
                                phase:(NSString *)phase {
    NSString *cancellationReason = @"";
    if (generation != self.generation) {
        cancellationReason = @"generation-replaced";
    } else if (![self.activeBundleIdentifier
            isEqualToString:bundleIdentifier]) {
        cancellationReason = @"bundle-replaced";
    } else if (self.generationSampleCount >=
            MFSceneOrientationProbeMaximumSamples) {
        cancellationReason = @"sample-cap";
    }
    if (cancellationReason.length > 0) {
        self.cancelledSampleCount += 1;
        if (generation == self.generation) {
            self.generationCancelledSampleCount += 1;
        }
        NSLog(@"[MeiFlow] small-window evidence stage=orientation-sample-cancelled-v173 source=%@ plan=%lu generation=%lu currentGeneration=%lu sample=%lu/%lu phase=%@ bundle=%@ activeBundle=%@ reason=%@ cancelledTotal=%lu observerOnly=1 businessMutation=0",
              source,
              (unsigned long)planID,
              (unsigned long)generation,
              (unsigned long)self.generation,
              (unsigned long)sampleIndex,
              (unsigned long)sampleTotal,
              phase,
              bundleIdentifier,
              self.activeBundleIdentifier,
              cancellationReason,
              (unsigned long)self.cancelledSampleCount);
        return cancellationReason;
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
    id presentationManager = MFSceneOrientationProbeObjectGetter(
        scene, @"uiPresentationManager");
    id defaultPresentationContext = MFSceneOrientationProbeObjectGetter(
        presentationManager, @"defaultPresentationContext");
    id clientSettingsObject = MFSceneOrientationProbeObjectGetter(
        scene, @"clientSettings");
    NSDictionary<NSString *, id> *lifecycle =
        MFApplicationSceneLifecycleSnapshot(scene) ?: @{};
    NSDictionary<NSString *, id> *clientBridge =
        [MFSceneStateBridge latestForegroundState] ?: @{};
    NSDictionary<NSString *, id> *evidence = @{
        @"phase": phase ?: @"",
        @"generation": @(generation),
        @"source": source ?: @"",
        @"planID": @(planID),
        @"sampleIndex": @(sampleIndex),
        @"sampleTotal": @(sampleTotal),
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
        @"presentationManager": MFSceneOrientationProbeObjectSnapshot(
            presentationManager, YES),
        @"defaultPresentationContext":
            MFSceneOrientationProbeObjectSnapshot(
                defaultPresentationContext, YES),
        @"lifecycle": MFSceneOrientationProbeCompactLifecycle(
            lifecycle),
        @"clientBridge": MFSceneOrientationProbeCompactClient(
            clientBridge),
        @"observerOnly": @YES,
        @"getterArguments": @0,
        @"setterInvoked": @NO,
        @"sceneMutationInvoked": @NO,
        @"layoutMutationInvoked": @NO,
        @"presentationMutationInvoked": @NO,
        @"businessMutation": @NO
    };
    self.sampleCount += 1;
    self.generationSampleCount += 1;
    self.lastSampleEvidence = evidence;
    NSString *sceneIdentifier = [identity[@"sceneIdentifier"]
        isKindOfClass:NSString.class] ? identity[@"sceneIdentifier"] : @"";
    MFVerboseLog(@"[MeiFlow] small-window evidence stage=orientation-sample-core-v173 source=%@ plan=%lu generation=%lu sample=%lu/%lu phase=%@ bundle=%@ front=%@ displayOrientation=%ld displayBounds=%@ unique=%d sceneClass=%@ sceneToken=%@ sceneID=%@ sceneFrame=%@ serverOrientation=%@ clientFrame=%@ clientOrientation=%@ angle=%@ orientationMap=%@ emittedGeneration=%lu observerOnly=1 businessMutation=0",
          source,
          (unsigned long)planID,
          (unsigned long)generation,
          (unsigned long)sampleIndex,
          (unsigned long)sampleTotal,
          phase,
          bundleIdentifier,
          MFFrontmostApplicationBundleIdentifier() ?: @"",
          (long)displayOrientation,
          mainScene == nil ? @"-" :
              MFSceneOrientationProbeBoundedDescription(
                  NSStringFromCGRect(mainScene.coordinateSpace.bounds), 80),
          unique,
          scene == nil ? @"-" : NSStringFromClass([scene class]),
          MFSceneOrientationProbeObjectToken(scene),
          sceneIdentifier,
          MFSceneOrientationProbeCompactGetterDescription(
              settingsObject, @"frame", NO),
          MFSceneOrientationProbeCompactGetterDescription(
              settingsObject, @"interfaceOrientation", NO),
          MFSceneOrientationProbeCompactGetterDescription(
              clientSettingsObject, @"frame", NO),
          MFSceneOrientationProbeCompactGetterDescription(
              clientSettingsObject, @"interfaceOrientation", NO),
          MFSceneOrientationProbeCompactGetterDescription(
              settingsObject,
              @"angleFromHostReferenceUprightDirection", NO),
          MFSceneOrientationProbeCompactGetterDescription(
              settingsObject, @"interfaceOrientationMapResolver", NO),
          (unsigned long)self.generationSampleCount);
    MFVerboseLog(@"[MeiFlow] small-window evidence stage=orientation-sample-presentation-v173 source=%@ plan=%lu generation=%lu sample=%lu/%lu manager=%@@%@ context=%@@%@ contextResizes=%@ contextStopsHitTest=%@ contextLayerTypes=%@ contextTransformer=%@ contextOverrides=%@ getterOnly=1 setterInvoked=0 businessMutation=0",
          source,
          (unsigned long)planID,
          (unsigned long)generation,
          (unsigned long)sampleIndex,
          (unsigned long)sampleTotal,
          presentationManager == nil ? @"-" :
              NSStringFromClass([presentationManager class]),
          MFSceneOrientationProbeObjectToken(presentationManager),
          defaultPresentationContext == nil ? @"-" :
              NSStringFromClass([defaultPresentationContext class]),
          MFSceneOrientationProbeObjectToken(defaultPresentationContext),
          MFSceneOrientationProbeCompactGetterDescription(
              defaultPresentationContext, @"resizesHostedContext", NO),
          MFSceneOrientationProbeCompactGetterDescription(
              defaultPresentationContext,
              @"stopsHitTestTransformAccumulation", NO),
          MFSceneOrientationProbeCompactGetterDescription(
              defaultPresentationContext, @"presentedLayerTypes", YES),
          MFSceneOrientationProbeCompactGetterDescription(
              defaultPresentationContext, @"hostTransformer", NO),
          MFSceneOrientationProbeCompactGetterDescription(
              defaultPresentationContext,
              @"layerPresentationOverrides", NO));
    MFVerboseLog(@"[MeiFlow] small-window evidence stage=orientation-sample-client-v173 source=%@ plan=%lu generation=%lu sample=%lu/%lu managerResizes=%@ managerTransformer=%@ managerOverrides=%@ bridgeBundle=%@ bridgeScene=%@ bridgeActive=%@ bridgeOrientation=%@ bridgeWidth=%@ bridgeHeight=%@ lifecycleForeground=%@ lifecycleBackgrounded=%@ lifecycleState=%@ workspaceReleased=%@ getterOnly=1 setterInvoked=0 businessMutation=0",
          source,
          (unsigned long)planID,
          (unsigned long)generation,
          (unsigned long)sampleIndex,
          (unsigned long)sampleTotal,
          MFSceneOrientationProbeCompactGetterDescription(
              presentationManager, @"resizesHostedContext", NO),
          MFSceneOrientationProbeCompactGetterDescription(
              presentationManager, @"hostTransformer", NO),
          MFSceneOrientationProbeCompactGetterDescription(
              presentationManager, @"layerPresentationOverrides", NO),
          MFSceneOrientationProbeDictionaryValue(
              clientBridge, @"bundleIdentifier"),
          MFSceneOrientationProbeDictionaryValue(
              clientBridge, @"sceneIdentifier"),
          MFSceneOrientationProbeDictionaryValue(clientBridge, @"active"),
          MFSceneOrientationProbeDictionaryValue(
              clientBridge, @"interfaceOrientation"),
          MFSceneOrientationProbeDictionaryValue(clientBridge, @"width"),
          MFSceneOrientationProbeDictionaryValue(clientBridge, @"height"),
          MFSceneOrientationProbeDictionaryValue(lifecycle, @"foreground"),
          MFSceneOrientationProbeDictionaryValue(
              lifecycle, @"backgrounded"),
          MFSceneOrientationProbeDictionaryValue(
              lifecycle, @"contentState"),
          MFSceneOrientationProbeDictionaryValue(
              lifecycle, @"workspaceFullReleased"));
    return @"emitted";
}

- (void)scheduleSamplesForBundleIdentifier:(NSString *)bundleIdentifier
                                  generation:(NSUInteger)generation
                                      source:(NSString *)source {
    NSArray<NSNumber *> *delays = @[@0.0, @0.05, @0.25, @0.50,
                                    @1.0, @2.0, @4.0];
    self.samplePlanCount += 1;
    NSUInteger planID = self.samplePlanCount;
    self.scheduledSampleCount += delays.count;
    if (generation == self.generation) {
        self.generationScheduledSampleCount += delays.count;
    }
    NSMutableDictionary<NSString *, NSNumber *> *planCounts = [@{
        @"emitted": @0,
        @"cancelled": @0
    } mutableCopy];
    MFVerboseLog(@"[MeiFlow] small-window evidence stage=orientation-sample-plan-v173 source=%@ plan=%lu generation=%lu bundle=%@ scheduled=%lu delays=0,0.05,0.25,0.50,1.0,2.0,4.0 scheduledGeneration=%lu observerOnly=1 businessMutation=0",
          source,
          (unsigned long)planID,
          (unsigned long)generation,
          bundleIdentifier,
          (unsigned long)delays.count,
          (unsigned long)self.generationScheduledSampleCount);
    [delays enumerateObjectsUsingBlock:^(NSNumber *delayValue,
                                         NSUInteger index,
                                         __unused BOOL *stop) {
        NSTimeInterval delay = delayValue.doubleValue;
        NSString *phase = delay <= 0.0 ? @"returned-next-turn" :
            [NSString stringWithFormat:@"returned+%.2f", delay];
        dispatch_after(dispatch_time(
            DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)),
            dispatch_get_main_queue(), ^{
                NSString *outcome =
                    [self sampleBundleIdentifier:bundleIdentifier
                                       generation:generation
                                           source:source
                                           planID:planID
                                      sampleIndex:index + 1
                                      sampleTotal:delays.count
                                            phase:phase];
                NSString *countKey = [outcome isEqualToString:@"emitted"] ?
                    @"emitted" : @"cancelled";
                planCounts[countKey] = @(
                    [planCounts[countKey] unsignedIntegerValue] + 1);
                if (index + 1 == delays.count) {
                    MFVerboseLog(@"[MeiFlow] small-window evidence stage=orientation-sample-plan-complete-v173 source=%@ plan=%lu generation=%lu currentGeneration=%lu bundle=%@ scheduled=%lu emitted=%lu cancelled=%lu emittedTotal=%lu cancelledTotal=%lu observerOnly=1 businessMutation=0",
                          source,
                          (unsigned long)planID,
                          (unsigned long)generation,
                          (unsigned long)self.generation,
                          bundleIdentifier,
                          (unsigned long)delays.count,
                          (unsigned long)[planCounts[@"emitted"]
                              unsignedIntegerValue],
                          (unsigned long)[planCounts[@"cancelled"]
                              unsignedIntegerValue],
                          (unsigned long)self.sampleCount,
                          (unsigned long)self.cancelledSampleCount);
                }
            });
    }];
}

- (void)observeWorkspaceRoute:(NSString *)route
                        stage:(NSString *)stage
       targetBundleIdentifier:(NSString *)targetBundleIdentifier
                      request:(id)request
                      options:(id)options
                   activation:(id)activation
                       origin:(id)origin
                       result:(id)result {
    if (!self.started || !MFVerboseLoggingEnabled()) {
        return;
    }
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
        self.generationSampleCount = 0;
        self.generationScheduledSampleCount = 0;
        self.generationCancelledSampleCount = 0;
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
    MFVerboseLog(@"[MeiFlow] small-window evidence stage=orientation-route-observed-v173 source=workspace-route route=%@ routeStage=%@ generation=%lu bundle=%@ displayOrientation=%ld targetAspect=%ld constrained=%d observerOnly=1 argumentsMutated=0 setterInvoked=0 opensApplication=0 businessMutation=0",
          route ?: @"",
          stage ?: @"",
          (unsigned long)generation,
          targetBundleIdentifier,
          (long)displayOrientation,
          (long)[policy[@"aspectValue"] integerValue],
          [policy[@"constrained"] boolValue]);
    if ([stage isEqualToString:@"will-handle"] &&
        self.eligibleRouteCount == 1) {
        [self emitCompactClassContractsForSource:@"workspace-route"
                                      generation:generation];
    }
    if ([stage isEqualToString:@"returned"]) {
        [self scheduleSamplesForBundleIdentifier:targetBundleIdentifier
                                      generation:generation
                                          source:@"workspace-route"];
    }
}

- (NSDictionary<NSString *, id> *)diagnosticSnapshot {
    return @{
        @"systemObserver": MFSceneOrientationSystemObserverDiagnosticSnapshot(),
        @"generation": @(self.generation),
        @"eligibleRouteCount": @(self.eligibleRouteCount),
        @"frontDisplayRendezvousCount": @(
            self.frontDisplayRendezvousCount),
        @"sampleCount": @(self.sampleCount),
        @"generationSampleCount": @(self.generationSampleCount),
        @"scheduledSampleCount": @(self.scheduledSampleCount),
        @"cancelledSampleCount": @(self.cancelledSampleCount),
        @"generationScheduledSampleCount": @(
            self.generationScheduledSampleCount),
        @"generationCancelledSampleCount": @(
            self.generationCancelledSampleCount),
        @"samplePlanCount": @(self.samplePlanCount),
        @"skippedRouteCount": @(self.skippedRouteCount),
        @"rejectedRendezvousCount": @(self.rejectedRendezvousCount),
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
