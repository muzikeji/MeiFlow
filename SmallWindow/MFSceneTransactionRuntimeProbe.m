#import "MFSceneTransactionRuntimeProbe.h"

#import "MFSmallWindowSceneDiscovery.h"

#import <objc/message.h>
#import <objc/runtime.h>

static CFStringRef const MFTransactionPreferencesDomain =
    CFSTR("com.xcode.meiflow");
static CFStringRef const MFTransactionReportKey =
    CFSTR("SmallWindowSceneTransactionReport");
static NSString *const MFTransactionProbeBundleIdentifier =
    @"com.apple.Preferences";

static NSDictionary<NSString *, id> *MFTransactionMethodSnapshot(
    Class candidate,
    BOOL classMethod,
    NSArray<NSString *> *selectorNames
) {
    NSMutableDictionary<NSString *, id> *snapshot = [NSMutableDictionary dictionary];
    for (NSString *selectorName in selectorNames) {
        SEL selector = NSSelectorFromString(selectorName);
        Method method = candidate == Nil ? NULL :
            (classMethod ? class_getClassMethod(candidate, selector) :
                           class_getInstanceMethod(candidate, selector));
        const char *types = method == NULL ? NULL : method_getTypeEncoding(method);
        snapshot[selectorName] = @{
            @"available": @(method != NULL),
            @"types": types == NULL ? @"" : [NSString stringWithUTF8String:types]
        };
    }
    return [snapshot copy];
}

static NSDictionary<NSString *, id> *MFTransactionClassSnapshot(
    NSString *className,
    NSArray<NSString *> *classSelectors,
    NSArray<NSString *> *instanceSelectors
) {
    Class candidate = NSClassFromString(className);
    return @{
        @"available": @(candidate != Nil),
        @"classSelectors": MFTransactionMethodSnapshot(candidate, YES, classSelectors),
        @"instanceSelectors": MFTransactionMethodSnapshot(candidate, NO, instanceSelectors)
    };
}

static Method MFTransactionMethod(id target, NSString *selectorName) {
    return target == nil ? NULL : class_getInstanceMethod(
        [target class],
        NSSelectorFromString(selectorName)
    );
}

static id MFTransactionObjectGetter(id target, NSString *selectorName) {
    Method method = MFTransactionMethod(target, selectorName);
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

static NSDictionary<NSString *, id> *MFTransactionObjectSnapshot(
    id target,
    NSArray<NSString *> *getterNames
) {
    if (target == nil) {
        return @{@"available": @NO, @"class": @"", @"getters": @{}};
    }
    NSMutableDictionary<NSString *, id> *getters = [NSMutableDictionary dictionary];
    for (NSString *getterName in getterNames) {
        Method method = MFTransactionMethod(target, getterName);
        const char *types = method == NULL ? NULL : method_getTypeEncoding(method);
        NSMutableDictionary<NSString *, id> *entry = [@{
            @"available": @(method != NULL),
            @"types": types == NULL ? @"" : [NSString stringWithUTF8String:types]
        } mutableCopy];
        id value = MFTransactionObjectGetter(target, getterName);
        if (value != nil) {
            entry[@"valueClass"] = NSStringFromClass([value class]);
            if ([value isKindOfClass:NSString.class] ||
                [value isKindOfClass:NSNumber.class]) {
                entry[@"value"] = value;
            }
        }
        getters[getterName] = [entry copy];
    }
    return @{
        @"available": @YES,
        @"class": NSStringFromClass([target class]),
        @"getters": [getters copy]
    };
}

static id MFTransactionSharedObject(NSString *className,
                                    NSString *selectorName) {
    Class candidate = NSClassFromString(className);
    Method method = candidate == Nil ? NULL : class_getClassMethod(
        candidate,
        NSSelectorFromString(selectorName)
    );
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
        return sendObject(candidate, NSSelectorFromString(selectorName));
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

static id MFTransactionApplication(void) {
    id controller = MFTransactionSharedObject(@"SBApplicationController",
                                               @"sharedInstance");
    Method method = MFTransactionMethod(controller,
                                         @"applicationWithBundleIdentifier:");
    if (method == NULL || method_getNumberOfArguments(method) != 3) {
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
        id (*sendObject)(id, SEL, id) = (void *)objc_msgSend;
        return sendObject(controller,
                          NSSelectorFromString(@"applicationWithBundleIdentifier:"),
                          MFTransactionProbeBundleIdentifier);
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

@implementation MFSceneTransactionRuntimeProbe

+ (void)captureSettingsSceneTransactionSurface {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self captureSettingsSceneTransactionSurface];
        });
        return;
    }

    id workspace = MFTransactionSharedObject(@"SBMainWorkspace", @"sharedInstance");
    id sceneManager = MFTransactionObjectGetter(workspace, @"sceneManager");
    if (sceneManager == nil) {
        sceneManager = MFTransactionSharedObject(@"FBSceneManager", @"sharedInstance");
    }
    id scene = [MFSmallWindowSceneDiscovery
        sceneForBundleIdentifier:MFTransactionProbeBundleIdentifier
                 requiringLayers:NO];
    id application = MFTransactionApplication();
    id settings = MFTransactionObjectGetter(scene, @"settings");
    id mutableSettings = MFTransactionObjectGetter(scene, @"mutableSettings");
    id clientProcess = MFTransactionObjectGetter(scene, @"clientProcess");
    id layerManager = MFTransactionObjectGetter(scene, @"layerManager");

    NSDictionary<NSString *, id> *classes = @{
        @"FBSceneManager": MFTransactionClassSnapshot(@"FBSceneManager",
            @[@"sharedInstance", @"synchronizeChanges:"],
            @[@"createSceneWithDefinition:", @"createSceneWithDefinition:initialParameters:",
              @"destroyScene:withTransitionContext:", @"sceneWithIdentifier:",
              @"addObserver:", @"removeObserver:"]),
        @"FBUpdateSceneTransaction": MFTransactionClassSnapshot(@"FBUpdateSceneTransaction", @[],
            @[@"initWithSceneDefinition:parameters:transitionContext:",
              @"initWithSceneIdentifier:process:parameters:transitionContext:",
              @"initWithSceneToUpdate:newSettings:transitionContext:", @"begin", @"scene",
              @"sceneIdentifier", @"destroyed", @"waitsForSceneCommit",
              @"setWaitsForSceneCommit:", @"addObserver:", @"removeObserver:"]),
        @"FBSMutableSceneDefinition": MFTransactionClassSnapshot(@"FBSMutableSceneDefinition", @[],
            @[@"setIdentity:", @"setClientIdentity:", @"setSpecification:", @"identity",
              @"clientIdentity", @"specification"]),
        @"FBSSceneIdentity": MFTransactionClassSnapshot(@"FBSSceneIdentity",
            @[@"identityForProcessIdentity:"], @[]),
        @"FBSSceneClientIdentity": MFTransactionClassSnapshot(@"FBSSceneClientIdentity",
            @[@"identityForProcessIdentity:"], @[]),
        @"FBSSceneParameters": MFTransactionClassSnapshot(@"FBSSceneParameters",
            @[@"parametersForSpecification:"],
            @[@"initWithSpecification:", @"settings", @"setSettings:", @"clientSettings",
              @"setClientSettings:", @"updateSettingsWithBlock:"]),
        @"FBSSceneTransitionContext": MFTransactionClassSnapshot(@"FBSSceneTransitionContext",
            @[@"transitionContext"], @[@"init"]),
        @"UIApplicationSceneSpecification": MFTransactionClassSnapshot(@"UIApplicationSceneSpecification",
            @[@"specification"], @[]),
        @"FBApplicationProcessLaunchTransaction": MFTransactionClassSnapshot(
            @"FBApplicationProcessLaunchTransaction", @[],
            @[@"initWithApplication:generatingNewPrimarySceneIfRequired:sceneHandleProvider:displayIdentity:",
              @"begin", @"addObserver:"]),
        @"SBDeviceApplicationSceneEntity": MFTransactionClassSnapshot(@"SBDeviceApplicationSceneEntity", @[],
            @[@"initWithApplicationForMainDisplay:", @"scene", @"sceneHandle",
              @"newSceneViewWithReferenceSize:contentOrientation:containerOrientation:hostRequester:"]),
        @"SBSceneManagerCoordinator": MFTransactionClassSnapshot(@"SBSceneManagerCoordinator",
            @[@"sharedInstance"], @[@"sceneManager", @"createPresenterWithIdentifier:",
                                     @"amendSceneSettings:forScene:"]),
        @"SBTransientOverlayWindow": MFTransactionClassSnapshot(@"SBTransientOverlayWindow", @[],
            @[@"initWithWindowScene:", @"initWithWindowScene:role:debugName:"]),
        @"FBScene": MFTransactionClassSnapshot(@"FBScene", @[],
            @[@"settings", @"mutableSettings", @"clientProcess", @"layerManager",
              @"updateSettings:withTransitionContext:",
              @"updateSettings:withTransitionContext:completion:",
              @"activateWithTransitionContext:", @"activateWithTransitionContext:completion:",
              @"deactivateWithTransitionContext:"])
    };

    NSDictionary<NSString *, id> *objects = @{
        @"workspace": MFTransactionObjectSnapshot(workspace, @[@"sceneManager", @"mainWindowScene"]),
        @"sceneManager": MFTransactionObjectSnapshot(sceneManager, @[@"delegate"]),
        @"application": MFTransactionObjectSnapshot(application,
            @[@"mainScene", @"mainSceneEntity", @"processState", @"bundleIdentifier",
              @"processIdentifier"]),
        @"scene": MFTransactionObjectSnapshot(scene,
            @[@"identifier", @"settings", @"mutableSettings", @"clientProcess", @"layerManager"]),
        @"settings": MFTransactionObjectSnapshot(settings,
            @[@"displayConfiguration", @"sceneIdentityToken"]),
        @"mutableSettings": MFTransactionObjectSnapshot(mutableSettings,
            @[@"displayConfiguration", @"sceneIdentityToken"]),
        @"clientProcess": MFTransactionObjectSnapshot(clientProcess,
            @[@"bundleIdentifier", @"pid", @"processIdentity"]),
        @"layerManager": MFTransactionObjectSnapshot(layerManager, @[@"layers", @"scene"])
    };

    NSDictionary<NSString *, id> *report = @{
        @"capturedAt": [NSDate date],
        @"generation": NSUUID.UUID.UUIDString,
        @"packageVersion": @"0.6.3",
        @"reportSchemaVersion": @2,
        @"trigger": @"settings-button",
        @"processIdentifier": @(NSProcessInfo.processInfo.processIdentifier),
        @"operatingSystem": NSProcessInfo.processInfo.operatingSystemVersionString,
        @"status": @"completed", @"success": @YES,
        @"probeMode": @"read-only-scene-workspace-transaction-surface",
        @"referenceBoundary": @"TrollOpen-1.3.7-system-symbols-only",
        @"bundleIdentifier": MFTransactionProbeBundleIdentifier,
        @"mutationPolicy": @"none", @"createsScene": @NO,
        @"updatesSceneSettings": @NO, @"createsTransaction": @NO,
        @"createsWindow": @NO, @"acquiresAssertion": @NO,
        @"classes": classes, @"objects": objects
    };
    CFPreferencesSetAppValue(MFTransactionReportKey,
                             (__bridge CFPropertyListRef)report,
                             MFTransactionPreferencesDomain);
    Boolean synchronized = CFPreferencesAppSynchronize(MFTransactionPreferencesDomain);
    NSLog(@"[MeiFlow] small-window transaction-probe stage=completed mode=read-only scene=%@ sceneManager=%@ persisted=%@",
          objects[@"scene"][@"class"], objects[@"sceneManager"][@"class"],
          synchronized ? @"yes" : @"no");
}

@end
