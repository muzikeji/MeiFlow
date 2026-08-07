#import "MFSceneWorkspaceOwnershipProbe.h"

#import "MFSmallWindowSceneDiscovery.h"

#import <objc/message.h>
#import <objc/runtime.h>

static CFStringRef const MFModernScenePreferencesDomain =
    CFSTR("com.xcode.meiflow");
static CFStringRef const MFModernSceneReportKey =
    CFSTR("SmallWindowSceneWorkspaceOwnershipReport");
static NSString *const MFModernScenePackageVersion = @"0.7.3";
static NSString *const MFModernSceneBundleIdentifier = @"com.apple.Preferences";

static Method MFModernMethod(id target, NSString *selectorName) {
    return target == nil ? NULL : class_getInstanceMethod(
        [target class],
        NSSelectorFromString(selectorName)
    );
}

static NSDictionary<NSString *, id> *MFModernMethodSnapshot(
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

static NSDictionary<NSString *, id> *MFModernClassSnapshot(
    NSString *className,
    NSArray<NSString *> *classSelectors,
    NSArray<NSString *> *instanceSelectors
) {
    Class candidate = NSClassFromString(className);
    return @{
        @"available": @(candidate != Nil),
        @"classSelectors": MFModernMethodSnapshot(candidate, YES, classSelectors),
        @"instanceSelectors": MFModernMethodSnapshot(candidate, NO, instanceSelectors)
    };
}

static id MFModernObjectGetter(id target, NSString *selectorName) {
    Method method = MFModernMethod(target, selectorName);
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

static NSDictionary<NSString *, id> *MFModernScalarGetterSnapshot(
    id target,
    NSString *selectorName
) {
    Method method = MFModernMethod(target, selectorName);
    const char *types = method == NULL ? NULL : method_getTypeEncoding(method);
    NSMutableDictionary<NSString *, id> *entry = [@{
        @"available": @(method != NULL),
        @"types": types == NULL ? @"" : [NSString stringWithUTF8String:types]
    } mutableCopy];
    if (method == NULL || method_getNumberOfArguments(method) != 2) {
        return [entry copy];
    }

    char *returnType = method_copyReturnType(method);
    if (returnType == NULL) {
        return [entry copy];
    }
    @try {
        SEL selector = NSSelectorFromString(selectorName);
        switch (returnType[0]) {
            case 'B': {
                BOOL (*sendValue)(id, SEL) = (void *)objc_msgSend;
                entry[@"value"] = @(sendValue(target, selector));
                break;
            }
            case 'c': {
                signed char (*sendValue)(id, SEL) = (void *)objc_msgSend;
                entry[@"value"] = @(sendValue(target, selector));
                break;
            }
            case 'C': {
                unsigned char (*sendValue)(id, SEL) = (void *)objc_msgSend;
                entry[@"value"] = @(sendValue(target, selector));
                break;
            }
            case 'i': {
                int (*sendValue)(id, SEL) = (void *)objc_msgSend;
                entry[@"value"] = @(sendValue(target, selector));
                break;
            }
            case 'I': {
                unsigned int (*sendValue)(id, SEL) = (void *)objc_msgSend;
                entry[@"value"] = @(sendValue(target, selector));
                break;
            }
            case 'q': {
                long long (*sendValue)(id, SEL) = (void *)objc_msgSend;
                entry[@"value"] = @(sendValue(target, selector));
                break;
            }
            case 'Q': {
                unsigned long long (*sendValue)(id, SEL) = (void *)objc_msgSend;
                entry[@"value"] = @(sendValue(target, selector));
                break;
            }
            default:
                break;
        }
    } @catch (__unused NSException *exception) {
        entry[@"readFailed"] = @YES;
    }
    free(returnType);
    return [entry copy];
}

static NSDictionary<NSString *, id> *MFModernObjectSnapshot(
    id target,
    NSArray<NSString *> *objectGetterNames,
    NSArray<NSString *> *scalarGetterNames
) {
    if (target == nil) {
        return @{ @"available": @NO, @"class": @"", @"getters": @{} };
    }
    NSMutableDictionary<NSString *, id> *getters = [NSMutableDictionary dictionary];
    for (NSString *getterName in objectGetterNames) {
        Method method = MFModernMethod(target, getterName);
        const char *types = method == NULL ? NULL : method_getTypeEncoding(method);
        NSMutableDictionary<NSString *, id> *entry = [@{
            @"available": @(method != NULL),
            @"types": types == NULL ? @"" : [NSString stringWithUTF8String:types]
        } mutableCopy];
        id value = MFModernObjectGetter(target, getterName);
        if (value != nil) {
            entry[@"valueClass"] = NSStringFromClass([value class]);
            if ([value isKindOfClass:NSString.class] ||
                [value isKindOfClass:NSNumber.class]) {
                entry[@"value"] = value;
            }
        }
        getters[getterName] = [entry copy];
    }
    for (NSString *getterName in scalarGetterNames) {
        getters[getterName] = MFModernScalarGetterSnapshot(target, getterName);
    }
    return @{
        @"available": @YES,
        @"class": NSStringFromClass([target class]),
        @"getters": [getters copy]
    };
}

static id MFModernObjectIvar(id target, NSString *ivarName) {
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

static NSDictionary<NSString *, id> *MFModernIvarSnapshot(
    id target,
    NSArray<NSString *> *ivarNames
) {
    NSMutableDictionary<NSString *, id> *snapshot = [NSMutableDictionary dictionary];
    for (NSString *ivarName in ivarNames) {
        Ivar ivar = target == nil ? NULL :
            class_getInstanceVariable([target class], ivarName.UTF8String);
        const char *type = ivar == NULL ? NULL : ivar_getTypeEncoding(ivar);
        NSMutableDictionary<NSString *, id> *entry = [@{
            @"available": @(ivar != NULL),
            @"types": type == NULL ? @"" : [NSString stringWithUTF8String:type]
        } mutableCopy];
        if (ivar != NULL && type != NULL && type[0] == '@') {
            id value = object_getIvar(target, ivar);
            if (value != nil) {
                entry[@"valueClass"] = NSStringFromClass([value class]);
                if ([value respondsToSelector:@selector(count)]) {
                    @try {
                        NSUInteger (*sendCount)(id, SEL) = (void *)objc_msgSend;
                        entry[@"count"] = @(sendCount(value, @selector(count)));
                    } @catch (__unused NSException *exception) {
                        entry[@"countReadFailed"] = @YES;
                    }
                }
            }
        }
        snapshot[ivarName] = [entry copy];
    }
    return [snapshot copy];
}

static BOOL MFModernMethodNameMatches(NSString *selectorName) {
    NSString *lowercase = selectorName.lowercaseString;
    for (NSString *keyword in @[
        @"scene", @"workspace", @"update", @"client", @"provider",
        @"identity", @"event", @"transaction", @"display", @"handle",
        @"process", @"entity", @"launch"
    ]) {
        if ([lowercase containsString:keyword]) {
            return YES;
        }
    }
    return NO;
}

static NSDictionary<NSString *, NSString *> *MFModernMethodInventory(id target) {
    if (target == nil) {
        return @{};
    }
    NSMutableDictionary<NSString *, NSString *> *methods = [NSMutableDictionary dictionary];
    for (Class current = [target class];
         current != Nil && current != NSObject.class && methods.count < 256;
         current = class_getSuperclass(current)) {
        unsigned int methodCount = 0;
        Method *methodList = class_copyMethodList(current, &methodCount);
        for (unsigned int index = 0; index < methodCount && methods.count < 256; index++) {
            NSString *selectorName = NSStringFromSelector(method_getName(methodList[index]));
            if (!MFModernMethodNameMatches(selectorName)) {
                continue;
            }
            const char *types = method_getTypeEncoding(methodList[index]);
            NSString *key = [NSString stringWithFormat:@"%@ -%@",
                                                       NSStringFromClass(current),
                                                       selectorName];
            methods[key] = types == NULL ? @"" : [NSString stringWithUTF8String:types];
        }
        free(methodList);
    }
    return [methods copy];
}

static id MFModernSharedObject(NSString *className, NSString *selectorName) {
    Class candidate = NSClassFromString(className);
    Method method = candidate == Nil ? NULL : class_getClassMethod(
        candidate,
        NSSelectorFromString(selectorName)
    );
    if (method == NULL || method_getNumberOfArguments(method) != 2) {
        return nil;
    }
    @try {
        id (*sendObject)(id, SEL) = (void *)objc_msgSend;
        return sendObject(candidate, NSSelectorFromString(selectorName));
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

static id MFModernApplication(void) {
    id controller = MFModernSharedObject(@"SBApplicationController", @"sharedInstance");
    Method method = MFModernMethod(controller, @"applicationWithBundleIdentifier:");
    if (method == NULL || method_getNumberOfArguments(method) != 3) {
        return nil;
    }
    @try {
        id (*sendObject)(id, SEL, id) = (void *)objc_msgSend;
        return sendObject(controller,
                          NSSelectorFromString(@"applicationWithBundleIdentifier:"),
                          MFModernSceneBundleIdentifier);
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

@implementation MFSceneWorkspaceOwnershipProbe

+ (void)captureSettingsSceneOwnership {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self captureSettingsSceneOwnership];
        });
        return;
    }

    id scene = [MFSmallWindowSceneDiscovery
        sceneForBundleIdentifier:MFModernSceneBundleIdentifier
                 requiringLayers:NO];
    id workspace = MFModernObjectIvar(scene, @"_workspace");
    id client = MFModernObjectIvar(scene, @"_client");
    id clientHandle = MFModernObjectIvar(scene, @"_clientHandle");
    id clientProcess = MFModernObjectIvar(scene, @"_clientProcess");
    id clientProvider = MFModernObjectIvar(scene, @"_clientProvider");
    id identityToken = MFModernObjectIvar(scene, @"_identityToken");
    id settings = MFModernObjectIvar(scene, @"_settings");
    id clientSettings = MFModernObjectIvar(scene, @"_clientSettings");
    id definition = MFModernObjectIvar(scene, @"_definition");
    id layerManager = MFModernObjectIvar(scene, @"_layerManager");
    id workspaceDelegate = MFModernObjectIvar(workspace, @"_delegate");
    id eventQueue = MFModernObjectIvar(workspace, @"_eventQueue");
    id application = MFModernApplication();
    id mainDisplaySceneManager = MFModernSharedObject(
        @"SBSceneManagerCoordinator",
        @"mainDisplaySceneManager"
    );
    id displayIdentity = MFModernObjectGetter(
        mainDisplaySceneManager,
        @"displayIdentity"
    );
    id sceneHandleProvider = MFModernObjectGetter(
        mainDisplaySceneManager,
        @"sceneHandleProvider"
    );
    id applicationProcessState = MFModernObjectGetter(
        application,
        @"processState"
    );
    id applicationProcess = MFModernObjectGetter(application, @"process");
    id processIdentity = MFModernObjectGetter(
        applicationProcess,
        @"processIdentity"
    );

    NSDictionary<NSString *, id> *classes = @{
        @"FBScene": MFModernClassSnapshot(@"FBScene", @[], @[
            @"workspaceIdentifier", @"identity", @"identityToken", @"clientHandle",
            @"clientProcess", @"clientSettings", @"settings", @"layerManager",
            @"isLegacy", @"isActive", @"isValid", @"contentState", @"_transactionID",
            @"performUpdate:", @"performUpdate:withCompletion:", @"updateSettings:",
            @"updateSettingsWithBlock:", @"updateSettingsWithTransitionBlock:",
            @"updateSettings:withTransitionContext:completion:"
        ]),
        @"FBSceneWorkspace": MFModernClassSnapshot(@"FBSceneWorkspace", @[
            @"workspaceWithIdentifier:", @"sceneIdentityTokenForIdentifier:workspaceIdentifier:"
        ], @[
            @"allScenes", @"delegate", @"workspaceIdentifier", @"sceneWithIdentifier:",
            @"sceneWithIdentityToken:", @"scene:handleUpdateToSettings:withTransitionContext:completion:",
            @"scene:didUpdateClientSettingsWithDiff:oldClientSettings:transitionContext:",
            @"scene:deactivateAndInvalidate:withError:block:"
        ]),
        @"FBSWorkspaceScenesClient": MFModernClassSnapshot(@"FBSWorkspaceScenesClient", @[], @[
            @"identifier", @"hostProcess", @"scenes", @"sceneWithIdentity:",
            @"_queue_updateScene:withSettings:diff:transitionContext:completion:",
            @"scene:didUpdateClientSettings:withDiff:transitionContext:",
            @"sceneID:updateWithSettingsDiff:transitionContext:completion:"
        ]),
        @"FBSBasicSceneClientAgent": MFModernClassSnapshot(@"FBSBasicSceneClientAgent", @[], @[
            @"scene:didInitializeWithEvent:completion:",
            @"scene:handleEvent:withCompletion:",
            @"scene:willInvalidateWithEvent:completion:"
        ]),
        @"FBSceneClientHandle": MFModernClassSnapshot(@"FBSceneClientHandle", @[
            @"handleForScene:clientProcess:"
        ], @[@"bundleIdentifier", @"identity", @"legacyProcess", @"processHandle"]),
        @"FBSSceneSettingsDiff": MFModernClassSnapshot(@"FBSSceneSettingsDiff", @[
            @"diffFromSettings:toSettings:"
        ], @[@"settingsByApplyingToMutableCopyOfSettings:"]),
        @"FBSWorkspaceSceneUpdateResponse": MFModernClassSnapshot(
            @"FBSWorkspaceSceneUpdateResponse", @[], @[]),
        @"FBSceneEventQueue": MFModernClassSnapshot(@"FBSceneEventQueue", @[], @[
            @"delegate"
        ]),
        @"SBDeviceApplicationSceneEntity": MFModernClassSnapshot(
            @"SBDeviceApplicationSceneEntity", @[], @[
                @"initWithApplication:generatingNewPrimarySceneIfRequired:sceneHandleProvider:displayIdentity:",
                @"sceneHandle", @"scene", @"newSceneViewWithReferenceSize:contentOrientation:containerOrientation:hostRequester:"
            ]),
        @"SBSceneManagerCoordinator": MFModernClassSnapshot(
            @"SBSceneManagerCoordinator", @[
                @"mainDisplaySceneManager", @"sharedInstance"
            ], @[
                @"displayIdentity", @"sceneHandleProvider", @"sceneManager",
                @"workspace", @"coordinator"
            ]),
        @"RBSProcessIdentity": MFModernClassSnapshot(
            @"RBSProcessIdentity", @[
                @"identityForEmbeddedApplicationIdentifier:"
            ], @[
                @"embeddedApplicationIdentifier", @"bundleIdentifier",
                @"hostIdentifier"
            ])
    };

    NSDictionary<NSString *, id> *objects = @{
        @"scene": MFModernObjectSnapshot(scene, @[
            @"identifier", @"workspaceIdentifier", @"identity", @"identityToken",
            @"clientHandle", @"clientProcess", @"clientSettings", @"settings", @"layerManager"
        ], @[@"isLegacy", @"_isLegacy", @"isActive", @"isValid", @"contentState", @"_transactionID"]),
        @"workspace": MFModernObjectSnapshot(workspace,
            @[@"identifier", @"workspaceIdentifier", @"delegate", @"allScenes"], @[]),
        @"client": MFModernObjectSnapshot(client, @[@"identifier", @"hostProcess"], @[]),
        @"clientHandle": MFModernObjectSnapshot(clientHandle,
            @[@"bundleIdentifier", @"identity", @"legacyProcess", @"processHandle"], @[]),
        @"clientProcess": MFModernObjectSnapshot(clientProcess,
            @[@"bundleIdentifier", @"processIdentity"], @[@"pid"]),
        @"clientProvider": MFModernObjectSnapshot(clientProvider,
            @[@"identifier", @"hostProcess"], @[]),
        @"identityToken": MFModernObjectSnapshot(identityToken,
            @[@"identity", @"stringRepresentation"], @[]),
        @"settings": MFModernObjectSnapshot(settings,
            @[@"displayConfiguration", @"sceneIdentityToken"], @[@"isForeground", @"isBackgrounded"]),
        @"clientSettings": MFModernObjectSnapshot(clientSettings, @[], @[]),
        @"definition": MFModernObjectSnapshot(definition,
            @[@"identity", @"clientIdentity", @"specification"], @[]),
        @"layerManager": MFModernObjectSnapshot(layerManager, @[@"layers", @"scene"], @[]),
        @"workspaceDelegate": MFModernObjectSnapshot(workspaceDelegate, @[], @[]),
        @"eventQueue": MFModernObjectSnapshot(eventQueue, @[@"delegate"], @[]),
        @"application": MFModernObjectSnapshot(application,
            @[@"bundleIdentifier", @"processState", @"process"], @[]),
        @"mainDisplaySceneManager": MFModernObjectSnapshot(
            mainDisplaySceneManager,
            @[@"displayIdentity", @"sceneHandleProvider", @"sceneManager",
              @"workspace", @"coordinator", @"displayConfiguration"],
            @[]
        ),
        @"displayIdentity": MFModernObjectSnapshot(
            displayIdentity,
            @[@"identifier", @"uniqueIdentifier", @"displayConfiguration"],
            @[]
        ),
        @"sceneHandleProvider": MFModernObjectSnapshot(
            sceneHandleProvider,
            @[@"identifier", @"sceneManager", @"workspace"],
            @[]
        ),
        @"applicationProcessState": MFModernObjectSnapshot(
            applicationProcessState,
            @[@"processIdentity", @"processHandle"],
            @[@"pid", @"visibility", @"isForeground"]
        ),
        @"applicationProcess": MFModernObjectSnapshot(
            applicationProcess,
            @[@"processIdentity", @"processHandle", @"executionContext"],
            @[@"pid"]
        ),
        @"processIdentity": MFModernObjectSnapshot(
            processIdentity,
            @[@"embeddedApplicationIdentifier", @"bundleIdentifier",
              @"hostIdentifier"],
            @[]
        )
    };

    NSDictionary<NSString *, id> *objectIvars = @{
        @"scene": MFModernIvarSnapshot(scene, @[
            @"_workspace", @"_client", @"_clientHandle", @"_clientProcess",
            @"_clientProvider", @"_identityToken", @"_settings", @"_clientSettings",
            @"_definition", @"_layerManager"
        ]),
        @"workspace": MFModernIvarSnapshot(workspace, @[
            @"_delegate", @"_eventQueue", @"_providerToScenesMap", @"_allScenesByID",
            @"_buildingDefinition", @"_buildingParameters"
        ]),
        @"application": MFModernIvarSnapshot(application, @[
            @"_mainScene", @"_mainSceneEntity", @"_sceneEntity", @"_sceneHandle"
        ]),
        @"mainDisplaySceneManager": MFModernIvarSnapshot(
            mainDisplaySceneManager,
            @[@"_displayIdentity", @"_sceneHandleProvider", @"_sceneManager",
              @"_workspace", @"_coordinator", @"_displayConfiguration"]
        ),
        @"applicationProcess": MFModernIvarSnapshot(
            applicationProcess,
            @[@"_processIdentity", @"_processHandle", @"_executionContext"]
        )
    };

    NSDictionary<NSString *, id> *methodInventories = @{
        @"client": MFModernMethodInventory(client),
        @"clientProvider": MFModernMethodInventory(clientProvider),
        @"workspaceDelegate": MFModernMethodInventory(workspaceDelegate),
        @"application": MFModernMethodInventory(application),
        @"mainDisplaySceneManager":
            MFModernMethodInventory(mainDisplaySceneManager),
        @"displayIdentity": MFModernMethodInventory(displayIdentity),
        @"sceneHandleProvider": MFModernMethodInventory(sceneHandleProvider),
        @"applicationProcess": MFModernMethodInventory(applicationProcess),
        @"applicationProcessState":
            MFModernMethodInventory(applicationProcessState),
        @"processIdentity": MFModernMethodInventory(processIdentity)
    };

    BOOL sceneAvailable = scene != nil;
    BOOL workspaceAvailable = workspace != nil;
    NSString *status = @"completed";
    if (!sceneAvailable) {
        status = @"scene-unavailable";
    } else if (!workspaceAvailable) {
        status = @"workspace-unavailable";
    }
    NSDictionary<NSString *, id> *report = @{
        @"capturedAt": [NSDate date],
        @"generation": NSUUID.UUID.UUIDString,
        @"packageVersion": MFModernScenePackageVersion,
        @"reportSchemaVersion": @2,
        @"trigger": @"settings-button",
        @"processIdentifier": @(NSProcessInfo.processInfo.processIdentifier),
        @"operatingSystem": NSProcessInfo.processInfo.operatingSystemVersionString,
        @"bundleIdentifier": MFModernSceneBundleIdentifier,
        @"probeMode": @"read-only-system-owner-contract",
        @"status": status,
        @"success": @(sceneAvailable && workspaceAvailable),
        @"ownershipCompleteness": @{
            @"sceneAvailable": @(sceneAvailable),
            @"workspaceAvailable": @(workspaceAvailable),
            @"clientAvailable": @(client != nil),
            @"clientHandleAvailable": @(clientHandle != nil),
            @"clientProcessAvailable": @(clientProcess != nil),
            @"clientProviderAvailable": @(clientProvider != nil),
            @"identityTokenAvailable": @(identityToken != nil),
            @"mainDisplaySceneManagerAvailable":
                @(mainDisplaySceneManager != nil),
            @"displayIdentityAvailable": @(displayIdentity != nil),
            @"sceneHandleProviderGetterAvailable":
                @(sceneHandleProvider != nil),
            @"applicationProcessAvailable": @(applicationProcess != nil),
            @"processIdentityAvailable": @(processIdentity != nil)
        },
        @"mutationPolicy": @"none",
        @"createsScene": @NO,
        @"createsTransaction": @NO,
        @"updatesSceneSettings": @NO,
        @"activatesScene": @NO,
        @"createsWindow": @NO,
        @"createsHostView": @NO,
        @"acquiresAssertion": @NO,
        @"callsSceneEntityInitializer": @NO,
        @"callsFrontBoardSceneFactory": @NO,
        @"classes": classes,
        @"objects": objects,
        @"objectIvars": objectIvars,
        @"methodInventories": methodInventories
    };

    CFPreferencesSetAppValue(MFModernSceneReportKey,
                             (__bridge CFPropertyListRef)report,
                             MFModernScenePreferencesDomain);
    Boolean synchronized = CFPreferencesAppSynchronize(MFModernScenePreferencesDomain);
    NSLog(@"[MeiFlow] scene-ownership probe stage=completed mode=read-only scene=%@ workspace=%@ client=%@ provider=%@ persisted=%@",
          objects[@"scene"][@"class"], objects[@"workspace"][@"class"],
          objects[@"client"][@"class"], objects[@"clientProvider"][@"class"],
          synchronized ? @"yes" : @"no");
}

@end
