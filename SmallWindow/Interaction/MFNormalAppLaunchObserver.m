#import "Runtime/MFCandidateIdentity.h"
#import "MFNormalAppLaunchObserver.h"

#import <UIKit/UIKit.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import <stdlib.h>

#import "MFSmallWindowEnvironment.h"
#import "MFVersion.h"

CFStringRef const MFNormalAppLaunchObservationRequestNotification =
    CFSTR("com.xcode.meiflow.normal-app-launch-observation-request");

static CFStringRef const MFNormalLaunchPreferencesDomain =
    CFSTR("com.xcode.meiflow");
static CFStringRef const MFNormalLaunchReportKey =
    CFSTR("NormalApplicationLaunchObservationReport");
static CFStringRef const MFNormalLaunchReportHistoryKey =
    CFSTR("NormalApplicationLaunchObservationReportHistory");
static NSString *MFNormalLaunchReportPath(void) {
    return [NSString stringWithFormat:
        @"/var/mobile/MeiFlow-%@-launch-contrast-report.plist",
        MFMeiFlowVersion];
}
static NSTimeInterval const MFNormalLaunchObservationDuration = 60.0;
static NSTimeInterval const MFNormalLaunchSampleInterval = 0.05;
static NSUInteger const MFNormalLaunchMaximumEvents = 360;

static NSArray<NSString *> *MFNormalLaunchTargetBundleIdentifiers(void) {
    return @[
        @"com.tencent.xin",
        @"com.ss.iphone.ugc.Aweme",
        @"com.tencent.mqq"
    ];
}

static NSString *MFNormalLaunchClassName(id object) {
    return object == nil ? @"" : NSStringFromClass([object class]);
}

static NSString *MFNormalLaunchObjectToken(id object) {
    return object == nil ? @"" :
        [NSString stringWithFormat:@"%p", (__bridge void *)object];
}

static Method MFNormalLaunchInstanceMethod(id object, NSString *selectorName) {
    return object == nil || selectorName.length == 0 ? NULL :
        class_getInstanceMethod([object class],
                                NSSelectorFromString(selectorName));
}

static BOOL MFNormalLaunchMethodReturnsObject(Method method) {
    if (method == NULL) {
        return NO;
    }
    char *returnType = method_copyReturnType(method);
    BOOL returnsObject = returnType != NULL &&
        (returnType[0] == '@' || returnType[0] == '#');
    free(returnType);
    return returnsObject;
}

static id MFNormalLaunchObjectGetter(id object, NSString *selectorName) {
    Method method = MFNormalLaunchInstanceMethod(object, selectorName);
    if (method == NULL || method_getNumberOfArguments(method) != 2) {
        return nil;
    }
    if (!MFNormalLaunchMethodReturnsObject(method)) {
        return nil;
    }
    @try {
        id (*sendObject)(id, SEL) = (void *)objc_msgSend;
        return sendObject(object, NSSelectorFromString(selectorName));
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

static NSNumber *MFNormalLaunchScalarGetter(id object,
                                            NSString *selectorName) {
    Method method = MFNormalLaunchInstanceMethod(object, selectorName);
    if (method == NULL || method_getNumberOfArguments(method) != 2) {
        return nil;
    }
    char *returnType = method_copyReturnType(method);
    if (returnType == NULL) {
        return nil;
    }
    NSNumber *value = nil;
    @try {
        SEL selector = NSSelectorFromString(selectorName);
        switch (returnType[0]) {
            case 'B': {
                BOOL (*sendValue)(id, SEL) = (void *)objc_msgSend;
                value = @(sendValue(object, selector));
                break;
            }
            case 'c': {
                signed char (*sendValue)(id, SEL) = (void *)objc_msgSend;
                value = @(sendValue(object, selector));
                break;
            }
            case 'C': {
                unsigned char (*sendValue)(id, SEL) = (void *)objc_msgSend;
                value = @(sendValue(object, selector));
                break;
            }
            case 'i': {
                int (*sendValue)(id, SEL) = (void *)objc_msgSend;
                value = @(sendValue(object, selector));
                break;
            }
            case 'I': {
                unsigned int (*sendValue)(id, SEL) = (void *)objc_msgSend;
                value = @(sendValue(object, selector));
                break;
            }
            case 'q': {
                long long (*sendValue)(id, SEL) = (void *)objc_msgSend;
                value = @(sendValue(object, selector));
                break;
            }
            case 'Q': {
                unsigned long long (*sendValue)(id, SEL) =
                    (void *)objc_msgSend;
                value = @(sendValue(object, selector));
                break;
            }
            default:
                break;
        }
    } @catch (__unused NSException *exception) {
        value = nil;
    }
    free(returnType);
    return value;
}

static void MFNormalLaunchAddScalarGetters(
    NSMutableDictionary<NSString *, id> *snapshot,
    id object,
    NSArray<NSString *> *selectorNames
) {
    for (NSString *selectorName in selectorNames) {
        NSNumber *value = MFNormalLaunchScalarGetter(object, selectorName);
        if (value != nil) {
            snapshot[selectorName] = value;
        }
    }
}

static NSDictionary<NSString *, id> *MFNormalLaunchProcessSnapshot(id process) {
    if (process == nil) {
        return @{ @"available": @NO };
    }
    NSMutableDictionary<NSString *, id> *snapshot = [@{
        @"available": @YES,
        @"class": MFNormalLaunchClassName(process),
        @"token": MFNormalLaunchObjectToken(process)
    } mutableCopy];
    MFNormalLaunchAddScalarGetters(snapshot, process, @[
        @"pid", @"processIdentifier", @"isRunning", @"isForeground",
        @"isSuspended", @"state", @"visibility"
    ]);
    id identity = MFNormalLaunchObjectGetter(process, @"identity");
    if (identity != nil) {
        snapshot[@"identityClass"] = MFNormalLaunchClassName(identity);
        snapshot[@"identityToken"] = MFNormalLaunchObjectToken(identity);
    }
    return [snapshot copy];
}

static NSDictionary<NSString *, id> *MFNormalLaunchLayerSnapshot(id layer) {
    if (layer == nil) {
        return @{};
    }
    NSMutableDictionary<NSString *, id> *snapshot = [@{
        @"class": MFNormalLaunchClassName(layer),
        @"token": MFNormalLaunchObjectToken(layer)
    } mutableCopy];
    id identifier = MFNormalLaunchObjectGetter(layer, @"identifier");
    if ([identifier isKindOfClass:NSString.class]) {
        snapshot[@"identifier"] = identifier;
    }
    MFNormalLaunchAddScalarGetters(snapshot, layer, @[
        @"contextID", @"level", @"isVisible", @"visible"
    ]);
    return [snapshot copy];
}

static NSDictionary<NSString *, id> *MFNormalLaunchSceneSnapshot(id scene,
                                                                  id handle) {
    if (scene == nil) {
        return @{ @"available": @NO };
    }
    NSMutableDictionary<NSString *, id> *snapshot = [@{
        @"available": @YES,
        @"class": MFNormalLaunchClassName(scene),
        @"token": MFNormalLaunchObjectToken(scene),
        @"handleClass": MFNormalLaunchClassName(handle),
        @"handleToken": MFNormalLaunchObjectToken(handle)
    } mutableCopy];
    id identifier = MFNormalLaunchObjectGetter(scene, @"identifier");
    if ([identifier isKindOfClass:NSString.class]) {
        snapshot[@"identifier"] = identifier;
    }
    MFNormalLaunchAddScalarGetters(snapshot, scene, @[
        @"_isLegacy", @"contentState", @"activationState"
    ]);

    id settings = MFNormalLaunchObjectGetter(scene, @"settings");
    if (settings != nil) {
        NSMutableDictionary<NSString *, id> *settingsSnapshot = [@{
            @"class": MFNormalLaunchClassName(settings),
            @"token": MFNormalLaunchObjectToken(settings)
        } mutableCopy];
        MFNormalLaunchAddScalarGetters(settingsSnapshot, settings, @[
            @"isForeground", @"isBackgrounded", @"isActive"
        ]);
        snapshot[@"settings"] = [settingsSnapshot copy];
    }

    id process = MFNormalLaunchObjectGetter(scene, @"clientProcess");
    snapshot[@"clientProcess"] = MFNormalLaunchProcessSnapshot(process);

    id layerManager = MFNormalLaunchObjectGetter(scene, @"layerManager");
    id layers = MFNormalLaunchObjectGetter(layerManager, @"layers");
    snapshot[@"layerManagerClass"] = MFNormalLaunchClassName(layerManager);
    snapshot[@"layerManagerToken"] = MFNormalLaunchObjectToken(layerManager);
    if ([layers respondsToSelector:@selector(count)]) {
        snapshot[@"layerCount"] = @([layers count]);
    }
    NSMutableArray<NSDictionary<NSString *, id> *> *layerSnapshots =
        [NSMutableArray array];
    if ([layers conformsToProtocol:@protocol(NSFastEnumeration)]) {
        for (id layer in layers) {
            if (layerSnapshots.count >= 8) {
                break;
            }
            [layerSnapshots addObject:MFNormalLaunchLayerSnapshot(layer)];
        }
    }
    snapshot[@"layers"] = [layerSnapshots copy];

    id presentationManager = MFNormalLaunchObjectGetter(
        scene, @"uiPresentationManager"
    );
    snapshot[@"presentationManagerClass"] =
        MFNormalLaunchClassName(presentationManager);
    snapshot[@"presentationManagerToken"] =
        MFNormalLaunchObjectToken(presentationManager);
    return [snapshot copy];
}

static NSDictionary<NSString *, id> *MFNormalLaunchApplicationSnapshot(
    id application
) {
    if (application == nil) {
        return @{ @"available": @NO };
    }
    NSMutableDictionary<NSString *, id> *snapshot = [@{
        @"available": @YES,
        @"class": MFNormalLaunchClassName(application),
        @"token": MFNormalLaunchObjectToken(application)
    } mutableCopy];
    id bundleIdentifier = MFNormalLaunchObjectGetter(
        application, @"bundleIdentifier"
    );
    if ([bundleIdentifier isKindOfClass:NSString.class]) {
        snapshot[@"bundleIdentifier"] = bundleIdentifier;
    }
    MFNormalLaunchAddScalarGetters(snapshot, application, @[
        @"isRunning", @"isForeground", @"processState", @"state"
    ]);
    id process = MFNormalLaunchObjectGetter(application, @"process");
    if (process != nil) {
        snapshot[@"process"] = MFNormalLaunchProcessSnapshot(process);
    }
    return [snapshot copy];
}

static NSDictionary<NSString *, id> *MFNormalLaunchViewGeometry(UIView *view) {
    if (view == nil) {
        return @{};
    }
    CALayer *presentationLayer = view.layer.presentationLayer;
    return @{
        @"class": NSStringFromClass(view.class),
        @"frame": NSStringFromCGRect(view.frame),
        @"bounds": NSStringFromCGRect(view.bounds),
        @"alpha": @(view.alpha),
        @"hidden": @(view.hidden),
        @"transform": NSStringFromCGAffineTransform(view.transform),
        @"layerClass": NSStringFromClass(view.layer.class),
        @"layerToken": MFNormalLaunchObjectToken(view.layer),
        @"layerSublayerCount": @(view.layer.sublayers.count),
        @"presentationFrame": presentationLayer == nil ? @"" :
            NSStringFromCGRect(presentationLayer.frame),
        @"presentationOpacity": presentationLayer == nil ? @(-1) :
            @(presentationLayer.opacity)
    };
}

static NSArray<NSDictionary<NSString *, id> *> *MFNormalLaunchWindowTopology(void) {
    UIWindowScene *windowScene = MFMainSpringBoardWindowScene();
    if (windowScene == nil) {
        return @[];
    }
    NSMutableArray<NSDictionary<NSString *, id> *> *windows =
        [NSMutableArray array];
    for (UIWindow *window in windowScene.windows) {
        if (windows.count >= 18) {
            break;
        }
        NSMutableArray<NSDictionary<NSString *, id> *> *subviews =
            [NSMutableArray array];
        for (UIView *subview in window.subviews) {
            if (subviews.count >= 8) {
                break;
            }
            [subviews addObject:MFNormalLaunchViewGeometry(subview)];
        }
        NSMutableDictionary<NSString *, id> *windowSnapshot =
            [MFNormalLaunchViewGeometry(window) mutableCopy];
        [windowSnapshot addEntriesFromDictionary:@{
            @"class": NSStringFromClass(window.class),
            @"level": @(window.windowLevel),
            @"hidden": @(window.hidden),
            @"key": @(window.isKeyWindow),
            @"rootControllerClass": window.rootViewController == nil ? @"" :
                NSStringFromClass(window.rootViewController.class),
            @"subviews": [subviews copy]
        }];
        [windows addObject:[windowSnapshot copy]];
    }
    return [windows copy];
}

@interface MFNormalAppLaunchObserver ()

@property (nonatomic, assign) BOOL started;
@property (nonatomic, copy, nullable) NSString *activeGeneration;
@property (nonatomic, strong, nullable) NSDate *startedAt;
@property (nonatomic, strong) NSMutableArray<NSDictionary<NSString *, id> *> *events;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSDictionary<NSString *, id> *> *lastSnapshots;
@property (nonatomic, assign) NSUInteger sampleCount;
@property (nonatomic, assign) NSTimeInterval maximumSampleDuration;
@property (nonatomic, assign) BOOL eventLimitReached;
@property (nonatomic, copy) NSString *managerClass;
@property (nonatomic, copy) NSString *managerToken;
@property (nonatomic, assign) NSUInteger externalSceneHandleCount;
@property (nonatomic, copy, nullable)
    NSArray<NSDictionary<NSString *, id> *> *lastWindowTopology;

- (void)beginObservation;

@end

static void MFNormalLaunchObservationCallback(
    __unused CFNotificationCenterRef center,
    __unused void *observer,
    __unused CFStringRef name,
    __unused const void *object,
    __unused CFDictionaryRef userInfo
) {
    dispatch_async(dispatch_get_main_queue(), ^{
        [[MFNormalAppLaunchObserver sharedObserver] beginObservation];
    });
}

@implementation MFNormalAppLaunchObserver

+ (instancetype)sharedObserver {
    static MFNormalAppLaunchObserver *observer;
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
    CFNotificationCenterAddObserver(
        CFNotificationCenterGetDarwinNotifyCenter(),
        NULL,
        MFNormalLaunchObservationCallback,
        MFNormalAppLaunchObservationRequestNotification,
        NULL,
        CFNotificationSuspensionBehaviorDeliverImmediately
    );
}

- (id)applicationForBundleIdentifier:(NSString *)bundleIdentifier {
    Class controllerClass = NSClassFromString(@"SBApplicationController");
    Method sharedMethod = class_getClassMethod(
        controllerClass, NSSelectorFromString(@"sharedInstance")
    );
    Method lookupMethod = class_getInstanceMethod(
        controllerClass,
        NSSelectorFromString(@"applicationWithBundleIdentifier:")
    );
    if (sharedMethod == NULL || lookupMethod == NULL ||
        method_getNumberOfArguments(sharedMethod) != 2 ||
        method_getNumberOfArguments(lookupMethod) != 3 ||
        !MFNormalLaunchMethodReturnsObject(sharedMethod) ||
        !MFNormalLaunchMethodReturnsObject(lookupMethod)) {
        return nil;
    }
    @try {
        id (*sendObject)(id, SEL) = (void *)objc_msgSend;
        id controller = sendObject(
            controllerClass, NSSelectorFromString(@"sharedInstance")
        );
        id (*sendObjectArgument)(id, SEL, id) = (void *)objc_msgSend;
        return sendObjectArgument(
            controller,
            NSSelectorFromString(@"applicationWithBundleIdentifier:"),
            bundleIdentifier
        );
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

- (id)mainDisplaySceneManager {
    Class coordinatorClass = NSClassFromString(@"SBSceneManagerCoordinator");
    Method method = class_getClassMethod(
        coordinatorClass, NSSelectorFromString(@"mainDisplaySceneManager")
    );
    if (method == NULL || method_getNumberOfArguments(method) != 2 ||
        !MFNormalLaunchMethodReturnsObject(method)) {
        return nil;
    }
    @try {
        id (*sendObject)(id, SEL) = (void *)objc_msgSend;
        return sendObject(
            coordinatorClass,
            NSSelectorFromString(@"mainDisplaySceneManager")
        );
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

- (NSDictionary<NSString *, id> *)snapshotForBundleIdentifier:
        (NSString *)bundleIdentifier
                                                    handles:(id)handles {
    id application = [self applicationForBundleIdentifier:bundleIdentifier];
    NSMutableArray<NSDictionary<NSString *, id> *> *scenes =
        [NSMutableArray array];
    NSString *scenePrefix = [NSString stringWithFormat:@"sceneID:%@-",
                                                       bundleIdentifier];
    if ([handles conformsToProtocol:@protocol(NSFastEnumeration)]) {
        for (id handle in handles) {
            id scene = MFNormalLaunchObjectGetter(handle, @"sceneIfExists");
            id identifier = MFNormalLaunchObjectGetter(scene, @"identifier");
            if ([identifier isKindOfClass:NSString.class] &&
                [identifier hasPrefix:scenePrefix]) {
                [scenes addObject:MFNormalLaunchSceneSnapshot(scene, handle)];
            }
        }
    }
    return @{
        @"bundleIdentifier": bundleIdentifier,
        @"application": MFNormalLaunchApplicationSnapshot(application),
        @"sceneCount": @(scenes.count),
        @"scenes": [scenes copy]
    };
}

- (void)appendEvent:(NSString *)event
              bundleIdentifier:(NSString *)bundleIdentifier
                      snapshot:(NSDictionary<NSString *, id> *)snapshot
               includeWindows:(BOOL)includeWindows {
    if (self.events.count >= MFNormalLaunchMaximumEvents) {
        self.eventLimitReached = YES;
        return;
    }
    NSMutableDictionary<NSString *, id> *entry = [@{
        @"event": event,
        @"capturedAt": [NSDate date],
        @"offsetSeconds": @(-[self.startedAt timeIntervalSinceNow]),
        @"bundleIdentifier": bundleIdentifier,
        @"snapshot": snapshot
    } mutableCopy];
    if (includeWindows) {
        entry[@"springBoardWindows"] = MFNormalLaunchWindowTopology();
    }
    [self.events addObject:[entry copy]];
}

- (void)persistReportWithStatus:(NSString *)status terminal:(BOOL)terminal {
    NSMutableDictionary<NSString *, id> *report = [@{
        @"schemaVersion": MFMeiFlowReportSchema,
        @"packageVersion": MFMeiFlowVersion,
        @"candidateIdentity": MFMeiFlowCandidateIdentity(),
        @"businessLogicBaseline": @"system-owner-scene-provider-and-same-scene-surface-handoff",
        @"observationIdentifier": self.activeGeneration ?: @"",
        @"status": status,
        @"startedAt": self.startedAt ?: [NSDate date],
        @"observationDurationSeconds": @(MFNormalLaunchObservationDuration),
        @"sampleIntervalSeconds": @(MFNormalLaunchSampleInterval),
        @"sampleCount": @(self.sampleCount),
        @"maximumSampleDurationSeconds": @(self.maximumSampleDuration),
        @"eventLimitReached": @(self.eventLimitReached),
        @"mainDisplaySceneManagerClass": self.managerClass ?: @"",
        @"mainDisplaySceneManagerToken": self.managerToken ?: @"",
        @"externalSceneHandleCount": @(self.externalSceneHandleCount),
        @"targetBundleIdentifiers": MFNormalLaunchTargetBundleIdentifiers(),
        @"events": [self.events copy] ?: @[],
        @"containsAppContent": @NO,
        @"containsNotificationContent": @NO,
        @"callsApplicationOpen": @NO,
        @"callsEntityInitializer": @NO,
        @"callsProcessLaunch": @NO,
        @"callsSceneFactory": @NO,
        @"callsSceneUpdate": @NO,
        @"callsSceneActivation": @NO,
        @"installsMethodHooks": @NO,
        @"capturesSystemUIAnimationGeometry": @YES,
        @"capturesSceneLayerIdentity": @YES,
        @"readOnlyGetters": @[
            @"+[SBApplicationController sharedInstance]",
            @"-[SBApplicationController applicationWithBundleIdentifier:]",
            @"+[SBSceneManagerCoordinator mainDisplaySceneManager]",
            @"-[SBMainDisplaySceneManager externalApplicationSceneHandles]"
        ],
        @"observationPolicy": @"read-only-state-change-polling"
    } mutableCopy];
    if (terminal) {
        report[@"finishedAt"] = [NSDate date];
        report[@"success"] = @YES;
    }
    NSDictionary<NSString *, id> *snapshot = [report copy];
    CFPreferencesSetAppValue(
        MFNormalLaunchReportKey,
        (__bridge CFPropertyListRef)snapshot,
        MFNormalLaunchPreferencesDomain
    );
    if (terminal) {
        CFPropertyListRef oldValue = CFPreferencesCopyAppValue(
            MFNormalLaunchReportHistoryKey,
            MFNormalLaunchPreferencesDomain
        );
        id bridgedValue = oldValue == NULL ? nil :
            CFBridgingRelease(oldValue);
        NSMutableArray *history = [NSMutableArray array];
        if ([bridgedValue isKindOfClass:NSArray.class]) {
            [history addObjectsFromArray:bridgedValue];
        }
        [history addObject:snapshot];
        while (history.count > 4) {
            [history removeObjectAtIndex:0];
        }
        CFPreferencesSetAppValue(
            MFNormalLaunchReportHistoryKey,
            (__bridge CFPropertyListRef)[history copy],
            MFNormalLaunchPreferencesDomain
        );
    }
    CFPreferencesAppSynchronize(MFNormalLaunchPreferencesDomain);
    if (terminal && ![snapshot writeToFile:MFNormalLaunchReportPath()
                                 atomically:YES]) {
        NSLog(@"[MeiFlow] normal-launch-observer stage=mirror-failed");
    }
}

- (void)sampleGeneration:(NSString *)generation {
    if (![self.activeGeneration isEqualToString:generation]) {
        return;
    }
    NSDate *sampleStartedAt = [NSDate date];
    id manager = [self mainDisplaySceneManager];
    id handles = MFNormalLaunchObjectGetter(
        manager, @"externalApplicationSceneHandles"
    );
    self.managerClass = MFNormalLaunchClassName(manager);
    self.managerToken = MFNormalLaunchObjectToken(manager);
    self.externalSceneHandleCount = [handles respondsToSelector:@selector(count)]
        ? [handles count] : 0;
    NSArray<NSDictionary<NSString *, id> *> *windowTopology =
        MFNormalLaunchWindowTopology();
    if (self.lastWindowTopology == nil ||
        ![self.lastWindowTopology isEqual:windowTopology]) {
        [self appendEvent:(self.lastWindowTopology == nil ?
             @"system-ui-baseline" : @"system-ui-animation-changed")
              bundleIdentifier:@"system-ui"
                      snapshot:@{ @"windows": windowTopology }
               includeWindows:NO];
        self.lastWindowTopology = windowTopology;
    }
    for (NSString *bundleIdentifier in
            MFNormalLaunchTargetBundleIdentifiers()) {
        NSDictionary<NSString *, id> *snapshot =
            [self snapshotForBundleIdentifier:bundleIdentifier
                                       handles:handles];
        NSDictionary<NSString *, id> *previous =
            self.lastSnapshots[bundleIdentifier];
        if (previous == nil || ![previous isEqual:snapshot]) {
            [self appendEvent:(previous == nil ? @"baseline" :
                              @"target-state-changed")
              bundleIdentifier:bundleIdentifier
                      snapshot:snapshot
               includeWindows:YES];
            self.lastSnapshots[bundleIdentifier] = snapshot;
        }
    }
    self.sampleCount += 1;
    if (self.sampleCount % 100 == 0) {
        [self persistReportWithStatus:@"observing" terminal:NO];
    }
    NSTimeInterval sampleDuration = -[sampleStartedAt timeIntervalSinceNow];
    self.maximumSampleDuration = MAX(self.maximumSampleDuration,
                                     sampleDuration);
    NSTimeInterval elapsed = -[self.startedAt timeIntervalSinceNow];
    if (elapsed >= MFNormalLaunchObservationDuration) {
        [self persistReportWithStatus:@"completed" terminal:YES];
        NSLog(@"[MeiFlow] normal-launch-observer stage=completed samples=%lu events=%lu maxSample=%.4f",
              (unsigned long)self.sampleCount,
              (unsigned long)self.events.count,
              self.maximumSampleDuration);
        self.activeGeneration = nil;
        return;
    }
    dispatch_after(dispatch_time(
        DISPATCH_TIME_NOW,
        (int64_t)(MFNormalLaunchSampleInterval * NSEC_PER_SEC)
    ), dispatch_get_main_queue(), ^{
        [self sampleGeneration:generation];
    });
}

- (void)beginObservation {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self beginObservation];
        });
        return;
    }
    self.activeGeneration = NSUUID.UUID.UUIDString;
    self.startedAt = [NSDate date];
    self.events = [NSMutableArray array];
    self.lastSnapshots = [NSMutableDictionary dictionary];
    self.sampleCount = 0;
    self.maximumSampleDuration = 0.0;
    self.eventLimitReached = NO;
    self.managerClass = @"";
    self.managerToken = @"";
    self.externalSceneHandleCount = 0;
    self.lastWindowTopology = nil;
    [self persistReportWithStatus:@"observing" terminal:NO];
    NSLog(@"[MeiFlow] normal-launch-observer stage=started duration=45 readOnly=yes");
    [self sampleGeneration:self.activeGeneration];
}

@end
