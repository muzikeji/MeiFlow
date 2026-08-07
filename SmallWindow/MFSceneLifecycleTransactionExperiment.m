#import "MFSceneLifecycleTransactionExperiment.h"

#import "MFSmallWindowSceneDiscovery.h"

#import <objc/message.h>
#import <objc/runtime.h>

static CFStringRef const MFSceneLifecycleTransactionPreferencesDomain =
    CFSTR("com.xcode.meiflow");
static CFStringRef const MFSceneLifecycleTransactionReportKey =
    CFSTR("SmallWindowSceneLifecycleTransactionReport");
static NSString *const MFSceneLifecycleTransactionBundleIdentifier =
    @"com.apple.Preferences";
static NSTimeInterval const MFSceneLifecycleBackgroundPollInterval = 0.10;
static NSUInteger const MFSceneLifecycleMaximumBackgroundPolls = 50;
static NSTimeInterval const MFSceneLifecycleSampleInterval = 0.25;
static NSUInteger const MFSceneLifecycleMaximumSamples = 32;

@interface MFSceneLifecycleTransactionExperiment ()

@property (nonatomic, copy, nullable) NSString *activeToken;
@property (nonatomic, strong, nullable) NSDate *startedAt;
@property (nonatomic, strong) NSMutableArray<NSDictionary<NSString *, id> *> *samples;
@property (nonatomic, copy) NSDictionary<NSString *, id> *runtimeABI;
@property (nonatomic, strong, nullable) id activeTransaction;
@property (nonatomic, strong, nullable) id rollbackTransaction;
@property (nonatomic, assign) BOOL originalForeground;
@property (nonatomic, assign) BOOL originalBackgrounded;
@property (nonatomic, assign) NSUInteger backgroundPollCount;

@end

static Method MFSceneLifecycleMethod(id target, NSString *selectorName) {
    return target == nil ? NULL : class_getInstanceMethod(
        [target class],
        NSSelectorFromString(selectorName)
    );
}

static NSString *MFSceneLifecycleMethodTypes(Class candidate,
                                             BOOL classMethod,
                                             NSString *selectorName) {
    if (candidate == Nil) {
        return @"";
    }
    Method method = classMethod ?
        class_getClassMethod(candidate, NSSelectorFromString(selectorName)) :
        class_getInstanceMethod(candidate, NSSelectorFromString(selectorName));
    const char *types = method == NULL ? NULL : method_getTypeEncoding(method);
    return types == NULL ? @"" : [NSString stringWithUTF8String:types];
}

static BOOL MFSceneLifecycleHasExactMethod(Class candidate,
                                           BOOL classMethod,
                                           NSString *selectorName,
                                           NSString *types) {
    return [MFSceneLifecycleMethodTypes(candidate, classMethod, selectorName)
        isEqualToString:types];
}

static id MFSceneLifecycleObjectGetter(id target, NSString *selectorName) {
    Method method = MFSceneLifecycleMethod(target, selectorName);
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

static BOOL MFSceneLifecycleBoolGetter(id target,
                                       NSString *selectorName,
                                       BOOL *value) {
    Method method = MFSceneLifecycleMethod(target, selectorName);
    if (method == NULL || method_getNumberOfArguments(method) != 2) {
        return NO;
    }
    char *returnType = method_copyReturnType(method);
    BOOL returnsBool = returnType != NULL && returnType[0] == 'B';
    free(returnType);
    if (!returnsBool) {
        return NO;
    }
    @try {
        BOOL (*sendBool)(id, SEL) = (void *)objc_msgSend;
        *value = sendBool(target, NSSelectorFromString(selectorName));
        return YES;
    } @catch (__unused NSException *exception) {
        return NO;
    }
}

static NSNumber *MFSceneLifecycleIntegerGetter(id target,
                                               NSString *selectorName) {
    Method method = MFSceneLifecycleMethod(target, selectorName);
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
        if (returnType[0] == 'q' || returnType[0] == 'l' || returnType[0] == 'i') {
            long long (*sendSigned)(id, SEL) = (void *)objc_msgSend;
            value = @(sendSigned(target, selector));
        } else if (returnType[0] == 'Q' || returnType[0] == 'L' ||
                   returnType[0] == 'I') {
            unsigned long long (*sendUnsigned)(id, SEL) = (void *)objc_msgSend;
            value = @(sendUnsigned(target, selector));
        }
    } @catch (__unused NSException *exception) {
        value = nil;
    }
    free(returnType);
    return value;
}

static id MFSceneLifecycleMutableCopy(id settings) {
    if (settings == nil || ![settings respondsToSelector:@selector(mutableCopy)]) {
        return nil;
    }
    @try {
        return [settings mutableCopy];
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

static BOOL MFSceneLifecycleSetBool(id target,
                                    NSString *selectorName,
                                    BOOL value) {
    if (!MFSceneLifecycleHasExactMethod([target class], NO, selectorName,
                                        @"v20@0:8B16")) {
        return NO;
    }
    @try {
        void (*sendBool)(id, SEL, BOOL) = (void *)objc_msgSend;
        sendBool(target, NSSelectorFromString(selectorName), value);
        return YES;
    } @catch (__unused NSException *exception) {
        return NO;
    }
}

static NSUInteger MFSceneLifecycleLayerCount(id scene) {
    id layerManager = MFSceneLifecycleObjectGetter(scene, @"layerManager");
    id layers = MFSceneLifecycleObjectGetter(layerManager, @"layers");
    if ([layers respondsToSelector:@selector(count)]) {
        return [layers count];
    }
    return 0;
}

static NSDictionary<NSString *, id> *MFSceneLifecycleSettingsSnapshot(id settings) {
    BOOL foreground = NO;
    BOOL backgrounded = NO;
    BOOL hasForeground = MFSceneLifecycleBoolGetter(settings, @"isForeground",
                                                     &foreground);
    BOOL hasBackgrounded = MFSceneLifecycleBoolGetter(settings, @"isBackgrounded",
                                                       &backgrounded);
    NSMutableDictionary<NSString *, id> *snapshot = [@{
        @"available": @(settings != nil),
        @"class": settings == nil ? @"" : NSStringFromClass([settings class])
    } mutableCopy];
    if (hasForeground) {
        snapshot[@"isForeground"] = @(foreground);
    }
    if (hasBackgrounded) {
        snapshot[@"isBackgrounded"] = @(backgrounded);
    }
    NSNumber *reasons = MFSceneLifecycleIntegerGetter(
        settings,
        @"currentDeactivationReasons"
    );
    if (reasons != nil) {
        snapshot[@"currentDeactivationReasons"] = reasons;
    }
    NSNumber *activityMode = MFSceneLifecycleIntegerGetter(settings,
                                                            @"activityMode");
    if (activityMode != nil) {
        snapshot[@"activityMode"] = activityMode;
    }
    return [snapshot copy];
}

static id MFSceneLifecycleTransitionContext(void) {
    Class contextClass = NSClassFromString(@"FBSSceneTransitionContext");
    if (!MFSceneLifecycleHasExactMethod(contextClass, YES, @"transitionContext",
                                        @"@16@0:8")) {
        return nil;
    }
    @try {
        id (*sendObject)(id, SEL) = (void *)objc_msgSend;
        return sendObject(contextClass, NSSelectorFromString(@"transitionContext"));
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

static id MFSceneLifecycleCreateTransaction(id scene, id settings) {
    Class transactionClass = NSClassFromString(@"FBUpdateSceneTransaction");
    NSString *initializer = @"initWithSceneToUpdate:newSettings:transitionContext:";
    if (!MFSceneLifecycleHasExactMethod(transactionClass, NO, initializer,
                                        @"@40@0:8@16@24@32") ||
        !MFSceneLifecycleHasExactMethod(transactionClass, NO, @"begin",
                                        @"v16@0:8")) {
        return nil;
    }
    id context = MFSceneLifecycleTransitionContext();
    if (context == nil) {
        return nil;
    }
    @try {
        id (*sendInitializer)(id, SEL, id, id, id) = (void *)objc_msgSend;
        id transaction = sendInitializer(
            [transactionClass alloc],
            NSSelectorFromString(initializer),
            scene,
            settings,
            context
        );
        if (transaction != nil &&
            MFSceneLifecycleHasExactMethod([transaction class], NO,
                                           @"setWaitsForSceneCommit:",
                                           @"v20@0:8B16")) {
            void (*sendBool)(id, SEL, BOOL) = (void *)objc_msgSend;
            sendBool(transaction,
                     NSSelectorFromString(@"setWaitsForSceneCommit:"),
                     YES);
        }
        return transaction;
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

static BOOL MFSceneLifecycleBeginTransaction(id transaction) {
    if (transaction == nil ||
        !MFSceneLifecycleHasExactMethod([transaction class], NO, @"begin",
                                        @"v16@0:8")) {
        return NO;
    }
    @try {
        void (*sendVoid)(id, SEL) = (void *)objc_msgSend;
        sendVoid(transaction, NSSelectorFromString(@"begin"));
        return YES;
    } @catch (__unused NSException *exception) {
        return NO;
    }
}

@implementation MFSceneLifecycleTransactionExperiment

+ (instancetype)sharedExperiment {
    static MFSceneLifecycleTransactionExperiment *experiment;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        experiment = [self new];
    });
    return experiment;
}

- (instancetype)init {
    self = [super init];
    if (self != nil) {
        _samples = [NSMutableArray array];
        _runtimeABI = @{};
    }
    return self;
}

- (NSDictionary<NSString *, id> *)runtimeABIForSettings:(id)settings
                                         mutableSettings:(id)mutableSettings {
    Class transactionClass = NSClassFromString(@"FBUpdateSceneTransaction");
    Class contextClass = NSClassFromString(@"FBSSceneTransitionContext");
    Class mutableClass = mutableSettings == nil ? Nil : [mutableSettings class];
    NSDictionary<NSString *, id> *detachedCopyBefore =
        MFSceneLifecycleSettingsSnapshot(mutableSettings);
    BOOL setForegroundFalse = MFSceneLifecycleSetBool(
        mutableSettings, @"setForeground:", NO
    );
    NSDictionary<NSString *, id> *detachedCopyAfterForegroundFalse =
        MFSceneLifecycleSettingsSnapshot(mutableSettings);
    BOOL setForegroundTrue = MFSceneLifecycleSetBool(
        mutableSettings, @"setForeground:", YES
    );
    NSDictionary<NSString *, id> *detachedCopyAfterForegroundTrue =
        MFSceneLifecycleSettingsSnapshot(mutableSettings);
    BOOL backgroundedDerivedFromForeground =
        setForegroundFalse && setForegroundTrue &&
        [detachedCopyAfterForegroundFalse[@"isForeground"] isEqual:@NO] &&
        [detachedCopyAfterForegroundFalse[@"isBackgrounded"] isEqual:@YES] &&
        [detachedCopyAfterForegroundTrue[@"isForeground"] isEqual:@YES] &&
        [detachedCopyAfterForegroundTrue[@"isBackgrounded"] isEqual:@NO];
    return @{
        @"settingsClass": settings == nil ? @"" : NSStringFromClass([settings class]),
        @"mutableSettingsClass": mutableClass == Nil ? @"" : NSStringFromClass(mutableClass),
        @"mutableCopyCreated": @(mutableSettings != nil),
        @"detachedCopyProbeOnly": @YES,
        @"detachedCopyBefore": detachedCopyBefore,
        @"detachedCopyAfterForegroundFalse": detachedCopyAfterForegroundFalse,
        @"detachedCopyAfterForegroundTrue": detachedCopyAfterForegroundTrue,
        @"backgroundedDerivedFromForeground": @(backgroundedDerivedFromForeground),
        @"setForegroundTypes": MFSceneLifecycleMethodTypes(
            mutableClass, NO, @"setForeground:"
        ),
        @"setBackgroundedTypes": MFSceneLifecycleMethodTypes(
            mutableClass, NO, @"setBackgrounded:"
        ),
        @"isForegroundTypes": MFSceneLifecycleMethodTypes(
            [settings class], NO, @"isForeground"
        ),
        @"isBackgroundedTypes": MFSceneLifecycleMethodTypes(
            [settings class], NO, @"isBackgrounded"
        ),
        @"currentDeactivationReasonsTypes": MFSceneLifecycleMethodTypes(
            [settings class], NO, @"currentDeactivationReasons"
        ),
        @"transactionInitializerTypes": MFSceneLifecycleMethodTypes(
            transactionClass, NO,
            @"initWithSceneToUpdate:newSettings:transitionContext:"
        ),
        @"transactionBeginTypes": MFSceneLifecycleMethodTypes(
            transactionClass, NO, @"begin"
        ),
        @"transitionContextTypes": MFSceneLifecycleMethodTypes(
            contextClass, YES, @"transitionContext"
        )
    };
}

- (BOOL)runtimeABIIsSafe {
    return [self.runtimeABI[@"mutableCopyCreated"] boolValue] &&
        [self.runtimeABI[@"backgroundedDerivedFromForeground"] boolValue] &&
        [self.runtimeABI[@"setForegroundTypes"] isEqualToString:@"v20@0:8B16"] &&
        [self.runtimeABI[@"isForegroundTypes"] isEqualToString:@"B16@0:8"] &&
        [self.runtimeABI[@"isBackgroundedTypes"] isEqualToString:@"B16@0:8"] &&
        [self.runtimeABI[@"transactionInitializerTypes"]
            isEqualToString:@"@40@0:8@16@24@32"] &&
        [self.runtimeABI[@"transactionBeginTypes"] isEqualToString:@"v16@0:8"] &&
        [self.runtimeABI[@"transitionContextTypes"] isEqualToString:@"@16@0:8"];
}

- (void)startSettingsSceneExperiment {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self startSettingsSceneExperiment];
        });
        return;
    }
    if (self.activeToken != nil) {
        NSLog(@"[MeiFlow] small-window scene-transaction stage=busy");
        return;
    }

    id scene = [MFSmallWindowSceneDiscovery
        sceneForBundleIdentifier:MFSceneLifecycleTransactionBundleIdentifier
                 requiringLayers:NO];
    id settings = MFSceneLifecycleObjectGetter(scene, @"settings");
    id mutableSettings = MFSceneLifecycleMutableCopy(settings);
    self.runtimeABI = [self runtimeABIForSettings:settings
                                  mutableSettings:mutableSettings];
    self.activeToken = NSUUID.UUID.UUIDString;
    self.startedAt = [NSDate date];
    self.backgroundPollCount = 0;
    [self.samples removeAllObjects];
    if (scene == nil || settings == nil || ![self runtimeABIIsSafe]) {
        [self persistWithStatus:@"abi-rejected" success:NO error:@"required-abi-unavailable"];
        [self finish];
        return;
    }

    [self persistWithStatus:@"waiting-for-background" success:NO error:@""];
    NSLog(@"[MeiFlow] small-window scene-transaction stage=waiting-for-background token=%@",
          self.activeToken);
    [self waitForBackgroundWithToken:self.activeToken pollIndex:0];
}

- (void)waitForBackgroundWithToken:(NSString *)token
                         pollIndex:(NSUInteger)pollIndex {
    if (![self.activeToken isEqualToString:token]) {
        return;
    }
    id scene = [MFSmallWindowSceneDiscovery
        sceneForBundleIdentifier:MFSceneLifecycleTransactionBundleIdentifier
                 requiringLayers:NO];
    id settings = MFSceneLifecycleObjectGetter(scene, @"settings");
    BOOL foreground = YES;
    BOOL backgrounded = NO;
    BOOL hasForeground = MFSceneLifecycleBoolGetter(settings, @"isForeground",
                                                     &foreground);
    BOOL hasBackgrounded = MFSceneLifecycleBoolGetter(settings, @"isBackgrounded",
                                                       &backgrounded);
    self.backgroundPollCount = pollIndex + 1;
    if (scene != nil && hasForeground && hasBackgrounded &&
        !foreground && backgrounded) {
        [self submitForegroundTransactionForScene:scene settings:settings token:token];
        return;
    }
    if (pollIndex + 1 >= MFSceneLifecycleMaximumBackgroundPolls) {
        [self persistWithStatus:@"background-gate-timeout"
                        success:NO
                          error:@"settings-scene-did-not-background"];
        [self finish];
        return;
    }
    dispatch_after(dispatch_time(
        DISPATCH_TIME_NOW,
        (int64_t)(MFSceneLifecycleBackgroundPollInterval * NSEC_PER_SEC)
    ), dispatch_get_main_queue(), ^{
        [self waitForBackgroundWithToken:token pollIndex:pollIndex + 1];
    });
}

- (void)submitForegroundTransactionForScene:(id)scene
                                    settings:(id)settings
                                       token:(NSString *)token {
    self.originalForeground = NO;
    self.originalBackgrounded = YES;
    if (!MFSceneLifecycleBoolGetter(settings, @"isForeground",
                                    &_originalForeground) ||
        !MFSceneLifecycleBoolGetter(settings, @"isBackgrounded",
                                    &_originalBackgrounded)) {
        [self persistWithStatus:@"foreground-prepare-failed"
                        success:NO
                          error:@"unable-to-capture-original-state"];
        [self finish];
        return;
    }

    id updatedSettings = MFSceneLifecycleMutableCopy(settings);
    BOOL changedForeground = MFSceneLifecycleSetBool(
        updatedSettings, @"setForeground:", YES
    );
    NSDictionary<NSString *, id> *updatedSnapshot =
        MFSceneLifecycleSettingsSnapshot(updatedSettings);
    BOOL derivedStateReady =
        [updatedSnapshot[@"isForeground"] isEqual:@YES] &&
        [updatedSnapshot[@"isBackgrounded"] isEqual:@NO];
    if (!changedForeground || !derivedStateReady) {
        [self persistWithStatus:@"foreground-prepare-failed"
                        success:NO
                          error:@"settings-mutation-rejected"];
        [self finish];
        return;
    }

    self.activeTransaction = MFSceneLifecycleCreateTransaction(scene,
                                                                updatedSettings);
    if (!MFSceneLifecycleBeginTransaction(self.activeTransaction)) {
        [self persistWithStatus:@"foreground-submit-failed"
                        success:NO
                          error:@"transaction-begin-rejected"];
        [self finish];
        return;
    }
    [self persistWithStatus:@"foreground-submitted" success:NO error:@""];
    NSLog(@"[MeiFlow] small-window scene-transaction stage=foreground-submitted polls=%lu layers=%lu",
          (unsigned long)self.backgroundPollCount,
          (unsigned long)MFSceneLifecycleLayerCount(scene));
    [self captureSampleAtIndex:0 token:token];
}

- (NSDictionary<NSString *, id> *)currentSampleAtIndex:(NSUInteger)index {
    id scene = [MFSmallWindowSceneDiscovery
        sceneForBundleIdentifier:MFSceneLifecycleTransactionBundleIdentifier
                 requiringLayers:NO];
    id settings = MFSceneLifecycleObjectGetter(scene, @"settings");
    id clientProcess = MFSceneLifecycleObjectGetter(scene, @"clientProcess");
    NSMutableDictionary<NSString *, id> *sample = [@{
        @"index": @(index),
        @"capturedAt": [NSDate date],
        @"offsetSeconds": self.startedAt == nil ? @0 :
            @(-[self.startedAt timeIntervalSinceNow]),
        @"sceneAvailable": @(scene != nil),
        @"sceneClass": scene == nil ? @"" : NSStringFromClass([scene class]),
        @"settings": MFSceneLifecycleSettingsSnapshot(settings),
        @"layerCount": @(MFSceneLifecycleLayerCount(scene))
    } mutableCopy];
    NSNumber *contentState = MFSceneLifecycleIntegerGetter(scene, @"contentState");
    if (contentState != nil) {
        sample[@"contentState"] = contentState;
    }
    NSNumber *pid = MFSceneLifecycleIntegerGetter(clientProcess, @"pid");
    if (pid != nil) {
        sample[@"clientPID"] = pid;
    }
    id identifier = MFSceneLifecycleObjectGetter(scene, @"identifier");
    if ([identifier isKindOfClass:NSString.class]) {
        sample[@"sceneIdentifier"] = identifier;
    }
    return [sample copy];
}

- (void)captureSampleAtIndex:(NSUInteger)index token:(NSString *)token {
    if (![self.activeToken isEqualToString:token]) {
        return;
    }
    NSDictionary<NSString *, id> *sample = [self currentSampleAtIndex:index];
    [self.samples addObject:sample];
    BOOL completed = index + 1 >= MFSceneLifecycleMaximumSamples;
    if (completed || index == 0 || ((index + 1) % 8 == 0)) {
        [self persistWithStatus:completed ? @"rolling-back" : @"sampling"
                        success:NO
                          error:@""];
    }
    if (index % 4 == 0 || completed) {
        NSLog(@"[MeiFlow] small-window scene-transaction stage=%@ sample=%lu foreground=%@ backgrounded=%@ layers=%@",
              completed ? @"rolling-back" : @"sampling",
              (unsigned long)index,
              sample[@"settings"][@"isForeground"] ?: @"?",
              sample[@"settings"][@"isBackgrounded"] ?: @"?",
              sample[@"layerCount"] ?: @0);
    }
    if (completed) {
        [self submitRollbackWithToken:token];
        return;
    }
    dispatch_after(dispatch_time(
        DISPATCH_TIME_NOW,
        (int64_t)(MFSceneLifecycleSampleInterval * NSEC_PER_SEC)
    ), dispatch_get_main_queue(), ^{
        [self captureSampleAtIndex:index + 1 token:token];
    });
}

- (void)submitRollbackWithToken:(NSString *)token {
    if (![self.activeToken isEqualToString:token]) {
        return;
    }
    id scene = [MFSmallWindowSceneDiscovery
        sceneForBundleIdentifier:MFSceneLifecycleTransactionBundleIdentifier
                 requiringLayers:NO];
    id settings = MFSceneLifecycleObjectGetter(scene, @"settings");
    id rollbackSettings = MFSceneLifecycleMutableCopy(settings);
    BOOL changedForeground = MFSceneLifecycleSetBool(
        rollbackSettings, @"setForeground:", self.originalForeground
    );
    NSDictionary<NSString *, id> *rollbackSnapshot =
        MFSceneLifecycleSettingsSnapshot(rollbackSettings);
    BOOL derivedStateReady =
        [rollbackSnapshot[@"isForeground"] isEqual:@(self.originalForeground)] &&
        [rollbackSnapshot[@"isBackgrounded"] isEqual:@(self.originalBackgrounded)];
    if (scene == nil || !changedForeground || !derivedStateReady) {
        [self persistWithStatus:@"rollback-failed"
                        success:NO
                          error:@"rollback-settings-unavailable"];
        [self finish];
        return;
    }
    self.rollbackTransaction = MFSceneLifecycleCreateTransaction(scene,
                                                                  rollbackSettings);
    if (!MFSceneLifecycleBeginTransaction(self.rollbackTransaction)) {
        [self persistWithStatus:@"rollback-failed"
                        success:NO
                          error:@"rollback-transaction-begin-rejected"];
        [self finish];
        return;
    }
    [self persistWithStatus:@"rollback-submitted" success:NO error:@""];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                 (int64_t)(0.75 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        if (![self.activeToken isEqualToString:token]) {
            return;
        }
        [self.samples addObject:[self currentSampleAtIndex:self.samples.count]];
        [self persistWithStatus:@"completed" success:YES error:@""];
        NSLog(@"[MeiFlow] small-window scene-transaction stage=completed samples=%lu",
              (unsigned long)self.samples.count);
        [self finish];
    });
}

- (void)persistWithStatus:(NSString *)status
                  success:(BOOL)success
                    error:(NSString *)error {
    NSDictionary<NSString *, id> *report = @{
        @"capturedAt": [NSDate date],
        @"processIdentifier": @(NSProcessInfo.processInfo.processIdentifier),
        @"operatingSystem": NSProcessInfo.processInfo.operatingSystemVersionString,
        @"status": status,
        @"success": @(success),
        @"error": error ?: @"",
        @"bundleIdentifier": MFSceneLifecycleTransactionBundleIdentifier,
        @"experimentMode": @"existing-scene-bounded-foreground-transaction",
        @"backgroundGate": @"isBackgrounded=true-and-isForeground=false",
        @"backgroundPollIntervalSeconds": @(MFSceneLifecycleBackgroundPollInterval),
        @"maximumBackgroundPolls": @(MFSceneLifecycleMaximumBackgroundPolls),
        @"backgroundPollCount": @(self.backgroundPollCount),
        @"sampleIntervalSeconds": @(MFSceneLifecycleSampleInterval),
        @"maximumSamples": @(MFSceneLifecycleMaximumSamples),
        @"sampleCount": @(self.samples.count),
        @"mutationPolicy": @"foreground-bit-only-backgrounded-derived",
        @"backgroundedDerivedFromForeground":
            self.runtimeABI[@"backgroundedDerivedFromForeground"] ?: @NO,
        @"preservesDeactivationReasons": @YES,
        @"createsScene": @NO,
        @"createsWindow": @NO,
        @"createsHostView": @NO,
        @"changesGeometry": @NO,
        @"changesOrientation": @NO,
        @"acquiresRawRunningBoardAssertion": @NO,
        @"automaticRollback": @YES,
        @"runtimeABI": self.runtimeABI ?: @{},
        @"samples": [self.samples copy]
    };
    CFPreferencesSetAppValue(
        MFSceneLifecycleTransactionReportKey,
        (__bridge CFPropertyListRef)report,
        MFSceneLifecycleTransactionPreferencesDomain
    );
    CFPreferencesAppSynchronize(MFSceneLifecycleTransactionPreferencesDomain);
}

- (void)finish {
    self.activeToken = nil;
    self.startedAt = nil;
    self.activeTransaction = nil;
    self.rollbackTransaction = nil;
}

@end
