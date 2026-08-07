#import "MFSmallWindowLifecycleProbe.h"

#import "MFSmallWindowSceneDiscovery.h"

#import <objc/message.h>
#import <objc/runtime.h>

static CFStringRef const MFLifecyclePreferencesDomain =
    CFSTR("com.xcode.meiflow");
static CFStringRef const MFLifecycleReportKey =
    CFSTR("SmallWindowLifecycleReport");
static NSString *const MFLifecycleBundleIdentifier = @"com.apple.Preferences";
static NSTimeInterval const MFLifecycleSampleInterval = 0.25;
static NSUInteger const MFLifecycleMaximumSamples = 32;
static NSUInteger const MFLifecycleMaximumMethods = 160;
static NSUInteger const MFLifecycleMaximumLayers = 8;

@interface MFSmallWindowLifecycleProbe ()

@property (nonatomic, copy, nullable) NSString *activeToken;
@property (nonatomic, strong, nullable) NSDate *startedAt;
@property (nonatomic, strong) NSMutableArray<NSDictionary<NSString *, id> *> *samples;
@property (nonatomic, copy) NSDictionary<NSString *, id> *runtimeSurface;

- (void)captureSampleAtIndex:(NSUInteger)index token:(NSString *)token;
- (void)persistWithStatus:(NSString *)status success:(BOOL)success;

@end


static Method MFLifecycleMethod(id target, NSString *selectorName) {
    return target == nil ? NULL : class_getInstanceMethod(
        [target class],
        NSSelectorFromString(selectorName)
    );
}

static id MFLifecycleObjectValue(id target, NSString *selectorName) {
    Method method = MFLifecycleMethod(target, selectorName);
    if (method == NULL || method_getNumberOfArguments(method) != 2) {
        return nil;
    }
    char *returnType = method_copyReturnType(method);
    BOOL returnsObject = returnType != NULL &&
        (returnType[0] == '@' || returnType[0] == '#');
    free(returnType);
    if (!returnsObject) {
        return nil;
    }
    @try {
        id (*sendObject)(id, SEL) = (void *)objc_msgSend;
        return sendObject(target, NSSelectorFromString(selectorName));
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

static id MFLifecycleObjectIvar(id target, NSString *ivarName) {
    if (target == nil || ivarName.length == 0) {
        return nil;
    }
    Ivar ivar = class_getInstanceVariable([target class], ivarName.UTF8String);
    const char *type = ivar == NULL ? NULL : ivar_getTypeEncoding(ivar);
    if (ivar == NULL || type == NULL || type[0] != '@') {
        return nil;
    }
    return object_getIvar(target, ivar);
}

static NSString *MFLifecycleObjectToken(id object) {
    return object == nil ? @"" : [NSString stringWithFormat:@"%p", object];
}

static NSDictionary<NSString *, id> *MFLifecycleValueReport(
    id target,
    NSArray<NSString *> *selectorNames
) {
    NSMutableDictionary<NSString *, id> *report = [NSMutableDictionary dictionary];
    for (NSString *selectorName in selectorNames) {
        Method method = MFLifecycleMethod(target, selectorName);
        if (method == NULL || method_getNumberOfArguments(method) != 2) {
            continue;
        }
        const char *types = method_getTypeEncoding(method);
        char *returnType = method_copyReturnType(method);
        NSMutableDictionary<NSString *, id> *entry = [@{
            @"types": types == NULL ? @"" : [NSString stringWithUTF8String:types]
        } mutableCopy];
        if (returnType == NULL) {
            report[selectorName] = [entry copy];
            continue;
        }

        SEL selector = NSSelectorFromString(selectorName);
        @try {
            switch (returnType[0]) {
                case 'B': {
                    BOOL (*sendValue)(id, SEL) = (void *)objc_msgSend;
                    entry[@"value"] = @(sendValue(target, selector));
                    break;
                }
                case 'c':
                case 's':
                case 'i': {
                    int (*sendValue)(id, SEL) = (void *)objc_msgSend;
                    entry[@"value"] = @(sendValue(target, selector));
                    break;
                }
                case 'C':
                case 'S':
                case 'I': {
                    unsigned int (*sendValue)(id, SEL) = (void *)objc_msgSend;
                    entry[@"value"] = @(sendValue(target, selector));
                    break;
                }
                case 'l':
                case 'q': {
                    long long (*sendValue)(id, SEL) = (void *)objc_msgSend;
                    entry[@"value"] = @(sendValue(target, selector));
                    break;
                }
                case 'L':
                case 'Q': {
                    unsigned long long (*sendValue)(id, SEL) = (void *)objc_msgSend;
                    entry[@"value"] = @(sendValue(target, selector));
                    break;
                }
                case 'f': {
                    float (*sendValue)(id, SEL) = (void *)objc_msgSend;
                    entry[@"value"] = @(sendValue(target, selector));
                    break;
                }
                case 'd': {
                    double (*sendValue)(id, SEL) = (void *)objc_msgSend;
                    entry[@"value"] = @(sendValue(target, selector));
                    break;
                }
                case '@':
                case '#': {
                    id (*sendValue)(id, SEL) = (void *)objc_msgSend;
                    id value = sendValue(target, selector);
                    if ([value isKindOfClass:NSString.class] ||
                        [value isKindOfClass:NSNumber.class]) {
                        entry[@"value"] = value;
                    } else if (value != nil) {
                        entry[@"valueClass"] = NSStringFromClass([value class]);
                    }
                    break;
                }
                default:
                    entry[@"skippedReturnType"] =
                        [NSString stringWithUTF8String:returnType];
                    break;
            }
        } @catch (NSException *exception) {
            entry[@"exceptionName"] = exception.name ?: @"";
        }
        free(returnType);
        report[selectorName] = [entry copy];
    }
    return [report copy];
}

static BOOL MFLifecycleMethodNameIsRelevant(NSString *selectorName) {
    NSString *lowercaseName = selectorName.lowercaseString;
    for (NSString *keyword in @[
        @"foreground", @"background", @"visible", @"activation", @"lifecycle",
        @"activity", @"assertion", @"content", @"scene", @"layer", @"context",
        @"process", @"pid", @"suspend", @"host", @"orientation", @"level"
    ]) {
        if ([lowercaseName containsString:keyword]) {
            return YES;
        }
    }
    return NO;
}

static NSDictionary<NSString *, NSString *> *MFLifecycleMatchingMethods(Class candidate) {
    if (candidate == Nil) {
        return @{};
    }
    NSMutableDictionary<NSString *, NSString *> *methods = [NSMutableDictionary dictionary];
    for (Class current = candidate;
         current != Nil && current != NSObject.class;
         current = class_getSuperclass(current)) {
        unsigned int methodCount = 0;
        Method *methodList = class_copyMethodList(current, &methodCount);
        for (unsigned int index = 0;
             index < methodCount && methods.count < MFLifecycleMaximumMethods;
             index++) {
            NSString *selectorName = NSStringFromSelector(method_getName(methodList[index]));
            if (!MFLifecycleMethodNameIsRelevant(selectorName)) {
                continue;
            }
            const char *types = method_getTypeEncoding(methodList[index]);
            NSString *key = [NSString stringWithFormat:@"%@ -%@",
                                                       NSStringFromClass(current),
                                                       selectorName];
            methods[key] = types == NULL ? @"" : [NSString stringWithUTF8String:types];
        }
        free(methodList);
        if (methods.count >= MFLifecycleMaximumMethods) {
            break;
        }
    }
    return [methods copy];
}

static id MFLifecycleApplication(void) {
    Class controllerClass = NSClassFromString(@"SBApplicationController");
    SEL sharedSelector = NSSelectorFromString(@"sharedInstance");
    SEL lookupSelector = NSSelectorFromString(@"applicationWithBundleIdentifier:");
    Method sharedMethod = controllerClass == Nil ? NULL :
        class_getClassMethod(controllerClass, sharedSelector);
    if (sharedMethod == NULL || method_getNumberOfArguments(sharedMethod) != 2) {
        return nil;
    }
    char *sharedReturnType = method_copyReturnType(sharedMethod);
    BOOL sharedReturnsObject = sharedReturnType != NULL &&
        (sharedReturnType[0] == '@' || sharedReturnType[0] == '#');
    free(sharedReturnType);
    if (!sharedReturnsObject) {
        return nil;
    }
    @try {
        id (*sendObject)(id, SEL) = (void *)objc_msgSend;
        id controller = sendObject(controllerClass, sharedSelector);
        Method lookupMethod = MFLifecycleMethod(
            controller,
            NSStringFromSelector(lookupSelector)
        );
        if (lookupMethod == NULL || method_getNumberOfArguments(lookupMethod) != 3) {
            return nil;
        }
        char *lookupReturnType = method_copyReturnType(lookupMethod);
        BOOL lookupReturnsObject = lookupReturnType != NULL &&
            (lookupReturnType[0] == '@' || lookupReturnType[0] == '#');
        free(lookupReturnType);
        if (!lookupReturnsObject) {
            return nil;
        }
        id (*sendObjectWithObject)(id, SEL, id) = (void *)objc_msgSend;
        return sendObjectWithObject(controller,
                                    lookupSelector,
                                    MFLifecycleBundleIdentifier);
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

static NSDictionary<NSString *, id> *MFLifecycleLayerReport(id layer) {
    NSMutableDictionary<NSString *, id> *report = [@{
        @"class": NSStringFromClass([layer class])
    } mutableCopy];
    id identifier = MFLifecycleObjectValue(layer, @"identifier");
    if ([identifier isKindOfClass:NSString.class]) {
        report[@"identifier"] = identifier;
    }
    id context = MFLifecycleObjectValue(layer, @"context");
    if (context != nil) {
        report[@"contextClass"] = NSStringFromClass([context class]);
    }
    report[@"values"] = MFLifecycleValueReport(layer, @[
        @"contextID", @"level", @"isVisible", @"visible"
    ]);
    return [report copy];
}

static NSDictionary<NSString *, id> *MFLifecycleSample(NSUInteger index,
                                                         NSDate *startedAt) {
    id scene = [MFSmallWindowSceneDiscovery
        sceneForBundleIdentifier:MFLifecycleBundleIdentifier
                 requiringLayers:NO];
    id application = MFLifecycleApplication();
    NSMutableDictionary<NSString *, id> *sample = [@{
        @"index": @(index),
        @"capturedAt": [NSDate date],
        @"offsetSeconds": @(-[startedAt timeIntervalSinceNow]),
        @"sceneAvailable": @(scene != nil),
        @"applicationAvailable": @(application != nil)
    } mutableCopy];

    if (application != nil) {
        sample[@"applicationClass"] = NSStringFromClass([application class]);
        sample[@"applicationValues"] = MFLifecycleValueReport(application, @[
            @"isRunning", @"_isRunning", @"isForeground", @"isSuspended",
            @"processIdentifier", @"pid", @"visibility", @"runningReason"
        ]);
    }
    if (scene == nil) {
        return [sample copy];
    }

    sample[@"sceneClass"] = NSStringFromClass([scene class]);
    sample[@"sceneObjectToken"] = MFLifecycleObjectToken(scene);
    id sceneIdentifier = MFLifecycleObjectValue(scene, @"identifier");
    if ([sceneIdentifier isKindOfClass:NSString.class]) {
        sample[@"sceneIdentifier"] = sceneIdentifier;
    }
    sample[@"sceneValues"] = MFLifecycleValueReport(scene, @[
        @"contentState", @"lifecycleState", @"activityMode", @"assertionState",
        @"isForeground", @"foreground", @"isVisible", @"visible",
        @"isLegacy", @"_isLegacy", @"isActive", @"isValid",
        @"_transactionID", @"workspaceIdentifier"
    ]);

    id workspace = MFLifecycleObjectIvar(scene, @"_workspace");
    id client = MFLifecycleObjectIvar(scene, @"_client");
    id clientProvider = MFLifecycleObjectIvar(scene, @"_clientProvider");
    id clientHandle = MFLifecycleObjectIvar(scene, @"_clientHandle");
    id clientProcess = MFLifecycleObjectIvar(scene, @"_clientProcess");
    id identityToken = MFLifecycleObjectIvar(scene, @"_identityToken");
    id workspacePropertyDelegate = MFLifecycleObjectValue(workspace, @"delegate");
    id workspaceObserver = MFLifecycleObjectIvar(workspace, @"_delegate");
    sample[@"ownership"] = @{
        @"workspaceClass": workspace == nil ? @"" : NSStringFromClass([workspace class]),
        @"workspaceObjectToken": MFLifecycleObjectToken(workspace),
        @"clientClass": client == nil ? @"" : NSStringFromClass([client class]),
        @"clientObjectToken": MFLifecycleObjectToken(client),
        @"clientProviderClass": clientProvider == nil ? @"" :
            NSStringFromClass([clientProvider class]),
        @"clientProviderObjectToken": MFLifecycleObjectToken(clientProvider),
        @"clientHandleClass": clientHandle == nil ? @"" :
            NSStringFromClass([clientHandle class]),
        @"clientHandleObjectToken": MFLifecycleObjectToken(clientHandle),
        @"clientProcessClass": clientProcess == nil ? @"" :
            NSStringFromClass([clientProcess class]),
        @"clientProcessObjectToken": MFLifecycleObjectToken(clientProcess),
        @"clientProcessValues": MFLifecycleValueReport(clientProcess, @[
            @"pid", @"bundleIdentifier"
        ]),
        @"identityTokenClass": identityToken == nil ? @"" :
            NSStringFromClass([identityToken class]),
        @"identityTokenObjectToken": MFLifecycleObjectToken(identityToken),
        @"identityTokenValues": MFLifecycleValueReport(identityToken, @[
            @"stringRepresentation"
        ]),
        @"workspacePropertyDelegateClass": workspacePropertyDelegate == nil ? @"" :
            NSStringFromClass([workspacePropertyDelegate class]),
        @"workspaceObserverClass": workspaceObserver == nil ? @"" :
            NSStringFromClass([workspaceObserver class])
    };

    id settings = MFLifecycleObjectValue(scene, @"settings");
    if (settings != nil) {
        sample[@"settingsClass"] = NSStringFromClass([settings class]);
        sample[@"settingsObjectToken"] = MFLifecycleObjectToken(settings);
        sample[@"settingsValues"] = MFLifecycleValueReport(settings, @[
            @"isForeground", @"foreground", @"isBackgrounded", @"backgrounded",
            @"activationState", @"lifecycleState", @"activityMode",
            @"assertionState", @"isVisible", @"visible", @"hostPid",
            @"processIdentifier", @"interfaceOrientation"
        ]);
    }

    id layerManager = MFLifecycleObjectValue(scene, @"layerManager");
    sample[@"layerManagerObjectToken"] = MFLifecycleObjectToken(layerManager);
    id layers = MFLifecycleObjectValue(layerManager, @"layers");
    NSMutableArray<NSDictionary<NSString *, id> *> *layerReports =
        [NSMutableArray array];
    NSUInteger layerCount = 0;
    if ([layers conformsToProtocol:@protocol(NSFastEnumeration)]) {
        for (id layer in layers) {
            layerCount += 1;
            if (layer != nil && layerReports.count < MFLifecycleMaximumLayers) {
                [layerReports addObject:MFLifecycleLayerReport(layer)];
            }
        }
    }
    sample[@"layerCount"] = @(layerCount);
    sample[@"layers"] = [layerReports copy];
    return [sample copy];
}

static NSDictionary<NSString *, id> *MFLifecycleRuntimeSurface(void) {
    id scene = [MFSmallWindowSceneDiscovery
        sceneForBundleIdentifier:MFLifecycleBundleIdentifier
                 requiringLayers:NO];
    id settings = MFLifecycleObjectValue(scene, @"settings");
    id application = MFLifecycleApplication();
    id layerManager = MFLifecycleObjectValue(scene, @"layerManager");
    id layers = MFLifecycleObjectValue(layerManager, @"layers");
    id firstLayer = nil;
    if ([layers conformsToProtocol:@protocol(NSFastEnumeration)]) {
        for (id layer in layers) {
            firstLayer = layer;
            break;
        }
    }
    return @{
        @"sceneClass": scene == nil ? @"" : NSStringFromClass([scene class]),
        @"sceneMethods": MFLifecycleMatchingMethods([scene class]),
        @"settingsClass": settings == nil ? @"" : NSStringFromClass([settings class]),
        @"settingsMethods": MFLifecycleMatchingMethods([settings class]),
        @"applicationClass": application == nil ? @"" :
            NSStringFromClass([application class]),
        @"applicationMethods": MFLifecycleMatchingMethods([application class]),
        @"layerClass": firstLayer == nil ? @"" : NSStringFromClass([firstLayer class]),
        @"layerMethods": MFLifecycleMatchingMethods([firstLayer class])
    };
}

@implementation MFSmallWindowLifecycleProbe

+ (instancetype)sharedProbe {
    static MFSmallWindowLifecycleProbe *probe;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        probe = [self new];
    });
    return probe;
}

- (instancetype)init {
    self = [super init];
    if (self != nil) {
        _samples = [NSMutableArray array];
        _runtimeSurface = @{};
    }
    return self;
}

- (void)startSettingsSceneLifecycleCapture {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self startSettingsSceneLifecycleCapture];
        });
        return;
    }
    if (self.activeToken != nil) {
        NSLog(@"[MeiFlow] small-window lifecycle-probe stage=busy");
        return;
    }

    self.activeToken = NSUUID.UUID.UUIDString;
    self.startedAt = [NSDate date];
    [self.samples removeAllObjects];
    self.runtimeSurface = MFLifecycleRuntimeSurface();
    NSLog(@"[MeiFlow] small-window lifecycle-probe stage=started token=%@ interval=%.2f samples=%lu",
          self.activeToken,
          MFLifecycleSampleInterval,
          (unsigned long)MFLifecycleMaximumSamples);
    [self captureSampleAtIndex:0 token:self.activeToken];
}

- (void)captureSampleAtIndex:(NSUInteger)index token:(NSString *)token {
    if (![self.activeToken isEqualToString:token] || self.startedAt == nil) {
        return;
    }

    NSDictionary<NSString *, id> *sample = MFLifecycleSample(index,
                                                               self.startedAt);
    [self.samples addObject:sample];
    BOOL completed = index + 1 >= MFLifecycleMaximumSamples;
    BOOL shouldPersist = completed || index == 0 || ((index + 1) % 8 == 0);
    if (shouldPersist) {
        [self persistWithStatus:completed ? @"completed" : @"collecting"
                        success:completed];
    }
    if (index % 4 == 0 || completed) {
        NSLog(@"[MeiFlow] small-window lifecycle-probe stage=%@ sample=%lu scene=%@ layers=%@",
              completed ? @"completed" : @"collecting",
              (unsigned long)index,
              sample[@"sceneAvailable"],
              sample[@"layerCount"] ?: @0);
    }
    if (completed) {
        self.activeToken = nil;
        self.startedAt = nil;
        return;
    }

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                 (int64_t)(MFLifecycleSampleInterval * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        [self captureSampleAtIndex:index + 1 token:token];
    });
}

- (void)persistWithStatus:(NSString *)status success:(BOOL)success {
    NSDictionary<NSString *, id> *report = @{
        @"capturedAt": [NSDate date],
        @"generation": self.activeToken ?: @"",
        @"packageVersion": @"0.6.3",
        @"reportSchemaVersion": @2,
        @"trigger": @"settings-button-return-home",
        @"referenceExperiment": @"0.5.9-background-scene-condition-read-only-replay",
        @"processIdentifier": @(NSProcessInfo.processInfo.processIdentifier),
        @"status": status,
        @"success": @(success),
        @"probeMode": @"read-only-scene-lifecycle",
        @"bundleIdentifier": MFLifecycleBundleIdentifier,
        @"sampleIntervalSeconds": @(MFLifecycleSampleInterval),
        @"maximumSamples": @(MFLifecycleMaximumSamples),
        @"sampleCount": @(self.samples.count),
        @"mutationPolicy": @"none",
        @"createsWindow": @NO,
        @"createsHostView": @NO,
        @"acquiresRunningBoardAssertion": @NO,
        @"runtimeSurface": self.runtimeSurface ?: @{},
        @"samples": [self.samples copy]
    };
    CFPreferencesSetAppValue(
        MFLifecycleReportKey,
        (__bridge CFPropertyListRef)report,
        MFLifecyclePreferencesDomain
    );
    CFPreferencesAppSynchronize(MFLifecyclePreferencesDomain);
}

@end
